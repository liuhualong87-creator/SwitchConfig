package com.switchconfig.android.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings

/**
 * 首页看板，对齐鸿蒙 Index.ets：
 * 品牌头 + 渐变 Hero（连接状态 / 当前设备 / 扫描·终端）+ 现场概览 4 指标
 * + 8 个快捷磁贴 + 最近 3 条审计 + 安全提示 + 版本尾注。
 */
@Composable
fun HomeScreen(
    vm: MainViewModel,
    str: Strings,
    onOpenTab: (Int) -> Unit
) {
    val connected by vm.connected.collectAsState()
    val bleName by vm.deviceName.collectAsState()
    val projects by vm.repo.projects.collectAsState(initial = emptyList())
    val devices by vm.repo.devices.collectAsState(initial = emptyList())
    val backups by vm.repo.backups.collectAsState(initial = emptyList())
    val auditCount by vm.repo.auditCount.collectAsState(initial = 0)
    val recent by vm.repo.audits(3).collectAsState(initial = emptyList())

    var subpage by rememberSaveable { mutableStateOf("home") }
    var showScan by rememberSaveable { mutableStateOf(false) }

    BackHandler(enabled = subpage != "home") { subpage = "home" }

    if (subpage == "projects") {
        ProjectsScreen(vm = vm, str = str, onBack = { subpage = "home" })
        return
    }
    if (subpage == "inspect") {
        InspectScreen(vm = vm, str = str, onBack = { subpage = "home" })
        return
    }
    if (subpage == "settings") {
        SettingsScreen(vm = vm, str = str, onBack = { subpage = "home" })
        return
    }
    if (subpage == "batch") {
        BatchScreen(vm = vm, str = str, onBack = { subpage = "home" })
        return
    }
    if (subpage == "compliance") {
        ComplianceScreen(vm = vm, str = str, onBack = { subpage = "home" })
        return
    }
    if (subpage == "asset") {
        AssetScreen(vm = vm, str = str, onBack = { subpage = "home" })
        return
    }
    if (subpage == "topology") {
        TopologyScreen(vm = vm, str = str, onBack = { subpage = "home" })
        return
    }
    if (subpage == "plan") {
        PlanScreen(vm = vm, str = str, onBack = { subpage = "home" })
        return
    }

    Column(modifier = Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .size(42.dp)
                    .clip(RoundedCornerShape(13.dp))
                    .background(AppColors.Accent),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "SC",
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color(0xFF04231F)
                )
            }
            Spacer(Modifier.width(11.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = str.t("app.name"),
                    fontSize = 19.sp,
                    fontWeight = FontWeight.Bold,
                    color = AppColors.Text
                )
                Text(
                    text = str.t("app.tagline"),
                    fontSize = 10.sp,
                    color = AppColors.TextFaint,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Box(
                modifier = Modifier
                    .size(40.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(AppColors.Card)
                    .border(1.dp, AppColors.Border, RoundedCornerShape(12.dp))
                    .clickable { subpage = "settings" },
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "SET",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = AppColors.TextSub
                )
            }
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            HeroCard(
                str = str,
                connected = connected,
                bleName = bleName,
                onScan = { showScan = true },
                onTerminal = { onOpenTab(1) }
            )

            SectionLabel(text = str.t("home.stats"), hint = str.t("home.quickActions"))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                MiniMetric(
                    label = str.t("home.projects"),
                    value = projects.size.toString(),
                    accent = AppColors.Cyan,
                    modifier = Modifier.weight(1f)
                )
                MiniMetric(
                    label = str.t("home.deviceCount"),
                    value = devices.size.toString(),
                    accent = AppColors.Accent,
                    modifier = Modifier.weight(1f)
                )
                MiniMetric(
                    label = str.t("home.backupCount"),
                    value = backups.size.toString(),
                    accent = AppColors.Purple,
                    modifier = Modifier.weight(1f)
                )
                MiniMetric(
                    label = str.t("home.auditCount"),
                    value = auditCount.toString(),
                    accent = AppColors.Warn,
                    modifier = Modifier.weight(1f)
                )
            }

            SectionLabel(text = str.t("home.quickActions"))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                QuickTile(
                    glyph = "BLE",
                    title = str.t("home.scan"),
                    subtitle = str.t("ble.subtitle"),
                    accent = AppColors.Cyan,
                    modifier = Modifier.weight(1f),
                    onClick = { showScan = true }
                )
                QuickTile(
                    glyph = "TERM",
                    title = str.t("home.terminal"),
                    subtitle = str.t("term.subtitle"),
                    accent = AppColors.Accent,
                    modifier = Modifier.weight(1f),
                    onClick = { onOpenTab(1) }
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                QuickTile(
                    glyph = "VLAN",
                    title = str.t("home.commission"),
                    subtitle = str.t("config.subtitle"),
                    accent = AppColors.Blue,
                    modifier = Modifier.weight(1f),
                    onClick = { onOpenTab(2) }
                )
                QuickTile(
                    glyph = "TPL",
                    title = str.t("home.templates"),
                    subtitle = str.t("tpl.subtitle"),
                    accent = AppColors.Purple,
                    modifier = Modifier.weight(1f),
                    onClick = { onOpenTab(3) }
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                QuickTile(
                    glyph = "BAT",
                    title = str.t("batch.title"),
                    subtitle = str.t("batch.subtitle"),
                    accent = AppColors.Accent,
                    modifier = Modifier.weight(1f),
                    onClick = { subpage = "batch" }
                )
                QuickTile(
                    glyph = "BAK",
                    title = str.t("home.backup"),
                    subtitle = str.t("bak.subtitle"),
                    accent = AppColors.Warn,
                    modifier = Modifier.weight(1f),
                    onClick = { onOpenTab(4) }
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                QuickTile(
                    glyph = "INS",
                    title = str.t("home.inspect"),
                    subtitle = str.t("ins.subtitle"),
                    accent = AppColors.Ok,
                    modifier = Modifier.weight(1f),
                    onClick = { subpage = "inspect" }
                )
                QuickTile(
                    glyph = "DEV",
                    title = str.t("home.devices"),
                    subtitle = str.t("dev.subtitle"),
                    accent = AppColors.Cyan,
                    modifier = Modifier.weight(1f),
                    onClick = { subpage = "projects" }
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                QuickTile(
                    glyph = "CMP",
                    title = str.t("cmp.title"),
                    subtitle = str.t("cmp.subtitle"),
                    accent = AppColors.Ok,
                    modifier = Modifier.weight(1f),
                    onClick = { subpage = "compliance" }
                )
                QuickTile(
                    glyph = "ASSET",
                    title = str.t("asset.title"),
                    subtitle = str.t("asset.subtitle"),
                    accent = AppColors.Warn,
                    modifier = Modifier.weight(1f),
                    onClick = { subpage = "asset" }
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                QuickTile(
                    glyph = "TOPO",
                    title = str.t("topo.title"),
                    subtitle = str.t("topo.subtitle"),
                    accent = AppColors.Cyan,
                    modifier = Modifier.weight(1f),
                    onClick = { subpage = "topology" }
                )
                QuickTile(
                    glyph = "PLAN",
                    title = str.t("plan.title"),
                    subtitle = str.t("plan.subtitle"),
                    accent = AppColors.Purple,
                    modifier = Modifier.weight(1f),
                    onClick = { subpage = "plan" }
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                QuickTile(
                    glyph = "SET",
                    title = str.t("home.settings"),
                    subtitle = str.t("set.subtitle"),
                    accent = AppColors.TextSub,
                    modifier = Modifier.weight(1f),
                    onClick = { subpage = "settings" }
                )
            }

            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .width(3.dp)
                        .height(16.dp)
                        .clip(RoundedCornerShape(2.dp))
                        .background(AppColors.Accent)
                )
                Text(
                    text = str.t("home.recentAudit"),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = AppColors.Text,
                    modifier = Modifier.padding(start = 8.dp)
                )
                Spacer(Modifier.weight(1f))
                Text(
                    text = str.t("home.viewAll"),
                    fontSize = 10.sp,
                    color = AppColors.Cyan,
                    modifier = Modifier.clickable { subpage = "settings" }
                )
            }

            CardBox(spacing = 0.dp) {
                if (recent.isEmpty()) {
                    EmptyState(text = str.t("home.emptyAudit"), glyph = "◌")
                } else {
                    recent.forEachIndexed { index, item ->
                        if (index > 0) {
                            HorizontalDivider(color = AppColors.Border)
                        }
                        RecentAuditRow(str = str, item = item)
                    }
                }
            }

            InfoBanner(text = str.t("home.safetyText"), tone = PillTone.Warn)

            Text(
                text = "SwitchConfig V1.1 · BLE NUS · 9600 8N1 · " + str.t("home.offline"),
                fontSize = 10.sp,
                color = AppColors.TextFaint,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 4.dp, bottom = 18.dp)
            )
        }
    }

    if (showScan) {
        ScanSheet(
            vm = vm,
            str = str,
            bindTarget = null,
            onDismiss = { showScan = false },
            onConnected = {
                showScan = false
                onOpenTab(1)
            },
            onOpenDevices = { subpage = "projects" }
        )
    }
}

