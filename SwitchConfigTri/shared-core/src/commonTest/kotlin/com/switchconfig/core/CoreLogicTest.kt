package com.switchconfig.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class CoreLogicTest {
    @Test
    fun i18nWorks() {
        assertEquals("VLAN", I18n.t("en", "config.vlan"))
        assertEquals("第 1 / 3 步", I18n.tf("zh", "tpl.stepOf", listOf("1", "3")))
        assertEquals("Operation timed out", I18n.errorLabel("en", "timeout"))
        assertEquals("unknown.key", I18n.t("en", "unknown.key"))
    }

    @Test
    fun baselineRendersAndBuildsSteps() {
        val values = Templates.defaultValues().toMutableMap()
        val missing = Templates.render(Templates.BASELINE_CONTENT, values)
        assertEquals(listOf("ssh_pwd"), missing.missing)

        values["ssh_pwd"] = "ChangeMe@2026"
        val rendered = Templates.render(Templates.BASELINE_CONTENT, values)
        assertTrue(rendered.missing.isEmpty())
        assertTrue(rendered.text.contains("vlan 10"))
        assertTrue(rendered.text.contains("local-user netadmin password cipher ChangeMe@2026"))

        val steps = Templates.buildSteps(rendered.text, 2000, 30000, 60000)
        val rsa = steps.first { it.command == "rsa local-key-pair create" }
        assertEquals(60000, rsa.timeoutMs)
        assertTrue(rsa.expects.isNotEmpty())
        val save = steps.first { it.command == "save" }
        assertTrue(save.expects.isNotEmpty())
    }

    @Test
    fun planBuildersProduceVrpCommands() {
        assertTrue(Templates.buildVlanPlan("create", 10, "MGMT").contains("vlan 10"))
        assertTrue(Templates.buildVlanPlan("delete", 10, "").contains("undo vlan 10"))

        val ports = Templates.buildPortPlan(
            "1-3", "GigabitEthernet0/0/", "access", 10, "", "", ""
        )
        assertEquals(15, ports.size)
        assertEquals(3, ports.count { it == "port default vlan 10" })

        val vlanif = Templates.buildVlanifPlan(
            10, "192.168.10.2", "255.255.255.0", "192.168.10.1", "MGMT"
        )
        assertTrue(vlanif.contains("ip route-static 0.0.0.0 0.0.0.0 192.168.10.1"))

        val values = Templates.defaultValues().toMutableMap()
        values["ssh_pwd"] = "ChangeMe@2026"
        val ssh = Templates.buildSshCommands(values, "")
        assertTrue(ssh.isNotEmpty())
        assertTrue(ssh.contains("acl 2000 inbound"))
    }

    @Test
    fun whitelistHonorsExpertMode() {
        assertTrue(Whitelist.check("display vlan", false).allowed)
        assertTrue(Whitelist.check("vlan 10", false).allowed)
        assertFalse(Whitelist.check("undo vlan 10", false).allowed)
        assertTrue(Whitelist.check("undo vlan 10", true).allowed)
        assertFalse(Whitelist.check("reboot", false).allowed)
        assertFalse(Whitelist.check("", false).allowed)
    }

    @Test
    fun parserHandlesPromptPagingAndErrors() {
        val output = "<Huawei>display vlan\r\n10  common  UT:GE0/0/1(U)\r\n<Huawei>"
        assertTrue(Vrp.hasPromptAtEnd(output))
        assertTrue(Vrp.parseVlanPresence(output, 10))
        assertFalse(Vrp.parseVlanPresence(output, 99))

        assertTrue(Vrp.hasMoreMarker("line\r\n---- More ----"))
        assertEquals(1, Vrp.countMoreMarkers("a\r\n---- More ----\r\nb"))

        val error = Vrp.detectVrpError("Error: Unrecognized command found at '^' position.\r\n<Huawei>")
        assertTrue(error.contains("Unrecognized"))

        val vlanif = "Vlanif10 current state : UP\r\nLine protocol current state : UP\r\n" +
            "Internet Address is 192.168.10.2/24\r\n"
        assertEquals("up", Vrp.parseVlanifState(vlanif, 10))
        assertEquals("192.168.10.2/24", Vrp.extractIpAddress(vlanif))
        assertEquals("enabled", Vrp.parseSshEnabled("STelnet server : Enable"))
        assertEquals("aaa", Vrp.parseVtyAuth("Authentication mode : AAA"))
        assertEquals(1, Vrp.countAclRules("rule 5 permit source 192.168.10.0 0.0.0.255"))
    }

    @Test
    fun backupCleanupAndRestoreCommands() {
        val raw = "<Huawei>display current-configuration\r\n" +
            "Warning: read only\r\n#\r\nsysname SW1\r\n#\r\nvlan 10\r\n<Huawei>"
        val clean = Vrp.cleanConfigOutput(raw, "display current-configuration")
        assertFalse(clean.contains("display current-configuration"))
        assertFalse(clean.contains("Warning:"))
        assertTrue(clean.contains("sysname SW1"))

        val commands = Vrp.extractConfigCommands(clean)
        assertTrue(commands.contains("sysname SW1"))
        assertTrue(commands.contains("vlan 10"))
        assertFalse(commands.contains("#"))
    }

    @Test
    fun diffAndVerificationWork() {
        val diff = Vrp.buildDiff("a\nb\nc", "a\nc\nd")
        val summary = Vrp.summarizeDiff(diff)
        assertEquals(1, summary.added)
        assertEquals(1, summary.removed)

        val vlanOutcome = CommandOutcome(
            true,
            "<Huawei>display vlan\r\n10  common  UT:GE0/0/1(U)\r\n<Huawei>",
            "",
            ""
        )
        val vlanifOutcome = CommandOutcome(
            true,
            "Vlanif10 current state : UP\r\nLine protocol current state : UP\r\n" +
                "Internet Address is 192.168.10.2/24\r\n",
            "",
            ""
        )
        val sshOutcome = CommandOutcome(true, "STelnet server : Enable", "", "")
        val vtyOutcome = CommandOutcome(true, "Authentication mode : AAA", "", "")
        val aclOutcome = CommandOutcome(
            true,
            "rule 5 permit source 192.168.10.0 0.0.0.255",
            "",
            ""
        )
        val items = Validator.validate(
            10, 2000, vlanOutcome, vlanifOutcome, sshOutcome, vtyOutcome, aclOutcome
        )
        assertEquals(5, items.size)
        assertTrue(items.all { it.status == "pass" })
        assertEquals(5, Validator.summary(items).passCount)
    }

    @Test
    fun securityHelpersWork() {
        assertTrue(Vrp.maskSecrets("local-user netadmin password cipher Secret123").contains("******"))
        assertTrue(Vrp.isPrivateIp("192.168.1.1"))
        assertTrue(Vrp.isPrivateIp("10.1.2.3"))
        assertFalse(Vrp.isPrivateIp("8.8.8.8"))
        assertEquals("0.0.0.255", Vrp.maskToWildcard("255.255.255.0"))
        assertTrue(Vrp.validIp("192.168.10.2"))
        assertFalse(Vrp.validIp("192.168.10.999"))
    }
}
