package com.switchconfig.core

object Templates {
    const val BASELINE_CONTENT: String =
        "system-view\n" +
            "vlan {{mgmt_vlan}}\n" +
            "name MGMT_VLAN\n" +
            "quit\n" +
            "interface Vlanif{{mgmt_vlan}}\n" +
            "ip address {{mgmt_ip}} {{mask}}\n" +
            "description MGMT\n" +
            "quit\n" +
            "acl number {{acl_number}}\n" +
            "rule 5 permit source {{mgmt_net}} {{wildcard}}\n" +
            "quit\n" +
            "stelnet server enable\n" +
            "rsa local-key-pair create\n" +
            "aaa\n" +
            "local-user {{ssh_user}} password cipher {{ssh_pwd}}\n" +
            "local-user {{ssh_user}} service-type ssh\n" +
            "local-user {{ssh_user}} privilege level 15\n" +
            "quit\n" +
            "ssh user {{ssh_user}} service-type stelnet\n" +
            "ssh user {{ssh_user}} authentication-type password\n" +
            "{{ssh_source}}\n" +
            "user-interface vty 0 4\n" +
            "authentication-mode aaa\n" +
            "protocol inbound ssh\n" +
            "idle-timeout 10\n" +
            "acl {{acl_number}} inbound\n" +
            "quit\n" +
            "return\n" +
            "save"

    val BASELINE_VARIABLES: List<VariableDef> = listOf(
        VariableDef("mgmt_vlan", "config.mgmtVlan", "10", "10"),
        VariableDef("mgmt_ip", "config.ip", "192.168.10.2", "192.168.10.2"),
        VariableDef("mask", "config.mask", "255.255.255.0", "255.255.255.0"),
        VariableDef("acl_number", "config.aclNumber", "2000", "2000"),
        VariableDef("mgmt_net", "config.mgmtNet", "192.168.10.0", "192.168.10.0"),
        VariableDef("wildcard", "config.wildcard", "0.0.0.255", "0.0.0.255"),
        VariableDef("ssh_user", "config.sshUser", "netadmin", "netadmin"),
        VariableDef("ssh_pwd", "config.sshPwd", "ChangeMe@2026", ""),
        VariableDef("ssh_source", "tpl.sshSource", "ssh server source-interface Vlanif10", "ssh server source-interface Vlanif10")
    )

    fun baselineTemplate(): TemplateDefinition =
        TemplateDefinition(
            name = "tpl.baselineName",
            description = "tpl.baselineDesc",
            content = BASELINE_CONTENT,
            variables = BASELINE_VARIABLES,
            builtin = true
        )

    fun defaultValues(): Map<String, String> {
        val map = LinkedHashMap<String, String>()
        for (def in BASELINE_VARIABLES) {
            map[def.key] = def.defaultValue
        }
        return map
    }

    fun extractVariables(content: String): List<String> {
        val regex = Regex("\\{\\{\\s*([A-Za-z0-9_]+)\\s*\\}\\}")
        val names = mutableListOf<String>()
        for (match in regex.findAll(content)) {
            val key = match.groupValues[1]
            if (!names.contains(key)) names.add(key)
        }
        return names
    }

    fun render(content: String, values: Map<String, String>): RenderResult {
        val names = extractVariables(content)
        val missing = mutableListOf<String>()
        var text = content
        for (key in names) {
            val raw = values[key]
            val value = raw?.trim() ?: ""
            if (value.isEmpty()) missing.add(key)
            val regex = Regex("\\{\\{\\s*" + key + "\\s*\\}\\}")
            text = regex.replace(text) { value }
        }
        return RenderResult(text, missing, names)
    }

    private fun rsaExpects(): List<ExpectRule> = listOf(
        ExpectRule("Input the (bits in the )?modulus|modulus size", "\r", "next"),
        ExpectRule("\\[Y/N\\]", "y\r", "next"),
        ExpectRule("success|Success|Created", "", "next")
    )

