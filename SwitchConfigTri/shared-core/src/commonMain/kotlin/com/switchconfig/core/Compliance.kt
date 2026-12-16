package com.switchconfig.core

data class ComplianceRule(val id: String, val nameKey: String, val severity: String)

data class ComplianceItem(
    val id: String,
    val nameKey: String,
    val status: String,
    val remediation: List<String>
)

object Compliance {
    val RULES: List<ComplianceRule> = listOf(
        ComplianceRule("telnet", "cmp.telnet", "fail"),
        ComplianceRule("ssh", "cmp.ssh", "fail"),
        ComplianceRule("vtyAaa", "cmp.vtyAaa", "fail"),
        ComplianceRule("cipher", "cmp.cipher", "fail"),
        ComplianceRule("vtyAcl", "cmp.vtyAcl", "warn"),
        ComplianceRule("http", "cmp.http", "warn"),
        ComplianceRule("snmp", "cmp.snmp", "warn"),
        ComplianceRule("ntp", "cmp.ntp", "warn")
    )

    fun evaluate(configText: String): List<ComplianceItem> {
        val text = Vrp.normalizeNewlines(Vrp.stripAnsi(configText)).lowercase()
        return RULES.map { rule ->
            when (rule.id) {
                "telnet" -> if (text.contains("telnet server enable") || text.contains("protocol inbound all") ||
                    text.contains("protocol inbound telnet")) {
                    ComplianceItem(rule.id, rule.nameKey, "fail",
                        listOf("undo telnet server enable", "user-interface vty 0 4", "protocol inbound ssh", "quit"))
                } else {
                    ComplianceItem(rule.id, rule.nameKey, "pass", emptyList())
                }
                "ssh" -> if (text.contains("stelnet server enable") || text.contains("ssh server enable")) {
                    ComplianceItem(rule.id, rule.nameKey, "pass", emptyList())
                } else {
                    ComplianceItem(rule.id, rule.nameKey, "fail",
                        listOf("stelnet server enable", "rsa local-key-pair create"))
                }
                "vtyAaa" -> if (text.contains("authentication-mode aaa")) {
                    ComplianceItem(rule.id, rule.nameKey, "pass", emptyList())
                } else {
                    ComplianceItem(rule.id, rule.nameKey, "fail",
                        listOf("user-interface vty 0 4", "authentication-mode aaa", "quit"))
                }
                "cipher" -> when {
                    text.contains("password simple") -> ComplianceItem(rule.id, rule.nameKey, "fail",
                        listOf("# Reconfigure local-user passwords with cipher"))
                    text.contains("password cipher") || text.contains("irreversible-cipher") ->
                        ComplianceItem(rule.id, rule.nameKey, "pass", emptyList())
                    else -> ComplianceItem(rule.id, rule.nameKey, "unknown", emptyList())
                }
                "vtyAcl" -> if (text.contains("inbound")) {
                    ComplianceItem(rule.id, rule.nameKey, "pass", emptyList())
                } else {
                    ComplianceItem(rule.id, rule.nameKey, "warn",
                        listOf("acl number 2000", "rule 5 permit source <mgmt-net> <wildcard>", "quit",
                            "user-interface vty 0 4", "acl 2000 inbound", "quit"))
                }
                "http" -> if (text.contains("http server enable") || text.contains("http secure-server enable")) {
                    ComplianceItem(rule.id, rule.nameKey, "warn",
                        listOf("undo http server enable", "undo http secure-server enable"))
                } else {
                    ComplianceItem(rule.id, rule.nameKey, "pass", emptyList())
                }
                "snmp" -> when {
                    text.contains("snmp-agent community") -> ComplianceItem(rule.id, rule.nameKey, "fail",
                        listOf("undo snmp-agent community read <community>", "# Use SNMPv3 usm-user"))
                    text.contains("snmp-agent usm-user") -> ComplianceItem(rule.id, rule.nameKey, "pass", emptyList())
                    else -> ComplianceItem(rule.id, rule.nameKey, "unknown", emptyList())
                }
                else -> if (text.contains("ntp-service")) {
                    ComplianceItem(rule.id, rule.nameKey, "pass", emptyList())
                } else {
                    ComplianceItem(rule.id, rule.nameKey, "warn",
                        listOf("ntp-service unicast-server <ntp-server>"))
                }
            }
        }
    }

    fun score(items: List<ComplianceItem>): Int {
        if (items.isEmpty()) return 0
        var total = 0
        for (item in items) {
            total += when (item.status) {
                "pass" -> 100
                "warn" -> 50
                else -> 0
            }
        }
        return total / items.size
    }

    fun buildRemediation(items: List<ComplianceItem>): String {
        val lines = mutableListOf("system-view")
        for (item in items) {
            if (item.status == "pass" || item.remediation.isEmpty()) continue
            lines.addAll(item.remediation)
        }
        lines.add("return")
        lines.add("save")
        return lines.joinToString("\n")
    }
}
