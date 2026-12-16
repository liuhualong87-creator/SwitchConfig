package com.switchconfig.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.switchconfig.android.BackupEntity
import com.switchconfig.android.FileStore
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import com.switchconfig.core.DiffLine
import com.switchconfig.core.Templates
import com.switchconfig.core.Report
import com.switchconfig.core.Vrp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun BackupScreen(vm: MainViewModel, str: Strings) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val connected by vm.connected.collectAsState()
    val authPrompt by vm.authPrompt.collectAsState()
    val settings by vm.settings.collectAsState()
    val backups by vm.repo.backups.collectAsState(initial = emptyList())
    val devices by vm.repo.devices.collectAsState(initial = emptyList())
    val activeDeviceId by vm.activeDeviceId.collectAsState()
    val task by vm.task.collectAsState()
    val sessionBusy by vm.sessionBusy.collectAsState()
    val busy = sessionBusy || (task != null && (task!!.running || task!!.paused))

    var selectedDeviceId by rememberSaveable { mutableStateOf(0L) }
    var note by rememberSaveable { mutableStateOf("") }
    var selectionA by rememberSaveable { mutableStateOf(0L) }
    var selectionB by rememberSaveable { mutableStateOf(0L) }
    var showDiff by remember { mutableStateOf(false) }
    var diffLines by remember { mutableStateOf<List<DiffLine>>(emptyList()) }
    var diffSummaryText by remember { mutableStateOf("") }
    var showRestoreConfirm by remember { mutableStateOf(false) }
    var restoreMessage by remember { mutableStateOf("") }
    var pendingRestoreId by remember { mutableStateOf(0L) }
    var showDeleteConfirm by remember { mutableStateOf(false) }
    var pendingDeleteId by remember { mutableStateOf(0L) }

    LaunchedEffect(activeDeviceId) {
        if (selectedDeviceId == 0L && activeDeviceId > 0) {
            selectedDeviceId = activeDeviceId
        }
    }

    fun deviceName(id: Long): String {
        if (id <= 0) return str.t("bak.noDevice")
        return devices.firstOrNull { it.id == id }?.name ?: str.t("bak.noDevice")
    }

    fun backupById(id: Long): BackupEntity? = backups.firstOrNull { it.id == id }

    fun toggleSelection(id: Long) {
        when {
            selectionA == id -> {
                selectionA = selectionB
                selectionB = 0
            }
            selectionB == id -> selectionB = 0
            selectionA == 0L -> selectionA = id
            selectionB == 0L -> selectionB = id
            else -> selectionB = id
        }
    }

    fun selectionLabel(id: Long): String = when (id) {
        selectionA -> if (id > 0) "A" else ""
        selectionB -> if (id > 0) "B" else ""
        else -> ""
    }

    fun createBackup() {
        if (!connected) {
            showToast(context, str.t("common.connectFirst"))
            return
        }
        if (authPrompt.isNotEmpty()) {
            showToast(context, str.t("err.loginRequired"))
            return
        }
        val started = vm.startBackup(selectedDeviceId, note.trim())
        if (started) {
            note = ""
        } else {
            showToast(context, str.t("err.busy"))
        }
    }

    fun openDiff() {
        if (selectionA == 0L || selectionB == 0L) {
            showToast(context, str.t("bak.selectTwo"))
            return
        }
        val first = backupById(selectionA)
        val second = backupById(selectionB)
        if (first == null || second == null) {
            showToast(context, str.t("bak.noFile"))
            return
        }
        scope.launch {
            val oldText = withContext(Dispatchers.IO) { FileStore.readText(first.filePath) }
            val newText = withContext(Dispatchers.IO) { FileStore.readText(second.filePath) }
            if (oldText.isNullOrEmpty() || newText.isNullOrEmpty()) {
                showToast(context, str.t("bak.noFile"))
                return@launch
            }
            val lines = Vrp.buildDiff(oldText, newText)
            diffLines = if (lines.size > 1500) lines.take(1500) else lines
            val summary = Vrp.summarizeDiff(lines)
            diffSummaryText = str.t("bak.added") + " +" + summary.added + " · " +
                str.t("bak.removed") + " -" + summary.removed + " · " +
                str.t("bak.unchanged") + " " + summary.unchanged
            showDiff = true
        }
    }

    fun exportSelected() {
        val id = if (selectionA > 0) selectionA else selectionB
        if (id <= 0) {
            showToast(context, str.t("bak.selectOne"))
            return
        }
        val record = backupById(id)
        if (record == null) {
            showToast(context, str.t("bak.noFile"))
            return
        }
        scope.launch {
            val content = withContext(Dispatchers.IO) { FileStore.readText(record.filePath) }
            if (content.isNullOrEmpty()) {
                showToast(context, str.t("bak.noFile"))
                return@launch
            }
            val path = vm.saveExport("config", "cfg", content)
            showToast(
                context,
                if (path != null) str.t("bak.exported") + "：" + path else str.t("common.operationFailed")
            )
        }
    }

    fun exportPorts() {
        val id = if (selectionA > 0) selectionA else selectionB
        if (id <= 0) {
            showToast(context, str.t("bak.selectOne"))
            return
        }
        val record = backupById(id)
        if (record == null) {
            showToast(context, str.t("bak.noFile"))
            return
        }
        scope.launch {
            val content = withContext(Dispatchers.IO) { FileStore.readText(record.filePath) }
            if (content.isNullOrEmpty()) {
                showToast(context, str.t("bak.noFile"))
                return@launch
            }
            val csv = Report.portsCsv(content, emptyMap(), settings.lang)
            val path = vm.saveExport("ports", "csv", csv)
            showToast(
                context,
                if (path != null) str.t("rep.exported") + "：" + path else str.t("common.operationFailed")
            )
        }
    }

    fun openRestore(id: Long) {
        if (!connected) {
            showToast(context, str.t("common.connectFirst"))
            return
        }
        if (authPrompt.isNotEmpty()) {
            showToast(context, str.t("err.loginRequired"))
            return
        }
        val record = backupById(id)
        if (record == null) {
            showToast(context, str.t("bak.noFile"))
            return
        }
        scope.launch {
            val content = withContext(Dispatchers.IO) { FileStore.readText(record.filePath) }
            if (content.isNullOrEmpty()) {
                showToast(context, str.t("bak.noFile"))
                return@launch
            }
            val commands = Vrp.extractConfigCommands(content)
            if (commands.isEmpty()) {
                showToast(context, str.t("bak.noFile"))
                return@launch
            }
            val blocked = vm.firstBlocked(commands)
            if (blocked != null) {
                showToast(
                    context,
                    if (!settings.expertMode) {
                        str.t("common.expertModeRequired") + "：" + blocked.first
                    } else {
                        str.t("common.blockedByWhitelist") + "：" + blocked.first
                    }
                )
                return@launch
            }
            pendingRestoreId = id
            var preview = commands.take(24).joinToString("\n")
            if (commands.size > 24) preview += "\n…"
            restoreMessage = str.t("bak.restoreWarn") + "\n\n" +
                str.tf("bak.previewCommands", commands.size.toString()) + "\n" +
                Vrp.maskSecrets(preview)
            showRestoreConfirm = true
        }
    }

    fun deleteSelected() {
        val id = pendingDeleteId
        if (id <= 0) return
        val record = backupById(id)
        scope.launch {
            try {
                if (record != null) {
                    withContext(Dispatchers.IO) { FileStore.delete(record.filePath) }
                }
                vm.repo.deleteBackup(id)
                if (selectionA == id) selectionA = 0
                if (selectionB == id) selectionB = 0
                showToast(context, str.t("bak.deleted"))
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("bak.title"),
            subtitle = str.t("bak.subtitle"),
            connected = connected
        )

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            CardBox {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = str.t("bak.create"),
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        color = AppColors.Text
                    )
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = str.t("bak.deviceLabel") + "：" + deviceName(selectedDeviceId),
                        fontSize = 10.sp,
                        color = AppColors.TextFaint
                    )
                }
                ChipRow {
                    ChipButton(
                        text = str.t("bak.noDevice"),
                        selected = selectedDeviceId == 0L,
                        onClick = { selectedDeviceId = 0 }
                    )
                    devices.forEach { device ->
                        ChipButton(
                            text = device.name,
                            selected = selectedDeviceId == device.id,
                            onClick = { selectedDeviceId = device.id }
                        )
                    }
                }
                Field(
                    str = str,
                    label = str.t("bak.note"),
                    value = note,
                    onValueChange = { note = it },
                    placeholder = str.t("bak.notePlaceholder")
                )
                ActionButton(
                    text = str.t("bak.create"),
                    onClick = { createBackup() },
                    tone = ButtonTone.Accent,
                    enabled = connected && !busy
                )
                if (!connected) {
                    Text(
                        text = str.t("config.needConnected"),
                        fontSize = 10.sp,
                        color = AppColors.Warn
                    )
                }
            }

            SectionLabel(
                text = str.t("bak.list"),
                hint = backups.size.toString() + " " + str.t("common.items")
            )

            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                ActionButton(
                    text = str.t("bak.diff"),
                    onClick = { openDiff() },
                    tone = ButtonTone.Ghost,
                    compact = true,
                    enabled = selectionA > 0 && selectionB > 0 && !busy
                )
                ActionButton(
                    text = str.t("common.export"),
                    onClick = { exportSelected() },
                    tone = ButtonTone.Ghost,
                    compact = true,
                    enabled = (selectionA > 0 || selectionB > 0) && !busy
                )
                ActionButton(
                    text = str.t("rep.exportPort"),
                    onClick = { exportPorts() },
                    tone = ButtonTone.Ghost,
                    compact = true,
                    enabled = (selectionA > 0 || selectionB > 0) && !busy
                )
                Spacer(Modifier.weight(1f))
                Text(
                    text = "A " + (if (selectionA > 0) "✓" else "·") +
                        "   B " + (if (selectionB > 0) "✓" else "·"),
                    fontSize = 10.sp,
                    color = AppColors.TextFaint
                )
            }

            if (backups.isEmpty()) {
                CardBox {
                    EmptyState(text = str.t("bak.noBackups"), glyph = "▤")
                }
            } else {
                CardBox(spacing = 8.dp) {
                    backups.forEach { item ->
                        val label = selectionLabel(item.id)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(AppColors.CardAlt)
                                .border(
                                    1.dp,
                                    when (item.id) {
                                        selectionA -> AppColors.Accent
                                        selectionB -> AppColors.Warn
                                        else -> AppColors.Border
                                    },
                                    RoundedCornerShape(12.dp)
                                )
                                .padding(11.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(28.dp)
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (label.isNotEmpty()) AppColors.Accent else AppColors.Card)
                                    .border(1.dp, AppColors.Border, RoundedCornerShape(8.dp))
                                    .clickable { toggleSelection(item.id) },
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = label.ifEmpty { "·" },
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (label.isNotEmpty()) AppColors.AccentInk else AppColors.TextFaint
                                )
                            }
                            Spacer(Modifier.width(9.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = item.versionNote.ifBlank { str.t("bak.currentConfig") },
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = AppColors.Text,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Text(
                                    text = shortTime(item.backupTime) + " · " + deviceName(item.deviceId),
                                    fontSize = 9.sp,
                                    color = AppColors.TextFaint,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            Column(horizontalAlignment = Alignment.End) {
                                Text(
                                    text = "↺",
                                    fontSize = 15.sp,
                                    color = AppColors.Warn,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(6.dp))
                                        .background(AppColors.WarnBg)
                                        .clickable { openRestore(item.id) }
                                        .padding(horizontal = 7.dp, vertical = 2.dp)
                                )
                                Spacer(Modifier.height(4.dp))
                                Text(
                                    text = "✕",
                                    fontSize = 12.sp,
                                    color = AppColors.Danger,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(6.dp))
                                        .background(AppColors.DangerBg)
                                        .clickable {
                                            pendingDeleteId = item.id
                                            showDeleteConfirm = true
                                        }
                                        .padding(horizontal = 7.dp, vertical = 2.dp)
                                )
                            }
                        }
                    }
                }
            }

            CardBox(spacing = 7.dp) {
                Text(
                    text = str.t("bak.restore"),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = AppColors.Warn
                )
                Text(
                    text = str.t("bak.restoreWarn"),
                    fontSize = 10.sp,
                    lineHeight = 16.sp,
                    color = AppColors.TextSub
                )
                Text(
                    text = str.t("bak.verifyHint"),
                    fontSize = 9.sp,
                    lineHeight = 14.sp,
                    color = AppColors.TextFaint
                )
            }
        }
    }

    if (showDiff) {
        Dialog(
            onDismissRequest = { showDiff = false },
            properties = DialogProperties(
                usePlatformDefaultWidth = false,
                dismissOnClickOutside = true,
                dismissOnBackPress = true
            )
        ) {
            Surface(
                modifier = Modifier
                    .fillMaxWidth(0.94f)
                    .fillMaxHeight(0.82f),
                shape = RoundedCornerShape(18.dp),
                color = AppColors.Card,
                border = androidx.compose.foundation.BorderStroke(1.dp, AppColors.BorderStrong)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(9.dp)
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = str.t("bak.diffTitle"),
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = AppColors.Text
                        )
                        Spacer(Modifier.weight(1f))
                        Text(
                            text = diffSummaryText,
                            fontSize = 9.sp,
                            color = AppColors.TextFaint
                        )
                        Spacer(Modifier.width(8.dp))
                        ActionButton(
                            text = str.t("common.close"),
                            onClick = { showDiff = false },
                            compact = true,
                            tone = ButtonTone.Ghost
                        )
                    }
                    if (diffLines.isEmpty()) {
                        Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                            Text(
                                text = str.t("bak.diffEmpty"),
                                fontSize = 12.sp,
                                color = AppColors.TextFaint
                            )
                        }
                    } else {
                        LazyColumn(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(AppColors.TerminalBg)
                                .border(1.dp, AppColors.Border, RoundedCornerShape(12.dp))
                                .padding(8.dp)
                        ) {
                            itemsIndexed(diffLines) { _, line ->
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .background(
                                            when (line.type) {
                                                "added" -> AppColors.OkBg
                                                "removed" -> AppColors.DangerBg
                                                else -> AppColors.TerminalBg
                                            }
                                        )
                                        .padding(horizontal = 4.dp, vertical = 1.dp)
                                ) {
                                    Text(
                                        text = when (line.type) {
                                            "added" -> "+"
                                            "removed" -> "-"
                                            else -> " "
                                        },
                                        fontSize = 9.sp,
                                        fontFamily = FontFamily.Monospace,
                                        color = when (line.type) {
                                            "added" -> AppColors.Ok
                                            "removed" -> AppColors.Danger
                                            else -> AppColors.TextFaint
                                        }
                                    )
                                    Spacer(Modifier.width(4.dp))
                                    Text(
                                        text = line.text,
                                        fontSize = 9.sp,
                                        lineHeight = 13.sp,
                                        fontFamily = FontFamily.Monospace,
                                        color = if (line.type == "same") AppColors.TextSub else AppColors.Text
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showRestoreConfirm) {
        ConfirmDialog(
            str = str,
            title = str.t("bak.restore"),
            message = restoreMessage,
            confirmText = str.t("bak.restore"),
            requireNote = true,
            onConfirm = { noteText ->
                showRestoreConfirm = false
                val started = vm.startRestore(pendingRestoreId, noteText, selectedDeviceId)
                if (!started) {
                    showToast(context, str.t("err.busy"))
                }
            },
            onDismiss = { showRestoreConfirm = false }
        )
    }

    if (showDeleteConfirm) {
        ConfirmDialog(
            str = str,
            title = str.t("bak.delete"),
            message = str.t("bak.deleteConfirm"),
            confirmText = str.t("common.delete"),
            requireNote = false,
            onConfirm = {
                showDeleteConfirm = false
                deleteSelected()
            },
            onDismiss = { showDeleteConfirm = false }
        )
    }
}

