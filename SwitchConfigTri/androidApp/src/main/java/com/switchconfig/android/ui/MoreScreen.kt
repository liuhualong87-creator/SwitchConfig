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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings

@Composable
fun MoreScreen(vm: MainViewModel, str: Strings) {
    val connected by vm.connected.collectAsState()
    val projects by vm.repo.projects.collectAsState(initial = emptyList())
    val devices by vm.repo.devices.collectAsState(initial = emptyList())
    val backups by vm.repo.backups.collectAsState(initial = emptyList())
    val auditCount by vm.repo.auditCount.collectAsState(initial = 0)

    var subpage by rememberSaveable { mutableStateOf("hub") }

    BackHandler(enabled = subpage != "hub") {
        subpage = "hub"
    }

    if (subpage == "projects") {
        ProjectsScreen(vm = vm, str = str, onBack = { subpage = "hub" })
    } else if (subpage == "inspect") {
        InspectScreen(vm = vm, str = str, onBack = { subpage = "hub" })
    } else if (subpage == "settings") {
        SettingsScreen(vm = vm, str = str, onBack = { subpage = "hub" })
    } else if (subpage == "compliance") {
        ComplianceScreen(vm = vm, str = str, onBack = { subpage = "hub" })
    } else if (subpage == "batch") {
        BatchScreen(vm = vm, str = str, onBack = { subpage = "hub" })
    } else if (subpage == "topology") {
        TopologyScreen(vm = vm, str = str, onBack = { subpage = "hub" })
    } else if (subpage == "plan") {
        PlanScreen(vm = vm, str = str, onBack = { subpage = "hub" })
    } else if (subpage == "asset") {
        AssetScreen(vm = vm, str = str, onBack = { subpage = "hub" })
    } else {
        Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("more.title"),
            subtitle = str.t("more.subtitle"),
            connected = connected
        )

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 6.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            SectionLabel(text = str.t("home.stats"), hint = str.t("home.offline"))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                MetricCard(
                    label = str.t("home.projects"),
                    value = projects.size.toString(),
                    accent = AppColors.Cyan,
                    modifier = Modifier.weight(1f)
                )
                MetricCard(
                    label = str.t("home.deviceCount"),
                    value = devices.size.toString(),
                    accent = AppColors.Accent,
                    modifier = Modifier.weight(1f)
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                MetricCard(
                    label = str.t("home.backupCount"),
                    value = backups.size.toString(),
                    accent = AppColors.Purple,
                    modifier = Modifier.weight(1f)
                )
                MetricCard(
                    label = str.t("home.auditCount"),
                    value = auditCount.toString(),
                    accent = AppColors.Warn,
                    modifier = Modifier.weight(1f)
                )
            }

            SectionLabel(text = str.t("more.tools"))
            ToolCard(
                glyph = "PRJ",
                title = str.t("dev.title"),
                subtitle = str.t("dev.subtitle"),
                color = AppColors.Cyan,
                onClick = { subpage = "projects" }
            )
            ToolCard(
                glyph = "INS",
                title = str.t("ins.title"),
                subtitle = str.t("ins.subtitle"),
                color = AppColors.Accent,
                onClick = { subpage = "inspect" }
            )
            ToolCard(
                glyph = "CMP",
                title = str.t("cmp.title"),
                subtitle = str.t("cmp.subtitle"),
                color = AppColors.Ok,
                onClick = { subpage = "compliance" }
            )
            ToolCard(
                glyph = "BAT",
                title = str.t("batch.title"),
                subtitle = str.t("batch.subtitle"),
                color = AppColors.Accent,
                onClick = { subpage = "batch" }
            )
            ToolCard(
                glyph = "TOP",
                title = str.t("topo.title"),
                subtitle = str.t("topo.subtitle"),
                color = AppColors.Cyan,
                onClick = { subpage = "topology" }
            )
            ToolCard(
                glyph = "PLAN",
                title = str.t("plan.title"),
                subtitle = str.t("plan.subtitle"),
                color = AppColors.Purple,
                onClick = { subpage = "plan" }
            )
            ToolCard(
                glyph = "AST",
                title = str.t("asset.title"),
                subtitle = str.t("asset.subtitle"),
                color = AppColors.Warn,
                onClick = { subpage = "asset" }
            )
            ToolCard(
                glyph = "SET",
                title = str.t("set.title"),
                subtitle = str.t("set.subtitle"),
                color = AppColors.Purple,
                onClick = { subpage = "settings" }
            )

            InfoBanner(text = str.t("home.safetyText"), tone = PillTone.Info)

            CardBox(spacing = 6.dp) {
                Text(
                    text = str.t("set.about"),
                    fontSize = 12.sp,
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
                    text = str.t("set.version") + "：1.1.0 (" + str.t("common.version") + " 110)",
                    fontSize = 9.sp,
                    color = AppColors.TextFaint
                )
            }
        }
    }
}
}

@Composable
private fun MetricCard(
    label: String,
    value: String,
    accent: Color,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(AppColors.Card)
            .border(1.dp, AppColors.Border, RoundedCornerShape(16.dp))
            .padding(13.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(
            text = value,
            fontSize = 24.sp,
            fontWeight = FontWeight.Bold,
            color = accent
        )
        Text(
            text = label,
            fontSize = 9.sp,
            color = AppColors.TextSub
        )
    }
}

@Composable
private fun ToolCard(
    glyph: String,
    title: String,
    subtitle: String,
    color: Color,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(AppColors.Card)
            .border(1.dp, AppColors.Border, RoundedCornerShape(18.dp))
            .clickable(onClick = onClick)
            .padding(13.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(42.dp)
                .clip(RoundedCornerShape(13.dp))
                .background(color.copy(alpha = 0.11f))
                .border(1.dp, color.copy(alpha = 0.28f), RoundedCornerShape(13.dp)),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = glyph,
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold,
                color = color
            )
        }
        Spacer(Modifier.width(11.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = title,
                fontSize = 14.sp,
                fontWeight = FontWeight.Medium,
                color = AppColors.Text
            )
            Text(
                text = subtitle,
                fontSize = 9.sp,
                color = AppColors.TextFaint,
                maxLines = 1
            )
        }
        Text(text = "›", fontSize = 22.sp, color = AppColors.TextFaint)
    }
    }