@Composable
private fun HeroCard(
    str: Strings,
    connected: Boolean,
    bleName: String,
    onScan: () -> Unit,
    onTerminal: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(
                Brush.linearGradient(
                    listOf(Color(0xFF123049), Color(0xFF0D1E31), Color(0xFF0B1726))
                )
            )
            .border(1.dp, Color(0xFF20405C), RoundedCornerShape(20.dp))
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            StatusPill(
                text = if (connected) str.t("common.connected") else str.t("common.disconnected"),
                tone = if (connected) PillTone.Ok else PillTone.Muted
            )
            Spacer(Modifier.width(8.dp))
            StatusPill(text = str.t("home.offline"), tone = PillTone.Info)
            Spacer(Modifier.weight(1f))
            Text(text = "BLE NUS", fontSize = 10.sp, color = AppColors.TextFaint)
        }

        Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Text(
                text = str.t("home.title"),
                fontSize = 26.sp,
                fontWeight = FontWeight.Bold,
                color = AppColors.Text
            )
            Text(
                text = str.t("home.subtitle"),
                fontSize = 11.sp,
                color = AppColors.TextSub
            )
        }

        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(modifier = Modifier.weight(1f)) {
                Text(text = str.t("home.activeDevice"), fontSize = 10.sp, color = AppColors.TextFaint)
                Text(
                    text = if (bleName.isNotEmpty()) bleName else str.t("home.noDevice"),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = if (bleName.isNotEmpty()) AppColors.Accent else AppColors.TextSub,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ActionButton(
                    text = str.t("home.scan"),
                    onClick = onScan,
                    tone = ButtonTone.Primary,
                    compact = true
                )
                ActionButton(
                    text = str.t("home.terminal"),
                    onClick = onTerminal,
                    tone = ButtonTone.Ghost,
                    compact = true
                )
            }
        }
    }
}

