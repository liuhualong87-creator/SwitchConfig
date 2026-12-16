package com.switchconfig.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings

private data class TabSpec(val glyph: String, val labelKey: String)

private val TABS = listOf(
    TabSpec("⌂", "nav.home"),
    TabSpec(">_", "nav.term"),
    TabSpec("▤", "nav.config"),
    TabSpec("≣", "nav.templates"),
    TabSpec("▦", "nav.backup"),
    TabSpec("⋯", "nav.more")
)

@Composable
fun SwitchConfigRoot(vm: MainViewModel = viewModel()) {
    val lang by vm.lang.collectAsState()
    val str = remember(lang) { Strings(lang) }
    var tabIndex by rememberSaveable { mutableIntStateOf(0) }
    val task by vm.task.collectAsState()

    Scaffold(
        containerColor = AppColors.Bg,
        contentWindowInsets = WindowInsets.safeDrawing,
        bottomBar = {
            Surface(color = AppColors.Card) {
                Column {
                    HorizontalDivider(color = AppColors.Border)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .navigationBarsPadding()
                            .height(60.dp)
                    ) {
                        TABS.forEachIndexed { index, spec ->
                            val selected = tabIndex == index
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight()
                                    .clickable { tabIndex = index }
                                    .padding(top = 6.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = androidx.compose.foundation.layout.Arrangement.Center
                            ) {
                                Text(
                                    text = spec.glyph,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (selected) AppColors.Accent else AppColors.TextFaint
                                )
                                Text(
                                    text = str.t(spec.labelKey),
                                    fontSize = 9.sp,
                                    color = if (selected) AppColors.Accent else AppColors.TextFaint,
                                    textAlign = TextAlign.Center,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.padding(horizontal = 2.dp)
                                )
                            }
                        }
                    }
                }
            }
        }
    ) { padding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
        ) {
            when (tabIndex) {
                0 -> HomeScreen(
                    vm = vm,
                    str = str,
                    onOpenTab = { tabIndex = it }
                )
                1 -> TerminalScreen(vm = vm, str = str)
                2 -> ConfigScreen(
                    vm = vm,
                    str = str,
                    onOpenTerminal = { tabIndex = 1 }
                )
                3 -> TemplateScreen(
                    vm = vm,
                    str = str,
                    onOpenTerminal = { tabIndex = 1 }
                )
                4 -> BackupScreen(vm = vm, str = str)
                else -> MoreScreen(vm = vm, str = str)
            }
        }
    }

    val currentTask = task
    if (currentTask != null) {
        TaskDialog(
            str = str,
            task = currentTask,
            onStop = { vm.stopTask() },
            onContinue = { vm.continueTask() },
            onClose = { vm.dismissTask() }
        )
    }
}

@Composable
private fun TabGlyphBox(text: String, selected: Boolean) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(if (selected) AppColors.OkBg else AppColors.Card)
            .padding(horizontal = 6.dp, vertical = 2.dp)
    ) {
        Text(
            text = text,
            fontSize = 10.sp,
            color = if (selected) AppColors.Accent else AppColors.TextFaint
        )
    }
}
