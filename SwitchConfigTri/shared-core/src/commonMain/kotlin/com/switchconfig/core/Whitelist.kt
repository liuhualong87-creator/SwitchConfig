package com.switchconfig.core

object Whitelist {
    private val ALLOW_PATTERNS = listOf(
        "display *",
        "ping *",
        "tracert *",
        "screen-length *",
        "system-view",
        "vlan *",
        "vlan batch *",
        "sysname *",
        "dhcp *",
        "dns *",
        "ip pool *",
        "arp *",
        "mac-address *",
        "snmp-agent *",
        "dot1x *",
        "authentication-profile *",
        "traffic-filter *",
        "qos *",
        "name *",
        "description *",
        "interface *",
        "ip address *",
        "ip route-static *",
        "quit",
        "return",
        "save",
        "stelnet server enable",
        "rsa local-key-pair create",
        "aaa",
        "local-user *",
        "ssh user *",
        "ssh server *",
        "ssh server-source *",
        "acl number *",
        "rule *",
        "user-interface vty 0 4",
        "user-interface *",
        "authentication-mode *",
        "set authentication password *",
        "super password *",
        "user privilege level *",
        "protocol inbound *",
        "idle-timeout *",
        "acl * inbound",
        "port link-type *",
        "port default vlan *",
        "port trunk *",
        "port hybrid *",
        "port *",
        "stp *",
        "lldp *",
        "ntp-service *",
        "clock timezone *",
        "header *",
        "info-center *",
        "dhcp enable",
        "dhcp select *",
        "network *",
        "gateway-list *",
        "dns-list *",
        "wlan",
        "ap-group *",
        "regulatory-domain-profile *",
        "country-code *",
        "capwap source *",
        "service-manage *",
        "firewall zone *",
        "add interface *",
        "security-policy",
        "rule name *",
        "source-zone *",
        "destination-zone *",
        "action *",
        "manager-user *",
        "password *",
        "service-type *",
        "level *"
    )

    private val BLOCKED_PATTERNS = listOf(
        "reboot",
        "reset *",
        "delete *",
        "format *",
        "startup *",
        "undo startup *",
        "factory-configuration *",
        "undo *"
    )

    private val REGEX_META = "\\^$.|?+()[]{}"

    private fun wildcardMatch(input: String, pattern: String): Boolean {
        val regex = StringBuilder("^")
        for (ch in pattern) {
            when {
                ch == '*' -> regex.append(".*")
                REGEX_META.contains(ch) -> regex.append('\\').append(ch)
                else -> regex.append(ch)
            }
        }
        regex.append('$')
        return Regex(regex.toString(), RegexOption.IGNORE_CASE).matches(input.trim())
    }

    fun isWhitelisted(command: String): Boolean {
        val cmd = command.trim()
        if (cmd.isEmpty()) return false
        if (BLOCKED_PATTERNS.any { wildcardMatch(cmd, it) }) return false
        return ALLOW_PATTERNS.any { wildcardMatch(cmd, it) }
    }

    fun isBlocked(command: String): Boolean {
        val cmd = command.trim()
        return BLOCKED_PATTERNS.any { wildcardMatch(cmd, it) }
    }

    fun checkCommand(command: String, expertMode: Boolean): WhitelistResult = check(command, expertMode)

    fun check(command: String, expertMode: Boolean): WhitelistResult {
        val cmd = command.trim()
        if (cmd.isEmpty()) return WhitelistResult(false, false, "empty")
        if (isWhitelisted(cmd)) return WhitelistResult(true, false, "")
        if (expertMode) return WhitelistResult(true, true, "expert")
        if (BLOCKED_PATTERNS.any { wildcardMatch(cmd, it) }) {
            return WhitelistResult(false, true, "blocked")
        }
        return WhitelistResult(false, false, "unlisted")
    }

    fun filterBlocked(commands: List<String>, expertMode: Boolean): List<String> =
        commands.filter { !check(it, expertMode).allowed }

    fun filterAllowedCommands(commands: List<String>, expertMode: Boolean): List<String> =
        filterBlocked(commands, expertMode)
}
