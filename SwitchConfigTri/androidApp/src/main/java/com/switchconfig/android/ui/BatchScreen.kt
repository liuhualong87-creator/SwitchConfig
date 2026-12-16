package com.switchconfig.android.ui

import androidx.activity.compose.BackHandler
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.FileStore
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import com.switchconfig.android.nowIso
import com.switchconfig.android.BleDevice
import com.switchconfig.core.Templates
import com.switchconfig.core.Vrp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private class BatchRow(
    val index: Int,
    val name: String,
    val bleName: String,
    val mgmtIp: String,
    val vlan: String,
    val user: String,
    val pwd: String,
    val varsText: String
) {
    var valid: Boolean = name.isNotEmpty() && bleName.isNotEmpty()
    var message: String = if (valid) "" else "missing"
    var status: String = "waiting"
    var detail: String = ""
}

@Composable
fun BatchScreen(vm: MainViewModel, str: Strings, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings by vm.settings.collectAsState()
    val connected by vm.connected.collectAsState()

    var kind by rememberSaveable { mutableStateOf("backup") }
    var templateId by rememberSaveable { mutableStateOf("switch") }
    var csvText by rememberSaveable {
        mutableStateOf("name,bleName,mgmtIp,vlan,user,pwd,vars\nSW1,SC-BCL21-001,192.168.10.2,10,netadmin,ChangeMe@2026,")
    }
    var rows by remember { mutableStateOf<List<BatchRow>>(emptyList()) }
    var parsed by remember { mutableStateOf(false) }
    var running by remember { mutableStateOf(false) }
    var stopRequested by remember { mutableStateOf(false) }
    var logText by remember { mutableStateOf("") }
    var okCount by remember { mutableStateOf(0) }
    var failCount by remember { mutableStateOf(0) }
    var percent by remember { mutableStateOf(0) }

    BackHandler { if (!running) onBack() }

    fun append(line: String) {
        logText = (logText + line + "\n").takeLast(24000)
    }

    fun parseVars(text: String): Map<String, String> {
        val map = LinkedHashMap<String, String>()
        text.split(";").forEach { part ->
            val idx = part.indexOf('=')
            if (idx > 0) map[part.substring(0, idx).trim()] = part.substring(idx + 1).trim()
        }
        return map
    }

    fun buildValues(row: BatchRow): Map<String, String> {
        val map = LinkedHashMap<String, String>()
        Templates.getBuiltinTemplate(templateId).variables.forEach { def ->
            map[def.key] = def.defaultValue
        }
        if (row.vlan.isNotEmpty()) map["mgmt_vlan"] = row.vlan
        if (row.mgmtIp.isNotEmpty()) map["mgmt_ip"] = row.mgmtIp
        if (row.user.isNotEmpty()) map["ssh_user"] = row.user
        if (row.pwd.isNotEmpty()) map["ssh_pwd"] = row.pwd
        map.putAll(parseVars(row.varsText))
        val vlan = map["mgmt_vlan"]
        val source = map["ssh_source"]
        if (vlan != null && source != null && source.startsWith("ssh server source-interface Vlanif")) {
            map["ssh_source"] = "ssh server source-interface Vlanif" + vlan
        }
        return map
    }

    fun variableIssue(row: BatchRow): String {
        val values = buildValues(row)
        for (def in Templates.getBuiltinTemplate(templateId).variables) {
            if ((values[def.key] ?: "").trim().isEmpty()) {
                return str.t("tpl.missingVar") + "：" + def.key
            }
        }
        return ""
    }

    fun parseCsv() {
        val list = mutableListOf<BatchRow>()
        csvText.split("\n").forEachIndexed { index, raw ->
            val line = raw.trim()
            if (line.isEmpty()) return@forEachIndexed
            val cells = line.split(",")
            if (index == 0 && cells[0].trim().lowercase().contains("name")) return@forEachIndexed
            val row = BatchRow(
                index = list.size + 1,
                name = cells.getOrNull(0)?.trim() ?: "",
                bleName = cells.getOrNull(1)?.trim() ?: "",
                mgmtIp = cells.getOrNull(2)?.trim() ?: "",
                vlan = cells.getOrNull(3)?.trim() ?: "",
                user = cells.getOrNull(4)?.trim() ?: "",
                pwd = cells.getOrNull(5)?.trim() ?: "",
                varsText = cells.getOrNull(6)?.trim() ?: ""
            )
            if (row.name.isEmpty() || row.bleName.isEmpty()) {
                row.valid = false
                row.message = str.t("batch.missingName")
            } else if (kind == "apply") {
                val issue = variableIssue(row)
                row.valid = issue.isEmpty()
                row.message = issue
            } else {
                row.valid = true
                row.message = ""
            }
            list.add(row)
        }
        rows = list
        parsed = true
        if (list.isEmpty()) showToast(context, str.t("batch.noRows"))
    }

    suspend fun findDevice(name: String, timeoutMs: Long): BleDevice? {
        vm.startScan()
        val deadline = System.currentTimeMillis() + timeoutMs
        try {
            while (System.currentTimeMillis() < deadline) {
                val found = vm.scanResults.value.firstOrNull {
                    it.address == name || it.name.equals(name, true) ||
                        (name.isNotEmpty() && it.name.contains(name, true))
                }
                if (found != null) return found
                delay(200L)
            }
        } finally {
            vm.stopScan()
        }
        return null
    }

    fun statusLabel(status: String): String = when (status) {
        "waiting" -> str.t("batch.waiting")
        "connecting" -> str.t("batch.connecting")
        "login" -> str.t("batch.login")
        "running" -> str.t("batch.running")
        "done" -> str.t("common.success")
        "failed" -> str.t("common.failed")
        else -> status
    }

    fun statusTone(status: String): PillTone = when (status) {
        "done" -> PillTone.Ok
        "failed" -> PillTone.Danger
        "running", "connecting", "login" -> PillTone.Warn
        else -> PillTone.Info
    }

    fun startBatch() {
        if (!parsed || rows.isEmpty() || running) return
        val validRows = rows.filter { it.valid }
        if (validRows.isEmpty()) {
            showToast(context, str.t("batch.noValidRows"))
            return
        }
        running = true
        stopRequested = false
        okCount = 0
        failCount = 0
        percent = 0
        logText = ""
        rows.forEach { it.status = "waiting"; it.detail = "" }
        scope.launch {
            var done = 0
            for (row in validRows) {
                if (stopRequested) break
                row.status = "connecting"
                rows = rows.toList()
                append("> " + row.name + " (" + row.bleName + ")")
                try {
                    val device = findDevice(row.bleName, 15000L)
                        ?: throw IllegalStateException(str.t("batch.deviceNotFound"))
                    val err = vm.connectDevice(device)
                    if (err != null) throw IllegalStateException(err)
                    if (vm.session.authPrompt.value.isNotEmpty()) {
                        if (row.pwd.isEmpty()) throw IllegalStateException(str.t("err.loginRequired"))
                        row.status = "login"
                        rows = rows.toList()
                        val ok = vm.login(row.user.ifEmpty { "admin" }, row.pwd, vm.session.authPrompt.value)
                        if (!ok) throw IllegalStateException(str.t("err.loginRequired"))
                    }
                    row.status = "running"
                    rows = rows.toList()
                    when (kind) {
                        "backup" -> {
                            val result = vm.session.runCommand("display current-configuration",
                                                               settings.displayTimeout)
                            if (!result.success) throw IllegalStateException(str.t("diff.readFailed"))
                            val path = FileStore.writeText(FileStore.backupsDir(context),
                                "batch-" + row.name + "-" + FileStore.safeStamp() + ".cfg",
                                result.output)
                            vm.repo.addBackup(0, path, "batch backup " + row.name, nowIso())
                            row.detail = path
                        }
                        "inspect" -> {
                            val commands = listOf("display version", "display cpu-usage",
                                "display memory-usage", "display interface brief", "display alarm active")
                            var fail = 0
                            commands.forEach { cmd ->
                                val r = vm.session.runCommand(cmd, settings.displayTimeout)
                                if (!r.success) fail++
                            }
                            row.detail = "$fail/${commands.size}"
                        }
                        else -> {
                            val values = buildValues(row)
                            val rendered = Templates.render(Templates.getBuiltinTemplate(templateId).content, values)
                            if (rendered.missing.isNotEmpty()) {
                                throw IllegalStateException(str.t("tpl.missingVar") + "：" +
                                    rendered.missing.joinToString(","))
                            }
                            val steps = Templates.buildSteps(rendered.text, settings.fastTimeout,
                                settings.displayTimeout, settings.keygenTimeout, settings.saveTimeout)
                            val cmds = steps.map { it.command }
                            val blocked = vm.firstBlocked(cmds)
                            if (blocked != null) throw IllegalStateException(str.t("common.blockedByWhitelist"))
                            val detected = vm.detectedModel.value
                            if (detected == null) throw IllegalStateException(str.t("model.detectFailed"))
                            if (detected.family != templateId) {
                                throw IllegalStateException(str.t("batch.familyMismatch") + "：" + detected.label)
                            }
                            val results = vm.session.runSteps(steps, false) { progress ->
                                if (progress.state == "running") {
                                    append("  > " + Vrp.maskSecrets(progress.command))
                                }
                            }
                            if (results.any { !it.success }) throw IllegalStateException(str.t("tpl.taskFailed"))
                            row.detail = cmds.size.toString() + " " + str.t("config.commands")
                        }
                    }
                    row.status = "done"
                    okCount += 1
                    append("✓ " + row.name + " · " + row.detail)
                } catch (e: Exception) {
                    row.status = "failed"
                    row.detail = e.message ?: str.t("common.failed")
                    failCount += 1
                    append("✗ " + row.name + " · " + row.detail)
                }
                rows = rows.toList()
                done += 1
                percent = done * 100 / validRows.size
            }
            try {
                vm.session.disconnect()
            } catch (_: Exception) {
            }
            running = false
            showToast(context, str.t("batch.done") + "：" + okCount + " / " + validRows.size)
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("batch.title"),
            subtitle = str.t("batch.subtitle"),
            connected = connected,
            onBack = { if (!running) onBack() }
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            CardBox(spacing = 8.dp) {
                Text(text = str.t("batch.type"), fontSize = 12.sp, color = AppColors.TextSub)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("backup" to "batch.backup", "inspect" to "batch.inspect",
                        "apply" to "batch.apply").forEach { (key, labelKey) ->
                        val selected = kind == key
                        Text(
                            text = str.t(labelKey),
                            fontSize = 10.sp,
                            color = if (selected) AppColors.BgDeep else AppColors.TextSub,
                            modifier = Modifier
                                .clip(RoundedCornerShape(20.dp))
                                .background(if (selected) AppColors.Accent else AppColors.CardAlt)
                                .border(1.dp, if (selected) AppColors.Accent else AppColors.Border,
                                    RoundedCornerShape(20.dp))
                                .clickable(enabled = !running) { kind = key; parsed = false }
                                .padding(horizontal = 10.dp, vertical = 7.dp)
                        )
                    }
                }
                if (kind == "apply") {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Templates.BUILTIN_TEMPLATES.forEach { item ->
                            val selected = templateId == item.id
                            Text(
                                text = str.t(item.nameKey),
                                fontSize = 10.sp,
                                color = if (selected) AppColors.BgDeep else AppColors.TextSub,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(20.dp))
                                    .background(if (selected) AppColors.Accent else AppColors.CardAlt)
                                    .border(1.dp, if (selected) AppColors.Accent else AppColors.Border,
                                        RoundedCornerShape(20.dp))
                                    .clickable(enabled = !running) { templateId = item.id; parsed = false }
                                    .padding(horizontal = 10.dp, vertical = 6.dp)
                            )
                        }
                    }
                }
            }

            CardBox(spacing = 8.dp) {
                Text(text = str.t("batch.csvHint"), fontSize = 10.sp, color = AppColors.TextFaint)
                OutlinedTextField(
                    value = csvText,
                    onValueChange = { csvText = it; parsed = false },
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(150.dp),
                    textStyle = TextStyle(fontSize = 10.sp, fontFamily = FontFamily.Monospace,
                        color = AppColors.Text)
                )
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    ActionButton(text = str.t("batch.parse"), onClick = { parseCsv() },
                        tone = ButtonTone.Primary, enabled = !running)
                    ActionButton(
                        text = if (running) str.t("common.stop") else str.t("batch.start"),
                        onClick = {
                            if (running) {
                                stopRequested = true
                                vm.stopTask()
                            } else startBatch()
                        },
                        tone = ButtonTone.Accent,
                        enabled = if (running) true else (parsed && rows.isNotEmpty())
                    )
                    Spacer(Modifier.weight(1f))
                    Text(text = "$okCount / $failCount", fontSize = 10.sp, color = AppColors.TextFaint)
                }
            }

            if (rows.isNotEmpty()) {
                SectionLabel(text = str.t("batch.queue"),
                    hint = rows.size.toString() + " " + str.t("common.items"))
                rows.forEach { row ->
                    CardBox(spacing = 4.dp) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = row.name + " · " + row.bleName,
                                    fontSize = 12.sp,
                                    color = if (row.valid) AppColors.Text else AppColors.Danger
                                )
                                val detail = row.detail.ifEmpty { row.message }
                                if (detail.isNotEmpty()) {
                                    Text(text = detail, fontSize = 9.sp, color = AppColors.TextFaint)
                                }
                            }
                            StatusPill(text = statusLabel(row.status), tone = statusTone(row.status))
                        }
                    }
                }
            }

            if (logText.isNotEmpty()) {
                SectionLabel(text = str.t("batch.log"), hint = "")
                Text(
                    text = logText,
                    fontSize = 10.sp,
                    fontFamily = FontFamily.Monospace,
                    color = AppColors.TextSub,
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(AppColors.TerminalBg)
                        .padding(10.dp)
                )
            }
        }
    }
}
