package com.switchconfig.android.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.FileStore
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import com.switchconfig.core.Compliance
import com.switchconfig.core.ComplianceItem
import com.switchconfig.core.Vrp
import kotlinx.coroutines.launch

@Composable
fun ComplianceScreen(vm: MainViewModel, str: Strings, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val connected by vm.connected.collectAsState()
    var scanning by remember { mutableStateOf(false) }
    var items by remember { mutableStateOf<List<ComplianceItem>>(emptyList()) }
    var score by remember { mutableStateOf(0) }
    var summary by remember { mutableStateOf("") }

    BackHandler { onBack() }

    fun statusText(status: String) = when (status) {
        "pass" -> str.t("verify.pass")
        "warn" -> str.t("verify.warn")
        "fail" -> str.t("verify.fail")
        else -> str.t("verify.unknown")
    }

    fun statusTone(status: String) = when (status) {
        "pass" -> PillTone.Ok
        "warn" -> PillTone.Warn
        "fail" -> PillTone.Danger
        else -> PillTone.Info
    }

    fun scan() {
        if (!connected || scanning) return
        scope.launch {
            scanning = true
            val result = vm.runTerminal("display current-configuration")
            if (!result.success) {
                showToast(context, str.t("diff.readFailed"))
                scanning = false
                return@launch
            }
            val config = Vrp.cleanConfigOutput(result.output, "display current-configuration")
            val evaluated = Compliance.evaluate(config)
            items = evaluated
            score = Compliance.score(evaluated)
            val passCount = evaluated.count { it.status == "pass" }
            val warnCount = evaluated.count { it.status == "warn" }
            val failCount = evaluated.count { it.status == "fail" }
            summary = str.t("verify.pass") + " " + passCount + " · " + str.t("verify.warn") + " " + warnCount +
                " · " + str.t("verify.fail") + " " + failCount
            scanning = false
            showToast(context, str.t("cmp.done"))
        }
    }

    fun exportScript() {
        if (items.isEmpty()) return
        val script = Compliance.buildRemediation(items)
        val path = FileStore.writeText(FileStore.exportsDir(context), "remediation-${FileStore.safeStamp()}.txt", script)
        showToast(context, str.t("rep.exported") + "：" + path)
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("cmp.title"),
            subtitle = str.t("cmp.subtitle"),
            connected = connected,
            onBack = onBack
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
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(text = str.t("cmp.score"), fontSize = 10.sp, color = AppColors.TextFaint)
                        Text(
                            text = score.toString(),
                            fontSize = 30.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (score >= 80) AppColors.Ok else if (score >= 60) AppColors.Warn else AppColors.Danger
                        )
                    }
                    if (summary.isNotEmpty()) {
                        StatusPill(text = summary, tone = PillTone.Info)
                    }
                }
                Text(text = str.t("cmp.hint"), fontSize = 10.sp, color = AppColors.TextFaint)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    ActionButton(
                        text = if (scanning) str.t("cmp.scanning") else str.t("cmp.scan"),
                        onClick = { scan() },
                        tone = ButtonTone.Accent,
                        enabled = connected && !scanning
                    )
                    ActionButton(
                        text = str.t("cmp.exportScript"),
                        onClick = { exportScript() },
                        tone = ButtonTone.Ghost,
                        enabled = items.isNotEmpty()
                    )
                }
            }

            if (items.isEmpty()) {
                EmptyState(text = str.t("cmp.noResult"), glyph = "✓")
            } else {
                items.forEach { item ->
                    CardBox(spacing = 6.dp) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                text = str.t(item.nameKey),
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium,
                                color = AppColors.Text,
                                modifier = Modifier.weight(1f)
                            )
                            StatusPill(text = statusText(item.status), tone = statusTone(item.status))
                        }
                        if (item.remediation.isNotEmpty()) {
                            Text(
                                text = item.remediation.joinToString("\n"),
                                fontSize = 10.sp,
                                fontFamily = FontFamily.Monospace,
                                color = AppColors.TextSub,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .background(AppColors.TerminalBg)
                                    .padding(8.dp)
                            )
                        }
                    }
                }
            }
        }
    }
}