    private fun saveExpects(): List<ExpectRule> = listOf(
        ExpectRule("Are you sure to continue", "y\r", "next")
    )

    fun buildSteps(
        content: String,
        fastTimeout: Int,
        displayTimeout: Int,
        keygenTimeout: Int,
        saveTimeout: Int = 15000
    ): List<CommandStep> {
        val steps = mutableListOf<CommandStep>()
        for (rawLine in content.split("\n")) {
            val command = rawLine.trim()
            if (command.isEmpty()) continue
            if (command.startsWith("#") || command.startsWith("!")) continue
            var timeout = fastTimeout
            var expects = emptyList<ExpectRule>()
            var note = ""
            when {
                command.startsWith("rsa local-key-pair create") -> {
                    timeout = keygenTimeout
                    expects = rsaExpects()
                    note = "RSA key generation"
                }
                command == "save" -> {
                    timeout = if (saveTimeout > 0) saveTimeout else maxOf(fastTimeout, 15000)
                    expects = saveExpects()
                    note = "Save configuration"
                }
                command.startsWith("display ") -> {
                    timeout = displayTimeout
                    note = "Display"
                }
            }
            steps.add(CommandStep(command, expects, timeout, note))
        }
        return steps
    }

    fun maskSecrets(text: String): String = Vrp.maskSecrets(text)

    fun buildVlanPlan(action: String, vlanId: Int, name: String): List<String> {
        if (vlanId !in 1..4094) return emptyList()
        val commands = mutableListOf("system-view")
        if (action == "delete") {
            commands.add("undo vlan $vlanId")
        } else {
            if (action == "rename" && name.trim().isEmpty()) return emptyList()
            commands.add("vlan $vlanId")
            if (name.trim().isNotEmpty()) commands.add("name ${name.trim()}")
            commands.add("quit")
        }
        commands.add("return")
        commands.add("save")
        return commands
    }

    fun buildPortPlan(
        range: String,
        prefix: String,
        mode: String,
        pvid: Int,
        allowed: String,
        tagged: String,
        untagged: String
    ): List<String> {
        val ports = expandPorts(range)
        if (ports.isEmpty()) return emptyList()
        if (mode == "access" && pvid !in 1..4094) return emptyList()
        if (mode == "trunk" && allowed.trim().isEmpty()) return emptyList()
        val commands = mutableListOf("system-view")
        for (port in ports) {
            commands.add("interface $prefix$port")
            when (mode) {
                "access" -> {
                    commands.add("port link-type access")
                    commands.add("port default vlan $pvid")
                }
                "trunk" -> {
                    commands.add("port link-type trunk")
                    if (pvid in 1..4094) commands.add("port trunk pvid vlan $pvid")
                    commands.add("port trunk allow-pass vlan ${allowed.trim()}")
                }
                else -> {
                    commands.add("port link-type hybrid")
                    if (pvid in 1..4094) commands.add("port hybrid pvid vlan $pvid")
                    if (tagged.trim().isNotEmpty()) commands.add("port hybrid tagged vlan ${tagged.trim()}")
                    if (untagged.trim().isNotEmpty()) commands.add("port hybrid untagged vlan ${untagged.trim()}")
                }
            }
            commands.add("quit")
        }
        commands.add("return")
        commands.add("save")
        return commands
    }

    fun buildVlanifPlan(
        vlanId: Int,
        ip: String,
        mask: String,
        gateway: String,
        description: String
    ): List<String> {
        if (vlanId !in 1..4094) return emptyList()
        if (!Vrp.validIp(ip) || !Vrp.validIp(mask)) return emptyList()
        if (gateway.trim().isNotEmpty() && !Vrp.validIp(gateway)) return emptyList()
        val commands = mutableListOf("system-view")
        commands.add("interface Vlanif$vlanId")
        commands.add("ip address ${ip.trim()} ${mask.trim()}")
        if (description.trim().isNotEmpty()) commands.add("description ${description.trim()}")
        commands.add("quit")
        if (gateway.trim().isNotEmpty()) {
            commands.add("ip route-static 0.0.0.0 0.0.0.0 ${gateway.trim()}")
        }
        commands.add("return")
        commands.add("save")
        return commands
    }

