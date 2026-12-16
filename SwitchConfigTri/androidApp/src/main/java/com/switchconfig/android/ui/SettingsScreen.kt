package com.switchconfig.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.material3.HorizontalDivider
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.DataBackup
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.SettingsStore
import com.switchconfig.android.Strings
import com.switchconfig.core.Vrp
import kotlinx.coroutines.launch

@Composable
fun SettingsScreen(
    vm: MainViewModel,
    str: Strings,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings by vm.settings.collectAsState()
    val projects by vm.repo.projects.collectAsState(initial = emptyList())
    val devices by vm.repo.devices.collectAsState(initial = emptyList())
    val backups by vm.repo.backups.collectAsState(initial = emptyList())
    val auditCount by vm.repo.auditCount.collectAsState(initial = 0)

    var fastText by rememberSaveable { mutableStateOf(settings.fastTimeout.toString()) }
    var displayText by rememberSaveable { mutableStateOf(settings.displayTimeout.toString()) }
    var keygenText by rememberSaveable { mutableStateOf(settings.keygenTimeout.toString()) }
    var saveText by rememberSaveable { mutableStateOf(settings.saveTimeout.toString()) }
    var operatorText by rememberSaveable { mutableStateOf(settings.operator) }
    var showAllAudit by rememberSaveable { mutableStateOf(false) }
    var showExpertConfirm by remember { mutableStateOf(false) }
    var sshIp by rememberSaveable { mutableStateOf("192.168.10.2") }
    var sshPort by rememberSaveable { mutableStateOf("22") }
    var sshTesting by remember { mutableStateOf(false) }
    var sshResult by remember { mutableStateOf("") }
    var sshOk by remember { mutableStateOf(false) }
    var dbPassword by rememberSaveable { mutableStateOf("") }
    var dbPath by rememberSaveable { mutableStateOf("") }
    var dbBusy by remember { mutableStateOf(false) }
    var auditVerifyText by remember { mutableStateOf("") }

    val auditsFlow = remember(showAllAudit) {
        vm.repo.audits(if (showAllAudit) 100 else 10)
    }
    val audits by auditsFlow.collectAsState(initial = emptyList())

    fun saveSettings() {
        val ok = vm.saveSettings(
            fastText = fastText,
            displayText = displayText,
            keygenText = keygenText,
            saveText = saveText,
            operatorText = operatorText,
            autoVerify = settings.autoVerify
        )
        showToast(
            context,
            if (ok) str.t("set.saved") else str.t("set.timeoutInvalid")
        )
    }

    fun backupDb() {
        dbBusy = true
        scope.launch {
            try {
                dbPath = DataBackup.export(context, dbPassword)
                showToast(context, str.t("db.exported") + "：" + dbPath)
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
            dbBusy = false
        }
    }

    fun restoreDb() {
        if (dbPath.trim().isEmpty()) {
            showToast(context, str.t("db.pathRequired"))
            return
        }
        dbBusy = true
        scope.launch {
            val ok = DataBackup.import(context, dbPath.trim(), dbPassword)
            dbBusy = false
            showToast(context, if (ok) str.t("db.restored") else str.t("common.operationFailed"))
        }
    }

    fun verifyChain() {
        scope.launch {
            val (ok, id) = vm.repo.verifyAuditChain()
            auditVerifyText = if (ok) str.t("set.chainOk") else str.t("set.chainBroken") + " #$id"
        }
    }

    fun exportAudit() {
        scope.launch {
            try {
                val list = vm.repo.listAudits(500)
                val content = buildString {
                    append("SwitchConfig audit log\n")
                    append(com.switchconfig.android.nowIso())
                    append("\ntime\ttype\toperator\tresult\tdevice\tdetail\tremark\n")
                    for (item in list) {
                        val detail = item.commandContent
                            .replace("\n", " | ")
                            .replace("\t", " ")
                        append(item.operateTime).append('\t')
                        append(item.operateType).append('\t')
                        append(item.operator).append('\t')
                        append(item.result).append('\t')
                        append(item.deviceId).append('\t')
                        append(detail).append('\t')
                        append(item.remark.replace("\t", " ").replace("\n", " "))
                        append('\n')
                    }
                }
                val path = vm.saveExport("audit", "csv", content)
                showToast(
                    context,
                    if (path != null) {
                        str.t("set.auditExported") + "：" + path
                    } else {
                        str.t("common.operationFailed")
                    }
                )
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
        }
    }

    fun testSsh() {
        val ip = sshIp.trim()
        val port = sshPort.trim().toIntOrNull() ?: 0
        if (!Vrp.isPrivateIp(ip)) {
            sshOk = false
            sshResult = str.t("set.sshPrivateOnly")
            return
        }
        if (port !in 1..65535) {
            sshOk = false
            sshResult = str.t("common.invalidInput")
            return
        }
        if (sshTesting) return
        sshTesting = true
        sshResult = str.t("set.testing")
        sshOk = false
        scope.launch {
            val ok = vm.testSsh(ip, port)
            sshTesting = false
            sshOk = ok
            sshResult = if (ok) str.t("set.sshReachable") else str.t("set.sshUnreachable")
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("set.title"),
            subtitle = str.t("set.subtitle"),
            onBack = onBack
        )

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            CardBox(spacing = 9.dp) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = str.t("set.language"),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = AppColors.TextSub
                    )
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = str.t("set.languageHint"),
                        fontSize = 9.sp,
                        color = AppColors.TextFaint
                    )
                }
                ChipRow {
                    ChipButton(
                        text = str.t("set.langZh"),
                        selected = settings.lang == "zh",
                        onClick = {
                            vm.setLanguage("zh")
                            showToast(context, str.t("set.languageChanged"))
                        }
                    )
                    ChipButton(
                        text = str.t("set.langEn"),
                        selected = settings.lang == "en",
                        onClick = {
                            vm.setLanguage("en")
                            showToast(context, str.t("set.languageChanged"))
                        }
                    )
                    ChipButton(
                        text = str.t("set.langFr"),
                        selected = settings.lang == "fr",
                        onClick = {
                            vm.setLanguage("fr")
                            showToast(context, str.t("set.languageChanged"))
                        }
                    )
                }
            }

            CardBox {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = str.t("set.timeouts"),
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        color = AppColors.Text
                    )
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = str.t("common.ms"),
                        fontSize = 9.sp,
                        color = AppColors.TextFaint
                    )
                }
                Field(
                    str = str,
                    label = str.t("set.fastTimeout"),
                    value = fastText,
                    onValueChange = { fastText = it },
                    placeholder = "2000",
                    numeric = true
                )
                Field(
                    str = str,
                    label = str.t("set.displayTimeout"),
                    value = displayText,
                    onValueChange = { displayText = it },
                    placeholder = "30000",
                    numeric = true
                )
                Field(
                    str = str,
                    label = str.t("set.keygenTimeout"),
                    value = keygenText,
                    onValueChange = { keygenText = it },
                    placeholder = "60000",
                    numeric = true
                )
                Field(
                    str = str,
                    label = str.t("set.saveTimeout"),
                    value = saveText,
                    onValueChange = { saveText = it },
                    placeholder = "15000",
                    numeric = true
                )
                Field(
                    str = str,
                    label = str.t("set.operator"),
                    value = operatorText,
                    onValueChange = { operatorText = it },
                    placeholder = "engineer",
                    helper = str.t("set.operatorHint")
                )
                LabeledSwitch(
                    title = str.t("set.autoVerify"),
                    subtitle = str.t("config.autoVerify"),
                    checked = settings.autoVerify,
                    onCheckedChange = { vm.setAutoVerify(it) }
                )
                LabeledSwitch(
                    title = str.t("set.diffBeforeDeploy"),
                    subtitle = str.t("set.diffHint"),
                    checked = settings.diffBeforeDeploy,
                    onCheckedChange = { vm.setDiffBeforeDeploy(it) }
                )
                LabeledSwitch(
                    title = str.t("set.autoReconnect"),
                    subtitle = str.t("set.autoReconnectHint"),
                    checked = settings.autoReconnect,
                    onCheckedChange = { vm.setAutoReconnect(it) }
                )
                LabeledSwitch(
                    title = str.t("set.keepalive"),
                    subtitle = str.t("set.keepaliveHint"),
                    checked = settings.keepaliveEnabled,
                    onCheckedChange = { vm.setKeepalive(it) }
                )
                Field(
                    str = str,
                    label = str.t("db.password"),
                    value = dbPassword,
                    onValueChange = { dbPassword = it },
                    placeholder = str.t("db.passwordHint"),
                    helper = str.t("db.passwordHint")
                )
                Field(
                    str = str,
                    label = str.t("db.path"),
                    value = dbPath,
                    onValueChange = { dbPath = it },
                    placeholder = "/data/.../scdb-xxx.scdb"
                )
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    ActionButton(
                        text = str.t("db.export"),
                        onClick = { backupDb() },
                        tone = ButtonTone.Primary,
                        enabled = !dbBusy
                    )
                    ActionButton(
                        text = str.t("db.restore"),
                        onClick = { restoreDb() },
                        tone = ButtonTone.Ghost,
                        enabled = !dbBusy && dbPath.trim().isNotEmpty()
                    )
                }
                Text(
                    text = str.t("db.restoreHint"),
                    fontSize = 9.sp,
                    color = AppColors.Warn
                )
                ActionButton(
                    text = str.t("set.saveSettings"),
                    onClick = { saveSettings() },
                    tone = ButtonTone.Primary
                )
                Text(
                    text = str.t("set.timeoutInvalid"),
                    fontSize = 9.sp,
                    color = AppColors.TextFaint
                )
            }

            CardBox(spacing = 9.dp) {
                LabeledSwitch(
                    title = str.t("set.expert"),
                    subtitle = str.t("set.expertHint"),
                    checked = settings.expertMode,
                    onCheckedChange = { enabled ->
                        if (enabled && !settings.expertMode) {
                            showExpertConfirm = true
                        } else if (!enabled && settings.expertMode) {
                            scope.launch {
                                vm.setExpertMode(false, "")
                                showToast(context, str.t("common.expertModeOff"))
                            }
                        }
                    }
                )
                if (settings.expertMode) {
                    Text(
                        text = str.t("set.expertWarn"),
                        fontSize = 10.sp,
                        lineHeight = 15.sp,
                        color = AppColors.Warn
                    )
                }
            }

            CardBox(spacing = 7.dp) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = str.t("set.storage"),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium,
                        color = AppColors.TextSub
                    )
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = projects.size.toString() + " / " + devices.size.toString() +
                            " / " + backups.size.toString(),
                        fontSize = 9.sp,
                        color = AppColors.TextFaint
                    )
                }
                Text(
                    text = str.t("set.storageHint"),
                    fontSize = 9.sp,
                    lineHeight = 14.sp,
                    color = AppColors.TextFaint
                )
            }

            CardBox(spacing = 8.dp) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = str.t("set.sshTest"),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium,
                        color = AppColors.TextSub
                    )
                    Spacer(Modifier.weight(1f))
                    if (sshTesting) {
                        Text(text = "…", fontSize = 12.sp, color = AppColors.Accent)
                    }
                }
                Text(
                    text = str.t("set.sshTestHint"),
                    fontSize = 9.sp,
                    lineHeight = 14.sp,
                    color = AppColors.TextFaint
                )
                Field(
                    str = str,
                    label = str.t("dev.mgmtIp"),
                    value = sshIp,
                    onValueChange = { sshIp = it },
                    placeholder = "192.168.10.2"
                )
                Field(
                    str = str,
                    label = str.t("set.sshPort"),
                    value = sshPort,
                    onValueChange = { sshPort = it },
                    placeholder = "22",
                    numeric = true
                )
                ActionButton(
                    text = str.t("set.sshTest"),
                    onClick = { testSsh() },
                    tone = ButtonTone.Primary,
                    enabled = !sshTesting
                )
                if (sshResult.isNotEmpty()) {
                    Text(
                        text = sshResult,
                        fontSize = 10.sp,
                        color = if (sshOk) AppColors.Ok else AppColors.Warn
                    )
                }
            }

            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = str.t("set.audit"),
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    color = AppColors.Text
                )
                Spacer(Modifier.width(6.dp))
                Text(
                    text = auditCount.toString(),
                    fontSize = 9.sp,
                    color = AppColors.TextFaint
                )
                Spacer(Modifier.weight(1f))
                ActionButton(
                    text = if (showAllAudit) str.t("common.close") else str.t("home.viewAll"),
                    onClick = { showAllAudit = !showAllAudit },
                    compact = true,
                    tone = ButtonTone.Ghost
                )
                Spacer(Modifier.width(6.dp))
                ActionButton(
                    text = str.t("set.exportAudit"),
                    onClick = { exportAudit() },
                    compact = true,
                    tone = ButtonTone.Ghost
                )
                Spacer(Modifier.width(6.dp))
                ActionButton(
                    text = str.t("set.verifyChain"),
                    onClick = { verifyChain() },
                    compact = true,
                    tone = ButtonTone.Ghost
                )
            }

            if (auditVerifyText.isNotEmpty()) {
                Text(
                    text = auditVerifyText,
                    fontSize = 10.sp,
                    color = AppColors.TextSub
                )
            }

            if (audits.isEmpty()) {
                CardBox {
                    EmptyState(text = str.t("set.auditEmpty"), glyph = "▦")
                }
            } else {
                CardBox(spacing = 0.dp) {
                    audits.forEach { item ->
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 8.dp),
                            verticalArrangement = Arrangement.spacedBy(3.dp)
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                StatusPill(text = str.audit(item.operateType), tone = PillTone.Info)
                                Spacer(Modifier.width(6.dp))
                                Text(
                                    text = item.operator,
                                    fontSize = 9.sp,
                                    color = AppColors.TextFaint
                                )
                                Spacer(Modifier.weight(1f))
                                Text(
                                    text = shortTime(item.operateTime),
                                    fontSize = 9.sp,
                                    color = AppColors.TextFaint
                                )
                                Spacer(Modifier.width(6.dp))
                                StatusPill(
                                    text = if (item.result == "success") {
                                        str.t("common.success")
                                    } else {
                                        str.t("common.failed")
                                    },
                                    tone = if (item.result == "success") PillTone.Ok else PillTone.Danger
                                )
                            }
                            Text(
                                text = item.commandContent.ifBlank { item.remark },
                                fontSize = 9.sp,
                                lineHeight = 13.sp,
                                fontFamily = FontFamily.Monospace,
                                color = AppColors.TextSub,
                                maxLines = 3,
                                overflow = TextOverflow.Ellipsis
                            )
                            if (item.remark.isNotBlank() &&
                                item.remark != item.commandContent
                            ) {
                                Text(
                                    text = item.remark,
                                    fontSize = 9.sp,
                                    color = AppColors.TextFaint,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            HorizontalDivider(color = AppColors.Border)
                        }
                    }
                }
            }

            SectionLabel(text = str.t("set.safety"), hint = "")
            CardBox(spacing = 8.dp) {
                Text(
                    text = str.t("set.safetyText"),
                    fontSize = 10.sp,
                    lineHeight = 16.sp,
                    color = AppColors.TextSub
                )
                Text(
                    text = str.t("home.safetyText"),
                    fontSize = 9.sp,
                    lineHeight = 14.sp,
                    color = AppColors.TextFaint
                )
                HorizontalDivider(color = AppColors.Border)
                Text(
                    text = str.t("set.about"),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = AppColors.Text
                )
                Text(
                    text = str.t("set.aboutText"),
                    fontSize = 9.sp,
                    lineHeight = 14.sp,
                    color = AppColors.TextFaint
                )
                Text(
                    text = str.t("set.version") + "：1.1.0",
                    fontSize = 9.sp,
                    color = AppColors.TextFaint
                )
            }
        }
    }

    if (showExpertConfirm) {
        ConfirmDialog(
            str = str,
            title = str.t("set.expert"),
            message = str.t("set.expertWarn"),
            confirmText = str.t("common.enabled"),
            requireNote = true,
            onConfirm = { note ->
                showExpertConfirm = false
                scope.launch {
                    val ok = vm.setExpertMode(true, note)
                    showToast(
                        context,
                        if (ok) str.t("common.expertModeOn") else str.t("common.noteRequired")
                    )
                }
            },
            onDismiss = { showExpertConfirm = false }
        )
    }
}
