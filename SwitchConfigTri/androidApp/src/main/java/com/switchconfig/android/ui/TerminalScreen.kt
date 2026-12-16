package com.switchconfig.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import kotlinx.coroutines.launch

@Composable
fun TerminalScreen(vm: MainViewModel, str: Strings) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val connected by vm.connected.collectAsState()
    val deviceName by vm.deviceName.collectAsState()
    val rawLog by vm.rawLog.collectAsState()
    val authPrompt by vm.authPrompt.collectAsState()
    val paging by vm.pagingCount.collectAsState()
    val busy by vm.sessionBusy.collectAsState()
    val settings by vm.settings.collectAsState()
    val loginFailures by vm.loginFailures.collectAsState()
    val loginLocked by vm.loginLocked.collectAsState()

    var input by remember { mutableStateOf("") }
    var autoScroll by remember { mutableStateOf(true) }
    var showScan by remember { mutableStateOf(false) }

    val lines = remember(rawLog) {
        if (rawLog.isEmpty()) emptyList() else rawLog.split('\n')
    }
    val listState = rememberLazyListState()

    LaunchedEffect(rawLog.length, autoScroll) {
        if (autoScroll && lines.isNotEmpty()) {
            listState.scrollToItem(lines.lastIndex)
        }
    }

    fun send() {
        val command = input.trim()
        if (command.isEmpty()) {
            showToast(context, str.t("err.needCommand"))
            return
        }
        if (!connected) {
            showToast(context, str.t("common.connectFirst"))
            return
        }
        if (busy) {
            showToast(context, str.t("err.busy"))
            return
        }
        input = ""
        scope.launch {
            val result = vm.runTerminal(command)
            if (!result.success) {
                when (result.error) {
                    "whitelist" -> showToast(
                        context,
                        if (settings.expertMode) {
                            str.t("common.blockedByWhitelist")
                        } else {
                            str.t("common.expertModeRequired")
                        }
                    )
                    "busy" -> showToast(context, str.t("err.busy"))
                    "timeout" -> showToast(context, str.t("term.timeout"))
                    "login" -> showToast(context, str.t("err.loginRequired"))
                    else -> showToast(
                        context,
                        str.t("term.sendFailed") + " · " + str.error(result.error)
                    )
                }
            }
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("term.title"),
            subtitle = str.t("term.subtitle"),
            connected = connected
        )

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Row(
                modifier = Modifier
                    .weight(1f)
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                StatusPill(
                    text = if (connected) {
                        deviceName.ifBlank { str.t("common.connected") }
                    } else {
                        str.t("common.disconnected")
                    },
                    tone = if (connected) PillTone.Ok else PillTone.Danger
                )
                StatusPill(
                    text = str.t("term.paging") + " " + paging.toString(),
                    tone = PillTone.Info
                )
                if (settings.expertMode) {
                    StatusPill(text = str.t("common.expertMode"), tone = PillTone.Warn)
                }
                if (authPrompt.isNotEmpty()) {
                    StatusPill(text = str.t("term.pendingAuth"), tone = PillTone.Warn)
                }
            }
            Spacer(Modifier.width(6.dp))
            ActionButton(
                text = str.t("home.scan"),
                onClick = { showScan = true },
                compact = true,
                tone = ButtonTone.Primary
            )
            if (connected) {
                Spacer(Modifier.width(6.dp))
                ActionButton(
                    text = str.t("common.disconnect"),
                    onClick = {
                        scope.launch { vm.disconnect() }
                    },
                    compact = true,
                    tone = ButtonTone.Ghost
                )
            }
        }

        if (!connected) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 6.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                ActionButton(
                    text = str.t("term.reconnect"),
                    onClick = {
                        scope.launch {
                            val ok = vm.reconnect()
                            showToast(
                                context,
                                if (ok) {
                                    str.t("term.reconnected") + " · " +
                                        str.t("term.stateUncertain")
                                } else {
                                    str.t("term.reconnect") + " " + str.t("common.failed")
                                }
                            )
                        }
                    },
                    compact = true,
                    tone = ButtonTone.Ghost
                )
                ActionButton(
                    text = str.t("home.scan"),
                    onClick = { showScan = true },
                    compact = true,
                    tone = ButtonTone.Accent
                )
            }
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 6.dp)
                .clip(RoundedCornerShape(18.dp))
                .background(AppColors.TerminalBg)
                .border(1.dp, AppColors.Border, RoundedCornerShape(18.dp))
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 10.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = str.t("term.rawLog"),
                    fontSize = 10.sp,
                    color = AppColors.TextFaint
                )
                Spacer(Modifier.weight(1f))
                Text(
                    text = rawLog.length.toString() + " " + str.t("term.bytes"),
                    fontSize = 9.sp,
                    color = AppColors.TextFaint
                )
                Spacer(Modifier.width(8.dp))
                Text(
                    text = if (autoScroll) str.t("term.auto") else str.t("term.hold"),
                    fontSize = 9.sp,
                    color = if (autoScroll) AppColors.Ok else AppColors.Warn,
                    modifier = Modifier
                        .clip(RoundedCornerShape(4.dp))
                        .background(if (autoScroll) AppColors.OkBg else AppColors.WarnBg)
                        .clickable {
                            autoScroll = !autoScroll
                            if (autoScroll) {
                                scope.launch {
                                    if (lines.isNotEmpty()) {
                                        listState.scrollToItem(lines.lastIndex)
                                    }
                                }
                            }
                        }
                        .padding(horizontal = 6.dp, vertical = 3.dp)
                )
                Spacer(Modifier.width(6.dp))
                Text(
                    text = "CLR",
                    fontSize = 9.sp,
                    color = AppColors.Cyan,
                    modifier = Modifier
                        .clip(RoundedCornerShape(4.dp))
                        .background(AppColors.InfoBg)
                        .clickable {
                            vm.session.clearLog()
                            showToast(context, str.t("common.success"))
                        }
                        .padding(horizontal = 6.dp, vertical = 3.dp)
                )
                Spacer(Modifier.width(6.dp))
                Text(
                    text = "EXP",
                    fontSize = 9.sp,
                    color = AppColors.Accent,
                    modifier = Modifier
                        .clip(RoundedCornerShape(4.dp))
                        .background(AppColors.OkSoft)
                        .clickable {
                            scope.launch {
                                val path = vm.exportRawLog()
                                showToast(
                                    context,
                                    if (path != null) {
                                        str.t("term.exported") + "：" + path
                                    } else {
                                        str.t("common.operationFailed")
                                    }
                                )
                            }
                        }
                        .padding(horizontal = 6.dp, vertical = 3.dp)
                )
            }
            Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                if (lines.isEmpty()) {
                    Text(
                        text = str.t("term.noLog"),
                        fontSize = 11.sp,
                        color = AppColors.TextFaint,
                        modifier = Modifier.padding(10.dp)
                    )
                } else {
                    LazyColumn(
                        state = listState,
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                    ) {
                        items(lines) { line ->
                            Text(
                                text = line.replace("\r", ""),
                                fontSize = 10.sp,
                                lineHeight = 15.sp,
                                fontFamily = FontFamily.Monospace,
                                color = AppColors.TerminalText
                            )
                        }
                    }
                }
            }
        }

        if (connected) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedTextField(
                    value = input,
                    onValueChange = { input = it },
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 46.dp),
                    placeholder = {
                        Text(
                            text = str.t("term.inputPlaceholder"),
                            fontSize = 12.sp,
                            color = AppColors.TextFaint,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    },
                    singleLine = true,
                    shape = RoundedCornerShape(12.dp),
                    textStyle = MaterialTheme.typography.bodyMedium.copy(
                        color = AppColors.Text,
                        fontSize = 13.sp,
                        fontFamily = FontFamily.Monospace
                    ),
                    keyboardOptions = KeyboardOptions(
                        keyboardType = KeyboardType.Text,
                        imeAction = ImeAction.Send
                    ),
                    keyboardActions = KeyboardActions(onSend = { send() }),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedTextColor = AppColors.Text,
                        unfocusedTextColor = AppColors.Text,
                        focusedContainerColor = AppColors.Card,
                        unfocusedContainerColor = AppColors.Card,
                        focusedBorderColor = AppColors.BorderStrong,
                        unfocusedBorderColor = AppColors.Border,
                        cursorColor = AppColors.Accent
                    )
                )
                ActionButton(
                    text = if (busy) "…" else str.t("term.send"),
                    onClick = { send() },
                    tone = ButtonTone.Accent,
                    enabled = !busy
                )
            }
        } else {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 6.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Text(
                    text = str.t("term.noConnection"),
                    fontSize = 12.sp,
                    color = AppColors.TextSub
                )
                Text(
                    text = str.t("term.tryWake"),
                    fontSize = 10.sp,
                    color = AppColors.TextFaint
                )
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = str.t("term.autoPaging") + " · " + str.t("term.tryWake"),
                fontSize = 9.sp,
                color = AppColors.TextFaint
            )
            Spacer(Modifier.weight(1f))
            Text(
                text = str.t("app.name") + " V1.1",
                fontSize = 9.sp,
                color = AppColors.TextFaint
            )
        }
    }

    if (showScan) {
        ScanSheet(
            vm = vm,
            str = str,
            bindTarget = null,
            onDismiss = { showScan = false },
            onConnected = { showScan = false }
        )
    }

    if (authPrompt.isNotEmpty()) {
        LoginDialog(
            vm = vm,
            str = str,
            kind = authPrompt,
            failures = loginFailures,
            locked = loginLocked,
            onDismiss = {
                vm.closeAuthPrompt()
            }
        )
    }
}