    fun buildSshCommands(values: Map<String, String>, gateway: String): List<String> {
        val rendered = render(BASELINE_CONTENT, values)
        if (rendered.missing.isNotEmpty()) return emptyList()
        var content = rendered.text
        if (gateway.trim().isNotEmpty() && Vrp.validIp(gateway)) {
            content = content.replace(
                "\nreturn\nsave",
                "\nip route-static 0.0.0.0 0.0.0.0 ${gateway.trim()}\nreturn\nsave"
            )
        }
        return content.split("\n").map { it.trim() }.filter { it.isNotEmpty() }
    }

    fun sshValues(
        mgmtVlan: Int,
        ip: String,
        mask: String,
        acl: Int,
        network: String,
        wildcard: String,
        user: String,
        password: String,
        sourceCommand: String
    ): Map<String, String> {
        val map = LinkedHashMap<String, String>()
        map["mgmt_vlan"] = mgmtVlan.toString()
        map["mgmt_ip"] = ip.trim()
        map["mask"] = mask.trim()
        map["acl_number"] = acl.toString()
        map["mgmt_net"] = network.trim()
        map["wildcard"] = wildcard.trim()
        map["ssh_user"] = user.trim()
        map["ssh_pwd"] = password.trim()
        map["ssh_source"] = sourceCommand.trim()
        return map
    }

    fun expandPorts(spec: String): List<Int> {
        val result = mutableListOf<Int>()
        for (partRaw in spec.split(",")) {
            val part = partRaw.trim()
            if (part.isEmpty()) continue
            val dash = part.indexOf('-')
            if (dash > 0) {
                val start = part.substring(0, dash).trim().toIntOrNull()
                val end = part.substring(dash + 1).trim().toIntOrNull()
                if (start == null || end == null || start <= 0 || end < start || end > 96) continue
                for (port in start..end) {
                    if (!result.contains(port)) result.add(port)
                }
            } else {
                val single = part.toIntOrNull()
                if (single != null && single in 1..96 && !result.contains(single)) result.add(single)
            }
        }
        result.sortBy { it }
        return result
    }


    const val AC_CONTENT: String =
        "system-view\n" +
            "sysname {{sysname}}\n" +
            "vlan batch {{mgmt_vlan}} {{service_vlan}}\n" +
            "dhcp enable\n" +
            "ip pool {{pool_name}}\n" +
            "network {{mgmt_net}} mask {{mask}}\n" +
            "gateway-list {{mgmt_gateway}}\n" +
            "quit\n" +
            "interface Vlanif{{mgmt_vlan}}\n" +
            "ip address {{mgmt_ip}} {{mask}}\n" +
            "dhcp select global\n" +
            "description MGMT\n" +
            "quit\n" +
            "interface {{uplink_port}}\n" +
            "port link-type trunk\n" +
            "port trunk allow-pass vlan {{mgmt_vlan}} {{service_vlan}}\n" +
            "quit\n" +
            "capwap source interface Vlanif{{mgmt_vlan}}\n" +
            "wlan\n" +
            "regulatory-domain-profile name {{reg_domain}}\n" +
            "country-code {{country_code}}\n" +
            "quit\n" +
            "ap-group name {{ap_group}}\n" +
            "regulatory-domain-profile {{reg_domain}}\n" +
            "quit\n" +
            "quit\n" +
            "stelnet server enable\n" +
            "rsa local-key-pair create\n" +
            "aaa\n" +
            "local-user {{ssh_user}} password cipher {{ssh_pwd}}\n" +
            "local-user {{ssh_user}} service-type ssh\n" +
            "local-user {{ssh_user}} privilege level 15\n" +
            "quit\n" +
            "ssh user {{ssh_user}} service-type stelnet\n" +
            "ssh user {{ssh_user}} authentication-type password\n" +
            "{{ssh_source}}\n" +
            "user-interface vty 0 4\n" +
            "authentication-mode aaa\n" +
            "protocol inbound ssh\n" +
            "idle-timeout 10\n" +
            "quit\n" +
            "return\n" +
            "save"

