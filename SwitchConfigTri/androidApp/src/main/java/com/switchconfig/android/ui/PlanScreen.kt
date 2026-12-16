package com.switchconfig.android.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import kotlinx.coroutines.launch

@Composable
fun PlanScreen(vm: MainViewModel, str: Strings, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var templateName by rememberSaveable { mutableStateOf("PLAN_IMPORT") }
    var vlanText by rememberSaveable { mutableStateOf("10,MGMT_VLAN\n20,SERVICE") }
    var portText by rememberSaveable {
        mutableStateOf("GigabitEthernet0/0/1,access,10,UPLINK\nGigabitEthernet0/0/2,trunk,10,TRUNK,10 20")
    }
    var preview by remember { mutableStateOf("") }
    var issues by remember { mutableStateOf<List<String>>(emptyList()) }
    var saving by remember { mutableStateOf(false) }

    BackHandler { onBack() }

    fun validate(): List<String> {
        val list = mutableListOf<String>()
        val ids = mutableListOf<String>()
        vlanText.split("\n").forEach { raw ->
            val line = raw.trim()
            if (line.isEmpty()) return@forEach
            val id = line.split(",").firstOrNull()?.trim() ?: return@forEach
            if (id.isEmpty()) return@forEach
            val num = id.toIntOrNull()
            if (num == null || num !in 1..4094) list.add(str.t("plan.badVlan") + "：" + id)
            if (ids.contains(id)) list.add(str.t("plan.dupVlan") + "：" + id)
            ids.add(id)
        }
        val ports = mutableListOf<String>()
        portText.split("\n").forEach { raw ->
            val line = raw.trim()
            if (line.isEmpty()) return@forEach
            val cells = line.split(",").map { it.trim() }
            val port = cells.getOrNull(0) ?: return@forEach
            if (port.isEmpty()) return@forEach
            if (ports.contains(port)) list.add(str.t("plan.dupPort") + "：" + port)
            ports.add(port)
            val mode = cells.getOrNull(1) ?: "access"
            if (mode != "access" && mode != "trunk") list.add(str.t("plan.badMode") + "：" + port)
            val pvid = cells.getOrNull(2) ?: ""
            if (pvid.isNotEmpty() && ids.isNotEmpty() && !ids.contains(pvid)) {
                list.add(str.t("plan.pvidMissing") + "：" + port + " vlan " + pvid)
            }
            val allowed = cells.getOrNull(4) ?: ""
            if (allowed.isNotEmpty() && ids.isNotEmpty()) {
                allowed.split(" ").forEach { v ->
                    val token = v.trim()
                    if (token.isNotEmpty() && token.toIntOrNull() != null && !ids.contains(token)) {
                        list.add(str.t("plan.allowedMissing") + "：" + port + " vlan " + token)
                    }
                }
            }
        }
        return list
    }

    fun buildConfig(): String {
        val commands = mutableListOf("system-view")
        vlanText.split("\n").forEach { raw ->
            val line = raw.trim()
            if (line.isEmpty()) return@forEach
            val cells = line.split(",").map { it.trim() }
            val id = cells.getOrNull(0) ?: return@forEach
            if (id.isEmpty()) return@forEach
            commands.add("vlan $id")
            if (cells.size > 1 && cells[1].isNotEmpty()) commands.add("name ${cells[1]}")
            commands.add("quit")
        }
        portText.split("\n").forEach { raw ->
            val line = raw.trim()
            if (line.isEmpty()) return@forEach
            val cells = line.split(",").map { it.trim() }
            val port = cells.getOrNull(0) ?: return@forEach
            if (port.isEmpty()) return@forEach
            val mode = cells.getOrNull(1) ?: "access"
            val pvid = cells.getOrNull(2) ?: ""
            val desc = cells.getOrNull(3) ?: ""
            val allowed = cells.getOrNull(4) ?: ""
            commands.add("interface $port")
            if (mode == "trunk") {
                commands.add("port link-type trunk")
                if (pvid.isNotEmpty()) commands.add("port trunk pvid vlan $pvid")
                if (allowed.isNotEmpty()) commands.add("port trunk allow-pass vlan $allowed")
            } else {
                commands.add("port link-type access")
                if (pvid.isNotEmpty()) commands.add("port default vlan $pvid")
            }
            if (desc.isNotEmpty()) commands.add("description $desc")
            commands.add("quit")
        }
        commands.add("return")
        commands.add("save")
        return commands.joinToString("\n")
    }

    fun generate() {
        issues = validate()
        if (issues.isNotEmpty()) {
            preview = ""
            showToast(context, str.t("plan.fixIssues"))
            return
        }
        preview = buildConfig()
    }

    fun saveTemplate() {
        if (preview.isEmpty()) generate()
        if (preview.isEmpty()) return
        saving = true
        scope.launch {
            try {
                vm.repo.addTemplate(templateName.trim().ifEmpty { "PLAN_IMPORT" }, preview, "", "", "plan")
                showToast(context, str.t("tpl.saved"))
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
            saving = false
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(str = str, title = str.t("plan.title"), subtitle = str.t("plan.subtitle"),
            onBack = onBack)
        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            CardBox(spacing = 8.dp) {
                Text(str.t("plan.hint"), fontSize = 10.sp, color = AppColors.TextFaint)
                OutlinedTextField(
                    value = vlanText, onValueChange = { vlanText = it },
                    label = { Text(str.t("plan.vlanPlan")) },
                    modifier = Modifier.fillMaxWidth().height(100.dp),
                    textStyle = TextStyle(fontSize = 10.sp, fontFamily = FontFamily.Monospace,
                        color = AppColors.Text)
                )
                OutlinedTextField(
                    value = portText, onValueChange = { portText = it },
                    label = { Text(str.t("plan.portPlan")) },
                    modifier = Modifier.fillMaxWidth().height(120.dp),
                    textStyle = TextStyle(fontSize = 10.sp, fontFamily = FontFamily.Monospace,
                        color = AppColors.Text)
                )
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    ActionButton(text = str.t("plan.generate"), onClick = { generate() },
                        tone = ButtonTone.Accent)
                    ActionButton(text = str.t("plan.saveTemplate"), onClick = { saveTemplate() },
                        tone = ButtonTone.Ghost, enabled = !saving)
                }
                Field(str = str, label = str.t("tpl.name"), value = templateName,
                    onValueChange = { templateName = it }, placeholder = "PLAN_IMPORT")
            }

            if (issues.isNotEmpty()) {
                CardBox(spacing = 4.dp) {
                    issues.forEach { issue ->
                        Text("• $issue", fontSize = 10.sp, color = AppColors.Danger)
                    }
                }
            }

            if (preview.isNotEmpty()) {
                CardBox(spacing = 4.dp) {
                    Text(str.t("plan.preview"), fontSize = 12.sp, color = AppColors.TextSub)
                    Text(preview, fontSize = 10.sp, fontFamily = FontFamily.Monospace,
                        color = AppColors.TextSub,
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(AppColors.TerminalBg)
                            .padding(10.dp))
                }
            }
        }
    }
}