@Composable
private fun LoginDialog(
    vm: MainViewModel,
    str: Strings,
    kind: String,
    failures: Int,
    locked: Boolean,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var username by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var error by remember { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }

    fun submit() {
        if (locked) {
            error = str.t("term.loginLocked")
            return
        }
        if (password.isEmpty()) {
            error = str.t("common.pleaseInput") + " " + str.t("term.password")
            return
        }
        if (kind == "aaa" && username.isEmpty()) {
            error = str.t("common.pleaseInput") + " " + str.t("term.username")
            return
        }
        if (working) return
        working = true
        error = ""
        scope.launch {
            val ok = vm.login(username, password, kind)
            working = false
            if (ok) {
                password = ""
                showToast(context, str.t("common.success"))
            } else {
                error = if (vm.loginLocked.value) {
                    str.t("term.loginLocked")
                } else {
                    str.t("term.loginFailed")
                }
            }
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(dismissOnBackPress = true, dismissOnClickOutside = false)
    ) {
        Surface(
            modifier = Modifier
                .fillMaxWidth()
                .padding(18.dp),
            shape = RoundedCornerShape(18.dp),
            color = AppColors.Card,
            border = androidx.compose.foundation.BorderStroke(1.dp, AppColors.BorderStrong)
        ) {
            Column(
                modifier = Modifier
                    .padding(18.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(11.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .width(34.dp)
                            .height(34.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(AppColors.Accent),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "ID",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = AppColors.AccentInk
                        )
                    }
                    Spacer(Modifier.width(9.dp))
                    Column {
                        Text(
                            text = str.t("term.loginTitle"),
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = AppColors.Text
                        )
                        Text(
                            text = if (kind == "aaa") {
                                str.t("term.authAaa")
                            } else {
                                str.t("term.authPassword")
                            },
                            fontSize = 10.sp,
                            color = AppColors.TextFaint
                        )
                    }
                }
                Text(
                    text = str.t("term.loginHint"),
                    fontSize = 11.sp,
                    lineHeight = 17.sp,
                    color = AppColors.TextSub
                )
                if (kind == "aaa") {
                    Field(
                        str = str,
                        label = str.t("term.username"),
                        value = username,
                        onValueChange = {
                            username = it
                            error = ""
                        },
                        required = true
                    )
                }
                Field(
                    str = str,
                    label = str.t("term.password"),
                    value = password,
                    onValueChange = {
                        password = it
                        error = ""
                    },
                    required = true,
                    password = true,
                    imeAction = ImeAction.Done
                )
                Text(
                    text = str.tf("term.attempts", (failures + 1).coerceAtMost(3).toString()),
                    fontSize = 10.sp,
                    color = if (locked) AppColors.Danger else AppColors.TextFaint
                )
                if (error.isNotEmpty()) {
                    Text(
                        text = error,
                        fontSize = 11.sp,
                        color = AppColors.Danger
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    ActionButton(
                        text = if (working) "…" else str.t("term.submit"),
                        onClick = { submit() },
                        modifier = Modifier.weight(1f),
                        tone = ButtonTone.Accent,
                        enabled = !working && !locked
                    )
                    ActionButton(
                        text = str.t("common.close"),
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        tone = ButtonTone.Ghost
                    )
                }
            }
        }
    }
}