    val AC_VARIABLES: List<VariableDef> = listOf(
        VariableDef("sysname", "tpl.sysname", "AC-01", "AC-01"),
        VariableDef("mgmt_vlan", "config.mgmtVlan", "10", "10"),
        VariableDef("service_vlan", "tpl.serviceVlan", "20", "20"),
        VariableDef("mgmt_ip", "config.ip", "192.168.10.2", "192.168.10.2"),
        VariableDef("mask", "config.mask", "255.255.255.0", "255.255.255.0"),
        VariableDef("mgmt_net", "config.mgmtNet", "192.168.10.0", "192.168.10.0"),
        VariableDef("mgmt_gateway", "tpl.gateway", "192.168.10.1", "192.168.10.1"),
        VariableDef("pool_name", "tpl.poolName", "MGMT_POOL", "MGMT_POOL"),
        VariableDef("uplink_port", "tpl.uplinkPort", "GigabitEthernet0/0/1", "GigabitEthernet0/0/1"),
        VariableDef("reg_domain", "tpl.regDomain", "CN-DOMAIN", "CN-DOMAIN"),
        VariableDef("country_code", "tpl.countryCode", "cn", "cn"),
        VariableDef("ap_group", "tpl.apGroup", "default", "default"),
        VariableDef("ssh_user", "config.sshUser", "netadmin", "netadmin"),
        VariableDef("ssh_pwd", "config.sshPwd", "ChangeMe@2026", ""),
        VariableDef("ssh_source", "tpl.sshSource", "ssh server source-interface Vlanif10", "ssh server source-interface Vlanif10")
    )

    const val FW_CONTENT: String =
        "system-view\n" +
            "sysname {{sysname}}\n" +
            "interface {{mgmt_port}}\n" +
            "ip address {{mgmt_ip}} {{mask}}\n" +
            "service-manage https permit\n" +
            "service-manage ssh permit\n" +
            "service-manage ping permit\n" +
            "quit\n" +
            "interface {{wan_port}}\n" +
            "ip address {{wan_ip}} {{wan_mask}}\n" +
            "quit\n" +
            "firewall zone trust\n" +
            "add interface {{mgmt_port}}\n" +
            "quit\n" +
            "firewall zone untrust\n" +
            "add interface {{wan_port}}\n" +
            "quit\n" +
            "security-policy\n" +
            "rule name trust_to_untrust\n" +
            "source-zone trust\n" +
            "destination-zone untrust\n" +
            "action permit\n" +
            "quit\n" +
            "quit\n" +
            "ip route-static 0.0.0.0 0.0.0.0 {{wan_gateway}}\n" +
            "aaa\n" +
            "manager-user {{ssh_user}}\n" +
            "password cipher {{ssh_pwd}}\n" +
            "service-type ssh\n" +
            "level 15\n" +
            "quit\n" +
            "quit\n" +
            "stelnet server enable\n" +
            "ssh user {{ssh_user}} authentication-type password\n" +
            "ssh user {{ssh_user}} service-type stelnet\n" +
            "user-interface vty 0 4\n" +
            "authentication-mode aaa\n" +
            "protocol inbound ssh\n" +
            "quit\n" +
            "return\n" +
            "save"

