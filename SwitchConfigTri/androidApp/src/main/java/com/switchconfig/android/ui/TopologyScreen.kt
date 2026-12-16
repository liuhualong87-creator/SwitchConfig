package com.switchconfig.android.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import com.switchconfig.android.TopoEntity
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

@Composable
fun TopologyScreen(vm: MainViewModel, str: Strings, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val nodes by vm.repo.topoNodes.collectAsState(initial = emptyList())

    var name by rememberSaveable { mutableStateOf("") }
    var nodeType by rememberSaveable { mutableStateOf("switch") }
    var parent by rememberSaveable { mutableStateOf("") }
    var linkType by rememberSaveable { mutableStateOf("uplink") }
    var remark by rememberSaveable { mutableStateOf("") }
    var positions by remember { mutableStateOf<Map<Long, Pair<Float, Float>>>(emptyMap()) }

    BackHandler { onBack() }

    LaunchedEffect(nodes) {
        val map = positions.toMutableMap()
        nodes.forEach { node ->
            if (!map.containsKey(node.id)) map[node.id] = node.x.toFloat() to node.y.toFloat()
        }
        positions = map
    }

    fun addNode() {
        if (name.trim().isEmpty()) {
            showToast(context, str.t("topo.nameRequired"))
            return
        }
        scope.launch {
            val count = nodes.size
            vm.repo.addTopo(name.trim(), nodeType, parent.trim(), linkType, remark.trim(),
                16 + (count % 3) * 112, 16 + (count / 3) * 76)
            name = ""
            parent = ""
            remark = ""
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("topo.title"),
            subtitle = str.t("topo.subtitle"),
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
                Field(str = str, label = str.t("topo.node"), value = name,
                    onValueChange = { name = it }, placeholder = "SW1")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    chip(str.t("topo.switch"), nodeType == "switch") { nodeType = "switch" }
                    chip("AC", nodeType == "ac") { nodeType = "ac" }
                    chip("FW", nodeType == "firewall") { nodeType = "firewall" }
                    chip("AR", nodeType == "router") { nodeType = "router" }
                }
                Field(str = str, label = str.t("topo.parent"), value = parent,
                    onValueChange = { parent = it }, placeholder = "SW-CORE")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    chip(str.t("topo.uplink"), linkType == "uplink") { linkType = "uplink" }
                    chip("Trunk", linkType == "trunk") { linkType = "trunk" }
                    chip("Access", linkType == "access") { linkType = "access" }
                }
                Field(str = str, label = str.t("common.note"), value = remark,
                    onValueChange = { remark = it }, placeholder = "GE0/0/1")
                ActionButton(text = str.t("common.add"), onClick = { addNode() },
                    tone = ButtonTone.Primary)
            }

            if (nodes.isNotEmpty()) {
                CardBox(spacing = 6.dp) {
                    Text(text = str.t("topo.canvasHint"), fontSize = 10.sp, color = AppColors.TextFaint)
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(420.dp)
                            .background(AppColors.TerminalBg)
                            .border(1.dp, AppColors.Border, RoundedCornerShape(10.dp))
                    ) {
                        Canvas(modifier = Modifier.fillMaxSize()) {
                            nodes.forEach { node ->
                                val child = positions[node.id] ?: return@forEach
                                val parentNode = nodes.firstOrNull { it.name == node.parent } ?: return@forEach
                                val p = positions[parentNode.id] ?: return@forEach
                                drawLine(
                                    color = AppColors.Cyan,
                                    start = androidx.compose.ui.geometry.Offset(child.first + 48.dp.toPx(),
                                        child.second + 21.dp.toPx()),
                                    end = androidx.compose.ui.geometry.Offset(p.first + 48.dp.toPx(),
                                        p.second + 21.dp.toPx()),
                                    strokeWidth = 1.5f
                                )
                            }
                        }
                        nodes.forEach { node ->
                            val pos = positions[node.id] ?: (node.x.toFloat() to node.y.toFloat())
                            Box(
                                modifier = Modifier
                                    .offset { IntOffset(pos.first.roundToInt(), pos.second.roundToInt()) }
                                    .size(width = 96.dp, height = 42.dp)
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(AppColors.CardAlt)
                                    .border(1.dp, AppColors.Border, RoundedCornerShape(10.dp))
                                    .pointerInput(node.id) {
                                        detectDragGestures(
                                            onDragEnd = {
                                                val latest = positions[node.id] ?: return@detectDragGestures
                                                scope.launch {
                                                    vm.repo.updateTopoPosition(node.id,
                                                        latest.first.roundToInt(), latest.second.roundToInt())
                                                }
                                            }
                                        ) { change, drag ->
                                            change.consume()
                                            val current = positions[node.id] ?: (node.x.toFloat() to node.y.toFloat())
                                            val next = (current.first + drag.x).coerceIn(0f, size.width - 96.dp.toPx()) to
                                                (current.second + drag.y).coerceIn(0f, 420.dp.toPx() - 42.dp.toPx())
                                            positions = positions + (node.id to next)
                                        }
                                    },
                                contentAlignment = Alignment.Center
                            ) {
                                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                    Text(text = node.name, fontSize = 10.sp, color = AppColors.Text,
                                        maxLines = 1)
                                    Text(text = node.nodeType, fontSize = 8.sp, color = AppColors.TextFaint)
                                }
                            }
                        }
                    }
                }

                nodes.forEach { node ->
                    CardBox(spacing = 4.dp) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(text = node.name + " · " + node.nodeType, fontSize = 12.sp,
                                    color = AppColors.Text)
                                Text(text = (node.parent.ifEmpty { "-" }) + " · " + node.linkType,
                                    fontSize = 9.sp, color = AppColors.TextFaint)
                            }
                            Text(text = str.t("common.delete"), fontSize = 10.sp, color = AppColors.Danger,
                                modifier = Modifier.clickable {
                                    scope.launch { vm.repo.deleteTopo(node.id) }
                                }.padding(6.dp))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun chip(label: String, active: Boolean, onClick: () -> Unit) {
    Text(
        text = label,
        fontSize = 10.sp,
        color = if (active) AppColors.BgDeep else AppColors.TextSub,
        modifier = Modifier
            .clip(RoundedCornerShape(18.dp))
            .background(if (active) AppColors.Accent else AppColors.CardAlt)
            .border(1.dp, if (active) AppColors.Accent else AppColors.Border, RoundedCornerShape(18.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 6.dp)
    )
}
