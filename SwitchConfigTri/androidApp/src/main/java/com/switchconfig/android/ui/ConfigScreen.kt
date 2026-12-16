package com.switchconfig.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import com.switchconfig.core.Templates
import com.switchconfig.core.Vrp
import kotlinx.coroutines.launch

private data class ConfigPlan(
    val commands: List<String>,
    val highRisk: Boolean,
    val vlanId: Int,
    val acl: Int,
    val warning: String
)

@Composable
fun ConfigScreen(
    vm: MainViewModel,
    str: Strings,
    onOpenTerminal: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings by vm.settings.collectAsState()
    val connected by vm.connected.collectAsState()
    val authPrompt by vm.authPrompt.collectAsState()
    val verify by vm.verifyUi.collectAsState()
    val verifying by vm.verifyLoading.collectAsState()

    var tab by rememberSaveable { mutableStateOf("vlan") }
    var attempted by rememberSaveable { mutableStateOf(false) }

    var vlanAction by rememberSaveable { mutableStateOf("create") }
    var vlanId by rememberSaveable { mutableStateOf("10") }
    var vlanName by rememberSaveable { mutableStateOf("MGMT_VLAN") }

    var portRange by rememberSaveable { mutableStateOf("1") }
    var portMode by rememberSaveable { mutableStateOf("access") }
    var portPvid by rememberSaveable { mutableStateOf("10") }
    var portAllowed by rememberSaveable { mutableStateOf("10") }
    var portTagged by rememberSaveable { mutableStateOf("") }
    var portUntagged by rememberSaveable { mutableStateOf("") }
    var ifPrefix by rememberSaveable { mutableStateOf("GigabitEthernet0/0/") }

    var vlanifId by rememberSaveable { mutableStateOf("10") }
    var vlanifIp by rememberSaveable { mutableStateOf("192.168.10.2") }
    var vlanifMask by rememberSaveable { mutableStateOf("255.255.255.0") }
    var vlanifDesc by rememberSaveable { mutableStateOf("MGMT") }
    var vlanifGateway by rememberSaveable { mutableStateOf("") }

    var mgmtVlan by rememberSaveable { mutableStateOf("10") }
    var mgmtIp by rememberSaveable { mutableStateOf("192.168.10.2") }
    var mgmtMask by rememberSaveable { mutableStateOf("255.255.255.0") }
    var aclNumber by rememberSaveable { mutableStateOf("2000") }
    var mgmtNet by rememberSaveable { mutableStateOf("192.168.10.0") }
    var wildcard by rememberSaveable { mutableStateOf("0.0.0.255") }
    var autoWildcard by rememberSaveable { mutableStateOf(true) }
    var sshUser by rememberSaveable { mutableStateOf("netadmin") }
    var sshPwd by rememberSaveable { mutableStateOf("") }
    var sshGateway by rememberSaveable { mutableStateOf("") }
    var sshSource by rememberSaveable { mutableStateOf("ssh server source-interface Vlanif10") }

    var showConfirm by remember { mutableStateOf(false) }
    var pendingCommands by remember { mutableStateOf<List<String>>(emptyList()) }
    var pendingVlan by remember { mutableStateOf(0) }
    var pendingAcl by remember { mutableStateOf(0) }
    var pendingHighRisk by remember { mutableStateOf(false) }
    var pendingMessage by remember { mutableStateOf("") }

    fun validationError(): String {
        return when (tab) {
            "vlan" -> {
                val id = vlanId.trim().toIntOrNull() ?: 0
                when {
                    id !in 1..4094 -> str.t("config.invalidVlan")
                    vlanAction == "rename" && vlanName.trim().isEmpty() ->
                        str.t("common.pleaseInput") + " " + str.t("config.vlanName")
                    else -> ""
                }
            }
            "port" -> {
                val ports = Templates.expandPorts(portRange)
                val pvid = portPvid.trim().toIntOrNull() ?: 0
                when {
                    ports.isEmpty() -> str.t("config.portHint")
                    portMode == "access" && pvid !in 1..4094 -> str.t("config.invalidVlan")
                    portMode == "trunk" && portAllowed.trim().isEmpty() ->
                        str.t("common.pleaseInput") + " " + str.t("config.allowedVlans")
                    ifPrefix.trim().isEmpty() ->
                        str.t("common.pleaseInput") + " " + str.t("config.interface")
                    else -> ""
                }
            }
            "vlanif" -> {
                val id = vlanifId.trim().toIntOrNull() ?: 0
                when {
                    id !in 1..4094 -> str.t("config.invalidVlan")
                    !Vrp.validIp(vlanifIp) -> str.t("config.invalidIp")
                    !Vrp.validIp(vlanifMask) -> str.t("config.invalidMask")
                    vlanifGateway.trim().isNotEmpty() && !Vrp.validIp(vlanifGateway) ->
                        str.t("config.invalidIp")
                    else -> ""
                }
            }
            else -> {
                val id = mgmtVlan.trim().toIntOrNull() ?: 0
                val acl = aclNumber.trim().toIntOrNull() ?: 0
                when {
                    id !in 1..4094 -> str.t("config.invalidVlan")
                    !Vrp.validIp(mgmtIp) -> str.t("config.invalidIp")
                    !Vrp.validIp(mgmtMask) -> str.t("config.invalidMask")
                    !Vrp.validIp(mgmtNet) -> str.t("config.invalidIp")
                    acl !in 2000..3999 -> str.t("config.invalidAcl")
                    !Vrp.validIp(wildcard) -> str.t("config.invalidWildcard")
                    sshUser.trim().isEmpty() ->
                        str.t("common.pleaseInput") + " " + str.t("config.sshUser")
                    sshPwd.trim().isEmpty() ->
                        str.t("common.pleaseInput") + " " + str.t("config.sshPwd")
                    sshSource.trim().isEmpty() ->
                        str.t("common.pleaseInput") + " " + str.t("tpl.sshSource")
                    sshGateway.trim().isNotEmpty() && !Vrp.validIp(sshGateway) ->
                        str.t("config.invalidIp")
                    else -> ""
                }
            }
        }
    }

    fun buildPlan(): ConfigPlan {
        val error = validationError()
        if (error.isNotEmpty()) return ConfigPlan(emptyList(), false, 0, 0, "")
        return when (tab) {
            "vlan" -> {
                val id = vlanId.trim().toIntOrNull() ?: 0
                val commands = Templates.buildVlanPlan(vlanAction, id, vlanName)
                val delete = vlanAction == "delete"
                ConfigPlan(
                    commands = commands,
                    highRisk = delete,
                    vlanId = if (delete) 0 else id,
                    acl = 0,
                    warning = if (delete) str.t("config.deleteVlanWarn") else ""
                )
            }
            "port" -> {
                val pvid = portPvid.trim().toIntOrNull() ?: 0
                val commands = Templates.buildPortPlan(
                    range = portRange,
                    prefix = ifPrefix,
                    mode = portMode,
                    pvid = pvid,
                    allowed = portAllowed,
                    tagged = portTagged,
                    untagged = portUntagged
                )
                ConfigPlan(
                    commands = commands,
                    highRisk = false,
                    vlanId = if (portMode == "access") pvid else 0,
                    acl = 0,
                    warning = ""
                )
            }
            "vlanif" -> {
                val id = vlanifId.trim().toIntOrNull() ?: 0
                val commands = Templates.buildVlanifPlan(
                    vlanId = id,
                    ip = vlanifIp,
                    mask = vlanifMask,
                    gateway = vlanifGateway,
                    description = vlanifDesc
                )
                ConfigPlan(
                    commands = commands,
                    highRisk = true,
                    vlanId = id,
                    acl = 0,
                    warning = ""
                )
            }
            else -> {
                val id = mgmtVlan.trim().toIntOrNull() ?: 0
                val acl = aclNumber.trim().toIntOrNull() ?: 0
                val values = Templates.sshValues(
                    mgmtVlan = id,
                    ip = mgmtIp,
                    mask = mgmtMask,
                    acl = acl,
                    network = mgmtNet,
                    wildcard = wildcard,
                    user = sshUser,
                    password = sshPwd,
                    sourceCommand = sshSource
                )
                val commands = Templates.buildSshCommands(values, sshGateway)
                ConfigPlan(
                    commands = commands,
                    highRisk = true,
                    vlanId = id,
                    acl = acl,
                    warning = ""
                )
            }
        }
    }

    val plan = buildPlan()
    val error = validationError()
    val preview = Vrp.maskSecrets(plan.commands.joinToString("\n"))

    fun deploy() {
        attempted = true
        if (authPrompt.isNotEmpty()) {
            showToast(context, str.t("err.loginRequired"))
            return
        }
        if (!connected) {
            showToast(context, str.t("common.connectFirst"))
            return
        }
        if (plan.commands.isEmpty()) {
            showToast(context, error.ifEmpty { str.t("config.noCommands") })
            return
        }
        val blocked = vm.firstBlocked(plan.commands)
        if (blocked != null) {
            showToast(
                context,
                if (!settings.expertMode) {
                    str.t("common.expertModeRequired") + "：" + blocked.first
                } else {
                    str.t("common.blockedByWhitelist") + "：" + blocked.first
                }
            )
            return
        }
        pendingCommands = plan.commands
        pendingVlan = plan.vlanId
        pendingAcl = plan.acl
        pendingHighRisk = plan.highRisk
        var message = preview
        if (message.length > 1200) message = message.take(1200) + "\n…"
        if (plan.warning.isNotEmpty()) message = plan.warning + "\n\n" + message
        pendingMessage = message
        showConfirm = true
    }

    fun manualVerify() {
        if (!connected) {
            showToast(context, str.t("common.connectFirst"))
            return
        }
        if (authPrompt.isNotEmpty()) {
            showToast(context, str.t("err.loginRequired"))
            return
        }
        if (plan.vlanId <= 0) {
            showToast(context, str.t("config.noCommands"))
            return
        }
        scope.launch {
            vm.verifyBaseline(plan.vlanId, plan.acl)
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("config.title"),
            subtitle = str.t("config.subtitle"),
            connected = connected
        )

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(AppColors.CardAlt)
                .border(1.dp, AppColors.Border, RoundedCornerShape(12.dp))
                .padding(4.dp)
        ) {
            listOf(
                "vlan" to str.t("config.vlan"),
                "port" to str.t("config.port"),
                "vlanif" to str.t("config.vlanif"),
                "ssh" to str.t("config.ssh")
            ).forEach { (key, label) ->
                Text(
                    text = label,
                    fontSize = 12.sp,
                    fontWeight = if (tab == key) FontWeight.Bold else FontWeight.Normal,
                    color = if (tab == key) AppColors.AccentInk else AppColors.TextSub,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(9.dp))
                        .background(if (tab == key) AppColors.Accent else AppColors.CardAlt)
                        .clickable {
                            tab = key
                            attempted = false
                            vm.clearVerify()
                        }
                        .padding(vertical = 9.dp)
                )
            }
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            if (authPrompt.isNotEmpty()) {
                CardBox(spacing = 8.dp) {
                    Text(
                        text = str.t("term.loginTitle") + " · " + str.t("term.pendingAuth"),
                        fontSize = 12.sp,
                        color = AppColors.Warn
                    )
                    Text(
                        text = str.t("term.loginHint"),
                        fontSize = 10.sp,
                        color = AppColors.TextFaint
                    )
                    ActionButton(
                        text = str.t("term.submit"),
                        onClick = onOpenTerminal,
                        compact = true,
                        tone = ButtonTone.Warn
                    )
                }
            }

            if (tab == "vlan") {
                CardBox {
                    ChipRow {
                        ChipButton(
                            text = str.t("config.createVlan"),
                            selected = vlanAction == "create",
                            onClick = { vlanAction = "create" }
                        )
                        ChipButton(
                            text = str.t("config.renameVlan"),
                            selected = vlanAction == "rename",
                            onClick = { vlanAction = "rename" }
                        )
                        ChipButton(
                            text = str.t("config.deleteVlan"),
                            selected = vlanAction == "delete",
                            onClick = { vlanAction = "delete" }
                        )
                    }
                    Field(
                        str = str,
                        label = str.t("config.vlanId"),
                        value = vlanId,
                        onValueChange = { vlanId = it },
                        placeholder = "1-4094",
                        required = true,
                        numeric = true
                    )
                    if (vlanAction != "delete") {
                        Field(
                            str = str,
                            label = str.t("config.vlanName"),
                            value = vlanName,
                            onValueChange = { vlanName = it },
                            placeholder = "MGMT_VLAN",
                            required = vlanAction == "rename"
                        )
                    }
                    if (vlanAction == "delete") {
                        InfoBanner(text = str.t("config.deleteVlanWarn"), tone = PillTone.Warn)
                    }
                }
            } else if (tab == "port") {
                CardBox {
                    ChipRow {
                        ChipButton(
                            text = str.t("config.access"),
                            selected = portMode == "access",
                            onClick = { portMode = "access" }
                        )
                        ChipButton(
                            text = str.t("config.trunk"),
                            selected = portMode == "trunk",
                            onClick = { portMode = "trunk" }
                        )
                        ChipButton(
                            text = str.t("config.hybrid"),
                            selected = portMode == "hybrid",
                            onClick = { portMode = "hybrid" }
                        )
                    }
                    Field(
                        str = str,
                        label = str.t("config.portRange"),
                        value = portRange,
                        onValueChange = { portRange = it },
                        placeholder = "1-8",
                        required = true,
                        helper = str.t("config.portHint")
                    )
                    Field(
                        str = str,
                        label = str.t("config.interface"),
                        value = ifPrefix,
                        onValueChange = { ifPrefix = it },
                        placeholder = "GigabitEthernet0/0/",
                        required = true
                    )
                    Field(
                        str = str,
                        label = str.t("config.pvid"),
                        value = portPvid,
                        onValueChange = { portPvid = it },
                        placeholder = "10",
                        required = portMode == "access",
                        numeric = true
                    )
                    if (portMode == "trunk") {
                        Field(
                            str = str,
                            label = str.t("config.allowedVlans"),
                            value = portAllowed,
                            onValueChange = { portAllowed = it },
                            placeholder = "10 20 30",
                            required = true,
                            helper = str.t("config.vlanListHint")
                        )
                    }
                    if (portMode == "hybrid") {
                        Field(
                            str = str,
                            label = str.t("config.taggedVlans"),
                            value = portTagged,
                            onValueChange = { portTagged = it },
                            placeholder = "10 20",
                            helper = str.t("config.vlanListHint")
                        )
                        Field(
                            str = str,
                            label = str.t("config.untaggedVlans"),
                            value = portUntagged,
                            onValueChange = { portUntagged = it },
                            placeholder = "30",
                            helper = str.t("config.vlanListHint")
                        )
                    }
                }
            } else if (tab == "vlanif") {
                CardBox {
                    Field(
                        str = str,
                        label = str.t("config.vlanId"),
                        value = vlanifId,
                        onValueChange = { vlanifId = it },
                        placeholder = "10",
                        required = true,
                        numeric = true
                    )
                    Field(
                        str = str,
                        label = str.t("config.ip"),
                        value = vlanifIp,
                        onValueChange = { vlanifIp = it },
                        placeholder = "192.168.10.2",
                        required = true
                    )
                    Field(
                        str = str,
                        label = str.t("config.mask"),
                        value = vlanifMask,
                        onValueChange = { vlanifMask = it },
                        placeholder = "255.255.255.0",
                        required = true
                    )
                    Field(
                        str = str,
                        label = str.t("config.gateway"),
                        value = vlanifGateway,
                        onValueChange = { vlanifGateway = it },
                        placeholder = "192.168.10.1"
                    )
                    Field(
                        str = str,
                        label = str.t("config.desc"),
                        value = vlanifDesc,
                        onValueChange = { vlanifDesc = it },
                        placeholder = "MGMT"
                    )
                }
            } else {
                CardBox {
                    Text(
                        text = str.t("config.sshBaselineDesc"),
                        fontSize = 11.sp,
                        lineHeight = 17.sp,
                        color = AppColors.TextSub
                    )
                    Field(
                        str = str,
                        label = str.t("config.mgmtVlan"),
                        value = mgmtVlan,
                        onValueChange = {
                            mgmtVlan = it
                            sshSource = "ssh server source-interface Vlanif" + it.trim()
                        },
                        placeholder = "10",
                        required = true,
                        numeric = true
                    )
                    Field(
                        str = str,
                        label = str.t("config.ip"),
                        value = mgmtIp,
                        onValueChange = { mgmtIp = it },
                        placeholder = "192.168.10.2",
                        required = true
                    )
                    Field(
                        str = str,
                        label = str.t("config.mask"),
                        value = mgmtMask,
                        onValueChange = {
                            mgmtMask = it
                            if (autoWildcard) {
                                wildcard = Vrp.maskToWildcard(it)
                            }
                        },
                        placeholder = "255.255.255.0",
                        required = true
                    )
                    Field(
                        str = str,
                        label = str.t("config.gateway"),
                        value = sshGateway,
                        onValueChange = { sshGateway = it },
                        placeholder = "192.168.10.1"
                    )
                    Field(
                        str = str,
                        label = str.t("config.aclNumber"),
                        value = aclNumber,
                        onValueChange = { aclNumber = it },
                        placeholder = "2000",
                        required = true,
                        numeric = true
                    )
                    Field(
                        str = str,
                        label = str.t("config.mgmtNet"),
                        value = mgmtNet,
                        onValueChange = { mgmtNet = it },
                        placeholder = "192.168.10.0",
                        required = true
                    )
                    LabeledSwitch(
                        title = str.t("config.wildcard"),
                        subtitle = str.t("config.wildcardAuto"),
                        checked = autoWildcard,
                        onCheckedChange = { enabled ->
                            autoWildcard = enabled
                            if (enabled) {
                                wildcard = Vrp.maskToWildcard(mgmtMask)
                            }
                        }
                    )
                    Field(
                        str = str,
                        label = str.t("config.wildcard"),
                        value = wildcard,
                        onValueChange = { wildcard = it },
                        placeholder = "0.0.0.255",
                        required = true
                    )
                    Field(
                        str = str,
                        label = str.t("config.sshUser"),
                        value = sshUser,
                        onValueChange = { sshUser = it },
                        placeholder = "netadmin",
                        required = true
                    )
                    Field(
                        str = str,
                        label = str.t("config.sshPwd"),
                        value = sshPwd,
                        onValueChange = { sshPwd = it },
                        placeholder = "ChangeMe@2026",
                        required = true,
                        password = true,
                        helper = str.t("config.sshPwdHint"),
                        imeAction = androidx.compose.ui.text.input.ImeAction.Done
                    )
                    Field(
                        str = str,
                        label = str.t("tpl.sshSource"),
                        value = sshSource,
                        onValueChange = { sshSource = it },
                        placeholder = "ssh server source-interface Vlanif10",
                        required = true,
                        helper = "VRP8: ssh server source-address " + mgmtIp
                    )
                }
            }

            CommandPreview(
                str = str,
                text = preview,
                title = str.t("config.preview"),
                hint = if (plan.commands.isNotEmpty()) {
                    plan.commands.size.toString() + " " + str.t("config.commands")
                } else {
                    ""
                },
                height = 190
            )

            if (plan.highRisk) {
                InfoBanner(text = str.t("common.highRisk"), tone = PillTone.Warn)
            }
            if (attempted && error.isNotEmpty()) {
                InfoBanner(text = error, tone = PillTone.Danger)
            }
            if (tab == "ssh" && sshPwd.isNotEmpty()) {
                InfoBanner(text = str.t("config.secretMasked"), tone = PillTone.Info)
            }

            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                ActionButton(
                    text = str.t("config.run"),
                    onClick = { deploy() },
                    modifier = Modifier.weight(1f),
                    tone = ButtonTone.Accent,
                    enabled = connected && authPrompt.isEmpty()
                )
                ActionButton(
                    text = str.t("config.validate"),
                    onClick = { manualVerify() },
                    modifier = Modifier.weight(1f),
                    tone = ButtonTone.Ghost,
                    enabled = connected && authPrompt.isEmpty() && !verifying
                )
            }

            if (!connected) {
                InfoBanner(text = str.t("config.needConnected"), tone = PillTone.Warn)
            }

            if (verify != null || verifying) {
                VerifyView(
                    str = str,
                    items = verify?.items ?: emptyList(),
                    summaryText = verify?.summaryText ?: "",
                    loading = verifying
                )
            }

            Text(
                text = str.t("home.safetyText"),
                fontSize = 9.sp,
                lineHeight = 14.sp,
                color = AppColors.TextFaint
            )
        }
    }

    if (showConfirm) {
        ConfirmDialog(
            str = str,
            title = if (pendingHighRisk) str.t("common.highRisk") else str.t("common.confirmTitle"),
            message = pendingMessage,
            confirmText = str.t("common.execute"),
            requireNote = pendingHighRisk,
            onConfirm = { note ->
                showConfirm = false
                val started = vm.startConfigDeploy(
                    commands = pendingCommands,
                    note = note,
                    verifyVlan = pendingVlan,
                    verifyAcl = pendingAcl
                )
                if (!started) {
                    showToast(context, str.t("err.busy"))
                }
            },
            onDismiss = { showConfirm = false },
            danger = pendingHighRisk
        )
    }
}