    val FW_VARIABLES: List<VariableDef> = listOf(
        VariableDef("sysname", "tpl.sysname", "FW-01", "FW-01"),
        VariableDef("mgmt_port", "tpl.mgmtPort", "GigabitEthernet1/0/1", "GigabitEthernet1/0/1"),
        VariableDef("mgmt_ip", "config.ip", "192.168.10.1", "192.168.10.1"),
        VariableDef("mask", "config.mask", "255.255.255.0", "255.255.255.0"),
        VariableDef("wan_port", "tpl.wanPort", "GigabitEthernet1/0/2", "GigabitEthernet1/0/2"),
        VariableDef("wan_ip", "tpl.wanIp", "203.0.113.2", "203.0.113.2"),
        VariableDef("wan_mask", "tpl.wanMask", "255.255.255.0", "255.255.255.0"),
        VariableDef("wan_gateway", "tpl.wanGateway", "203.0.113.1", "203.0.113.1"),
        VariableDef("ssh_user", "config.sshUser", "netadmin", "netadmin"),
        VariableDef("ssh_pwd", "config.sshPwd", "ChangeMe@2026", "")
    )

    const val ROUTER_CONTENT: String =
        "system-view\n" +
            "sysname {{sysname}}\n" +
            "vlan batch {{mgmt_vlan}}\n" +
            "interface Vlanif{{mgmt_vlan}}\n" +
            "ip address {{mgmt_ip}} {{mask}}\n" +
            "quit\n" +
            "interface {{lan_port}}\n" +
            "port link-type access\n" +
            "port default vlan {{mgmt_vlan}}\n" +
            "quit\n" +
            "dhcp enable\n" +
            "ip pool {{pool_name}}\n" +
            "network {{mgmt_net}} mask {{mask}}\n" +
            "gateway-list {{mgmt_gateway}}\n" +
            "dns-list {{dns}}\n" +
            "quit\n" +
            "ip route-static 0.0.0.0 0.0.0.0 {{gateway}}\n" +
            "stelnet server enable\n" +
            "rsa local-key-pair create\n" +
            "aaa\n" +
            "local-user {{ssh_user}} password cipher {{ssh_pwd}}\n" +
            "local-user {{ssh_user}} service-type ssh\n" +
            "local-user {{ssh_user}} privilege level 15\n" +
            "quit\n" +
            "ssh user {{ssh_user}} service-type stelnet\n" +
            "ssh user {{ssh_user}} authentication-type password\n" +
            "{{ssh_source}}\n" +
            "user-interface vty 0 4\n" +
            "authentication-mode aaa\n" +
            "protocol inbound ssh\n" +
            "quit\n" +
            "return\n" +
            "save"

    val ROUTER_VARIABLES: List<VariableDef> = listOf(
        VariableDef("sysname", "tpl.sysname", "AR-01", "AR-01"),
        VariableDef("mgmt_vlan", "config.mgmtVlan", "10", "10"),
        VariableDef("lan_port", "tpl.lanPort", "GigabitEthernet0/0/1", "GigabitEthernet0/0/1"),
        VariableDef("mgmt_ip", "config.ip", "192.168.10.1", "192.168.10.1"),
        VariableDef("mask", "config.mask", "255.255.255.0", "255.255.255.0"),
        VariableDef("mgmt_net", "config.mgmtNet", "192.168.10.0", "192.168.10.0"),
        VariableDef("mgmt_gateway", "tpl.gateway", "192.168.10.1", "192.168.10.1"),
        VariableDef("pool_name", "tpl.poolName", "LAN_POOL", "LAN_POOL"),
        VariableDef("dns", "tpl.dns", "114.114.114.114", "114.114.114.114"),
        VariableDef("gateway", "config.gateway", "192.168.10.254", "192.168.10.254"),
        VariableDef("ssh_user", "config.sshUser", "netadmin", "netadmin"),
        VariableDef("ssh_pwd", "config.sshPwd", "ChangeMe@2026", ""),
        VariableDef("ssh_source", "tpl.sshSource", "ssh server source-interface Vlanif10", "ssh server source-interface Vlanif10")
    )