@Composable
private fun MiniMetric(
    label: String,
    value: String,
    accent: Color,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(14.dp))
            .background(AppColors.Card)
            .border(1.dp, AppColors.Border, RoundedCornerShape(14.dp))
            .padding(vertical = 11.dp, horizontal = 8.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        Text(text = value, fontSize = 20.sp, fontWeight = FontWeight.Bold, color = accent)
        Text(
            text = label,
            fontSize = 9.sp,
            color = AppColors.TextSub,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun QuickTile(
    glyph: String,
    title: String,
    subtitle: String,
    accent: Color,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Column(
        modifier = modifier
            .height(118.dp)
            .clip(RoundedCornerShape(18.dp))
            .background(AppColors.Card)
            .border(1.dp, AppColors.Border, RoundedCornerShape(18.dp))
            .clickable(onClick = onClick)
            .padding(13.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                modifier = Modifier
                    .size(36.dp)
                    .clip(RoundedCornerShape(11.dp))
                    .background(accent.copy(alpha = 0.10f))
                    .border(1.dp, accent.copy(alpha = 0.24f), RoundedCornerShape(11.dp)),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = glyph,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = accent
                )
            }
            Spacer(Modifier.weight(1f))
            Text(text = "›", fontSize = 18.sp, color = AppColors.TextFaint)
        }
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                text = title,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                color = AppColors.Text,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = subtitle,
                fontSize = 10.sp,
                color = AppColors.TextFaint,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun RecentAuditRow(str: Strings, item: com.switchconfig.android.AuditEntity) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = str.audit(item.operateType),
                    fontSize = 10.sp,
                    color = AppColors.Cyan,
                    modifier = Modifier
                        .clip(RoundedCornerShape(4.dp))
                        .background(Color(0xFF122A3A))
                        .padding(horizontal = 6.dp, vertical = 2.dp)
                )
                Spacer(Modifier.width(6.dp))
                Text(
                    text = if (item.result == "success") str.t("common.success") else str.t("common.failed"),
                    fontSize = 10.sp,
                    color = if (item.result == "success") AppColors.Ok else AppColors.Danger
                )
            }
            val first = item.commandContent.substringBefore('\n')
            Text(
                text = if (first.isNotEmpty()) first else "-",
                fontSize = 11.sp,
                color = AppColors.TextSub,
                fontFamily = FontFamily.Monospace,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Text(
            text = shortTime(item.operateTime),
            fontSize = 10.sp,
            color = AppColors.TextFaint
        )
    }
}
