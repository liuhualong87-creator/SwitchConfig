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
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.InspectionSpec
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import com.switchconfig.core.CheckItem
import com.switchconfig.core.Report
import com.switchconfig.core.Vrp
import kotlinx.coroutines.launch

@Composable
fun InspectScreen(
    vm: MainViewModel,
    str: Strings,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    val connected by vm.connected.collectAsState()
    val results by vm.inspectionResults.collectAsState()
    val summary by vm.inspectionSummary.collectAsState()
    val savedPath by vm.inspectionSavedPath.collectAsState()
    val task by vm.task.collectAsState()
    val settings by vm.settings.collectAsState()
    val detected by vm.detectedModel.collectAsState()
    val scope = rememberCoroutineScope()
    val running = task?.let { it.running || it.paused } == true

    var cpuOn by rememberSaveable { mutableStateOf(true) }
    var memOn by rememberSaveable { mutableStateOf(true) }
    var portOn by rememberSaveable { mutableStateOf(true) }
    var alarmOn by rememberSaveable { mutableStateOf(true) }
    var opticalOn by rememberSaveable { mutableStateOf(true) }
    var stackOn by rememberSaveable { mutableStateOf(false) }
    var trunkOn by rememberSaveable { mutableStateOf(false) }
    var apOn by rememberSaveable { mutableStateOf(false) }
    var licenseOn by rememberSaveable { mutableStateOf(false) }
    var expandedKey by rememberSaveable { mutableStateOf("") }

    val specs = buildList {
        if (cpuOn) add(InspectionSpec("cpu", "ins.cpu", "display cpu-usage"))
        if (memOn) add(InspectionSpec("mem", "ins.memory", "display memory-usage"))
        if (portOn) add(InspectionSpec("port", "ins.ports", "display interface brief"))
        if (alarmOn) add(InspectionSpec("alarm", "ins.alarm", "display alarm active"))
        if (opticalOn) {
            add(
                InspectionSpec(
                    "optical",
                    "ins.optical",
                    "display transceiver diagnosis interface"
                )
            )
        }
        if (stackOn) add(InspectionSpec("stack", "ins.stack", "display stack"))
        if (trunkOn) add(InspectionSpec("trunk", "ins.trunk", "display eth-trunk"))
        if (apOn) add(InspectionSpec("ap", "ins.ap", "display ap all"))
        if (licenseOn) add(InspectionSpec("license", "ins.license", "display license"))
    }

    fun runInspection() {
        if (!connected) {
            showToast(context, str.t("common.connectFirst"))
            return
        }
        if (specs.isEmpty()) {
            showToast(context, str.t("ins.selectAll"))
            return
        }
        val started = vm.startInspection(specs)
        if (!started) {
            showToast(context, str.t("err.busy"))
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("ins.title"),
            subtitle = str.t("ins.subtitle"),
            connected = connected,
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
            CardBox(spacing = 5.dp) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = str.t("ins.selectAll"),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = AppColors.TextSub
                    )
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = specs.size.toString() + "/9",
                        fontSize = 10.sp,
                        color = AppColors.Accent
                    )
                }
                LabeledSwitch(
                    title = str.t("ins.cpu"),
                    subtitle = "display cpu-usage",
                    checked = cpuOn,
                    onCheckedChange = { cpuOn = it }
                )
                LabeledSwitch(
                    title = str.t("ins.memory"),
                    subtitle = "display memory-usage",
                    checked = memOn,
                    onCheckedChange = { memOn = it }
                )
                LabeledSwitch(
                    title = str.t("ins.ports"),
                    subtitle = "display interface brief",
                    checked = portOn,
                    onCheckedChange = { portOn = it }
                )
                LabeledSwitch(
                    title = str.t("ins.alarm"),
                    subtitle = "display alarm active",
                    checked = alarmOn,
                    onCheckedChange = { alarmOn = it }
                )
                LabeledSwitch(
                    title = str.t("ins.optical"),
                    subtitle = "display transceiver diagnosis interface",
                    checked = opticalOn,
                    onCheckedChange = { opticalOn = it }
                )
                LabeledSwitch(
                    title = str.t("ins.stack"),
                    subtitle = "display stack",
                    checked = stackOn,
                    onCheckedChange = { stackOn = it }
                )
                LabeledSwitch(
                    title = str.t("ins.trunk"),
                    subtitle = "display eth-trunk",
                    checked = trunkOn,
                    onCheckedChange = { trunkOn = it }
                )
                LabeledSwitch(
                    title = str.t("ins.ap"),
                    subtitle = "display ap all",
                    checked = apOn,
                    onCheckedChange = { apOn = it }
                )
                LabeledSwitch(
                    title = str.t("ins.license"),
                    subtitle = "display license",
                    checked = licenseOn,
                    onCheckedChange = { licenseOn = it }
                )
            }

            ActionButton(
                text = str.t("ins.runAll"),
                onClick = { runInspection() },
                tone = ButtonTone.Accent,
                enabled = connected && !running
            )
            if (!connected) {
                InfoBanner(text = str.t("config.needConnected"), tone = PillTone.Warn)
            }
            Text(
                text = str.t("ins.hint"),
                fontSize = 9.sp,
                color = AppColors.TextFaint
            )

            if (summary.isNotEmpty()) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    StatusPill(text = summary, tone = PillTone.Ok)
                    Spacer(Modifier.weight(1f))
                    ActionButton(
                        text = str.t("rep.exportReport"),
                        onClick = {
                            val items = results.map {
                                CheckItem(
                                    key = it.titleKey,
                                    status = if (it.success) "pass" else "fail",
                                    detailKey = if (it.success) "${it.elapsedMs} ms" else str.t("common.failed"),
                                    detailArgs = emptyList(),
                                    raw = it.output
                                )
                            }
                            val html = Report.acceptanceHtml(items, vm.activeDeviceName.value,
                                detected?.label ?: "", if (detected != null) "VRP" else "",
                                settings.operator, settings.lang)
                            scope.launch {
                                val path = vm.saveExport("acceptance", "html", html)
                                showToast(context, if (path != null)
                                    str.t("rep.exported") + "：" + path
                                else str.t("common.operationFailed"))
                            }
                        },
                        tone = ButtonTone.Ghost,
                        compact = true,
                        enabled = results.isNotEmpty()
                    )
                }
            }
            if (savedPath.isNotEmpty()) {
                Text(
                    text = str.t("ins.recordSaved") + "：" + savedPath,
                    fontSize = 9.sp,
                    color = AppColors.TextFaint
                )
            }

            if (results.isNotEmpty()) {
                SectionLabel(
                    text = str.t("ins.result"),
                    hint = results.size.toString() + " " + str.t("common.items")
                )
                results.forEach { item ->
                    val expanded = expandedKey == item.key
                    CardBox(spacing = 7.dp) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            StatusPill(
                                text = if (item.success) {
                                    str.t("common.success")
                                } else {
                                    str.t("common.failed")
                                },
                                tone = if (item.success) PillTone.Ok else PillTone.Danger
                            )
                            Spacer(Modifier.width(8.dp))
                            Text(
                                text = str.t(item.titleKey),
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium,
                                color = AppColors.Text
                            )
                            Spacer(Modifier.weight(1f))
                            Text(
                                text = item.elapsedMs.toString() + " ms",
                                fontSize = 9.sp,
                                color = AppColors.TextFaint
                            )
                        }
                        if (item.extra.isNotEmpty()) {
                            Text(
                                text = item.extra,
                                fontSize = 10.sp,
                                color = AppColors.Cyan
                            )
                        }
                        if (item.output.isNotEmpty()) {
                            Text(
                                text = if (expanded) {
                                    item.output
                                } else {
                                    Vrp.excerptForDisplay(item.output, 900)
                                },
                                fontSize = 9.sp,
                                lineHeight = 13.sp,
                                fontFamily = FontFamily.Monospace,
                                color = AppColors.TextSub,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(AppColors.TerminalBg)
                                    .border(1.dp, AppColors.Border, RoundedCornerShape(10.dp))
                                    .clickable {
                                        expandedKey = if (expanded) "" else item.key
                                    }
                                    .padding(9.dp)
                            )
                            Text(
                                text = str.t("ins.tapExpand"),
                                fontSize = 9.sp,
                                color = AppColors.TextFaint
                            )
                        } else {
                            Text(
                                text = str.error(item.error),
                                fontSize = 10.sp,
                                color = AppColors.Danger
                            )
                        }
                    }
                }
            } else {
                EmptyState(text = str.t("ins.noOutput"), glyph = "◎")
            }
        }
    }
}