    val BUILTIN_TEMPLATES: List<BuiltinTemplate> = listOf(
        BuiltinTemplate("switch", "tpl.baselineName", "tpl.baselineDesc", BASELINE_CONTENT, BASELINE_VARIABLES, "switch"),
        BuiltinTemplate("ac", "tpl.acName", "tpl.acDesc", AC_CONTENT, AC_VARIABLES, "ac"),
        BuiltinTemplate("firewall", "tpl.fwName", "tpl.fwDesc", FW_CONTENT, FW_VARIABLES, "firewall"),
        BuiltinTemplate("router", "tpl.routerName", "tpl.routerDesc", ROUTER_CONTENT, ROUTER_VARIABLES, "router")
    )

    val DEVICE_MODELS: List<DeviceModel> = listOf(
        DeviceModel("s2700", "S2700 / S3700", "switch", "Ethernet0/0/", "ssh server source-interface Vlanif{{mgmt_vlan}}", "VRP5"),
        DeviceModel("s5700", "S5700 / S5720 / S5735", "switch", "GigabitEthernet0/0/", "ssh server source-interface Vlanif{{mgmt_vlan}}", "VRP5"),
        DeviceModel("s6700", "S6700 / S6720 (10GE)", "switch", "XGigabitEthernet0/0/", "ssh server-source -i Vlanif{{mgmt_vlan}}", "VRP8"),
        DeviceModel("s7700", "S7700 / S9700 / S12700", "switch", "GigabitEthernet0/0/", "ssh server-source all-interface", "VRP8"),
        DeviceModel("ac6005", "AC6005 / AC6605", "ac", "GigabitEthernet0/0/", "ssh server source-interface Vlanif{{mgmt_vlan}}", "V200"),
        DeviceModel("usg6000", "USG6000 / USG6000E", "firewall", "GigabitEthernet1/0/", "", "USG"),
        DeviceModel("ar", "AR1200 / AR2200 / AR6000", "router", "GigabitEthernet0/0/", "ssh server source-interface Vlanif{{mgmt_vlan}}", "VRP5")
    )

    fun getBuiltinTemplate(id: String): BuiltinTemplate =
        BUILTIN_TEMPLATES.firstOrNull { it.id == id } ?: BUILTIN_TEMPLATES[0]

    fun getDeviceModel(id: String): DeviceModel =
        DEVICE_MODELS.firstOrNull { it.id == id } ?: DEVICE_MODELS[1]

    fun matchDeviceModel(series: String): DeviceModel {
        val text = series.uppercase().trim()
        return when {
            text.startsWith("AC") || text.startsWith("ACU") -> getDeviceModel("ac6005")
            text.startsWith("USG") -> getDeviceModel("usg6000")
            text.startsWith("AR") -> getDeviceModel("ar")
            text.startsWith("S27") || text.startsWith("S37") || text.startsWith("S17") -> getDeviceModel("s2700")
            text.startsWith("S67") -> getDeviceModel("s6700")
            text.startsWith("S77") || text.startsWith("S79") || text.startsWith("S97") ||
                text.startsWith("S127") || text.startsWith("CE") -> getDeviceModel("s7700")
            else -> getDeviceModel("s5700")
        }
    }

    fun applyModelDefaults(values: MutableMap<String, String>, modelId: String): MutableMap<String, String> {
        val model = getDeviceModel(modelId)
        if (values.containsKey("uplink_port")) values["uplink_port"] = model.ifPrefix + "1"
        if (values.containsKey("lan_port")) values["lan_port"] = model.ifPrefix + "1"
        if (values.containsKey("mgmt_port")) values["mgmt_port"] = model.ifPrefix + "1"
        if (values.containsKey("wan_port")) values["wan_port"] = model.ifPrefix + "2"
        if (values.containsKey("ssh_source")) {
            val vlan = values["mgmt_vlan"] ?: ""
            val source = model.sshSource.replace("{{mgmt_vlan}}", vlan)
            if (source.isNotEmpty()) values["ssh_source"] = source
        }
        return values
    }

}
