package com.switchconfig.core

object Validator {
    private fun failed(key: String, outcome: CommandOutcome): CheckItem {
        val error = if (outcome.errorText.isNotEmpty()) {
            outcome.errorText
        } else {
            outcome.errorCode
        }
        return CheckItem(
            key = key,
            status = "fail",
            detailKey = "verify.cmdFailed",
            detailArgs = listOf(error),
            raw = Vrp.excerptForDisplay(outcome.output, 400)
        )
    }

    fun validate(
        vlanId: Int,
        aclNumber: Int,
        vlanOutcome: CommandOutcome,
        vlanifOutcome: CommandOutcome,
        sshOutcome: CommandOutcome? = null,
        vtyOutcome: CommandOutcome? = null,
        aclOutcome: CommandOutcome? = null
    ): List<CheckItem> {
        val items = mutableListOf<CheckItem>()

        val vlanRaw = Vrp.excerptForDisplay(vlanOutcome.output, 400)
        if (!vlanOutcome.success) {
            items.add(failed("vlan", vlanOutcome))
        } else if (Vrp.parseVlanPresence(vlanOutcome.output, vlanId)) {
            items.add(
                CheckItem(
                    "vlan", "pass", "verify.vlanOk",
                    listOf(vlanId.toString()), vlanRaw
                )
            )
        } else {
            items.add(
                CheckItem(
                    "vlan", "fail", "verify.vlanMissing",
                    listOf(vlanId.toString()), vlanRaw
                )
            )
        }

        val vlanifRaw = Vrp.excerptForDisplay(vlanifOutcome.output, 400)
        if (!vlanifOutcome.success) {
            items.add(failed("vlanif", vlanifOutcome))
        } else {
            when (Vrp.parseVlanifState(vlanifOutcome.output, vlanId)) {
                "up" -> {
                    val ip = Vrp.extractIpAddress(vlanifOutcome.output)
                    items.add(
                        CheckItem(
                            "vlanif", "pass", "verify.vlanifUp",
                            listOf(vlanId.toString(), ip), vlanifRaw
                        )
                    )
                }
                "missing" -> items.add(
                    CheckItem(
                        "vlanif", "fail", "verify.vlanifMissing",
                        listOf(vlanId.toString()), vlanifRaw
                    )
                )
                "down" -> items.add(
                    CheckItem(
                        "vlanif", "warn", "verify.vlanifDown",
                        listOf(vlanId.toString()), vlanifRaw
                    )
                )
                else -> items.add(
                    CheckItem(
                        "vlanif", "unknown", "verify.parseUnknown",
                        emptyList(), vlanifRaw
                    )
                )
            }
        }

        if (aclNumber > 0) {
            val sshRaw = Vrp.excerptForDisplay(sshOutcome?.output ?: "", 400)
            if (sshOutcome == null || !sshOutcome.success) {
                items.add(
                    if (sshOutcome == null) {
                        CheckItem(
                            "ssh", "unknown", "verify.parseUnknown",
                            emptyList(), sshRaw
                        )
                    } else {
                        failed("ssh", sshOutcome)
                    }
                )
            } else {
                when (Vrp.parseSshEnabled(sshOutcome.output)) {
                    "enabled" -> items.add(
                        CheckItem("ssh", "pass", "verify.sshEnabled", emptyList(), sshRaw)
                    )
                    "disabled" -> items.add(
                        CheckItem("ssh", "fail", "verify.sshDisabled", emptyList(), sshRaw)
                    )
                    else -> items.add(
                        CheckItem("ssh", "unknown", "verify.parseUnknown", emptyList(), sshRaw)
                    )
                }
            }

            val vtyRaw = Vrp.excerptForDisplay(vtyOutcome?.output ?: "", 400)
            if (vtyOutcome == null || !vtyOutcome.success) {
                items.add(
                    if (vtyOutcome == null) {
                        CheckItem(
                            "vty", "unknown", "verify.parseUnknown",
                            emptyList(), vtyRaw
                        )
                    } else {
                        failed("vty", vtyOutcome)
                    }
                )
            } else {
                when (Vrp.parseVtyAuth(vtyOutcome.output)) {
                    "aaa" -> items.add(
                        CheckItem("vty", "pass", "verify.vtyAaa", emptyList(), vtyRaw)
                    )
                    "other" -> items.add(
                        CheckItem("vty", "fail", "verify.vtyNotAaa", emptyList(), vtyRaw)
                    )
                    else -> items.add(
                        CheckItem("vty", "unknown", "verify.parseUnknown", emptyList(), vtyRaw)
                    )
                }
            }

            val aclRaw = Vrp.excerptForDisplay(aclOutcome?.output ?: "", 400)
            if (aclOutcome == null || !aclOutcome.success) {
                items.add(
                    if (aclOutcome == null) {
                        CheckItem(
                            "acl", "unknown", "verify.parseUnknown",
                            emptyList(), aclRaw
                        )
                    } else {
                        failed("acl", aclOutcome)
                    }
                )
            } else {
                val rules = Vrp.countAclRules(aclOutcome.output)
                if (rules > 0) {
                    items.add(
                        CheckItem(
                            "acl", "pass", "verify.aclRules",
                            listOf(aclNumber.toString(), rules.toString()), aclRaw
                        )
                    )
                } else {
                    items.add(
                        CheckItem(
                            "acl", "warn", "verify.aclEmpty",
                            listOf(aclNumber.toString()), aclRaw
                        )
                    )
                }
            }
        }

        return items
    }

    fun summary(items: List<CheckItem>): VerifySummary {
        var pass = 0
        var warn = 0
        var fail = 0
        var unknown = 0
        for (item in items) {
            when (item.status) {
                "pass" -> pass++
                "warn" -> warn++
                "fail" -> fail++
                else -> unknown++
            }
        }
        return VerifySummary(pass, warn, fail, unknown)
    }

    fun summaryText(lang: String, summary: VerifySummary): String {
        return I18n.t(lang, "verify.pass") + " " + summary.passCount + " · " +
            I18n.t(lang, "verify.warn") + " " + summary.warnCount + " · " +
            I18n.t(lang, "verify.fail") + " " + summary.failCount + " · " +
            I18n.t(lang, "verify.unknown") + " " + summary.unknownCount
    }

    fun statusText(lang: String, status: String): String = when (status) {
        "pass" -> I18n.t(lang, "verify.pass")
        "warn" -> I18n.t(lang, "verify.warn")
        "fail" -> I18n.t(lang, "verify.fail")
        else -> I18n.t(lang, "verify.unknown")
    }

    fun rawAll(items: List<CheckItem>): String =
        items.joinToString("\n") { it.raw }
}
