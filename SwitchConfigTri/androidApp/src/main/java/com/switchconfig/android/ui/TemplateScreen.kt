package com.switchconfig.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import com.switchconfig.android.TemplateEntity
import com.switchconfig.core.DiffLine
import com.switchconfig.core.Templates
import com.switchconfig.core.Vrp
import kotlinx.coroutines.launch

private const val DEFAULT_CUSTOM_TEMPLATE = "system-view\nvlan {{vlan_id}}\nname {{vlan_name}}\nquit\nreturn\nsave"

@Composable
fun TemplateScreen(
    vm: MainViewModel,
    str: Strings,
    onOpenTerminal: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings by vm.settings.collectAsState()
    val connected by vm.connected.collectAsState()
    val authPrompt by vm.authPrompt.collectAsState()
    val verify by vm.verifyUi.collectAsState()
    val verifying by vm.verifyLoading.collectAsState()
    val templates by vm.repo.templates.collectAsState(initial = emptyList())
    val detected by vm.detectedModel.collectAsState()

    var tab by rememberSaveable { mutableStateOf("builtin") }
    var builtinId by rememberSaveable { mutableStateOf("switch") }
    var modelId by rememberSaveable { mutableStateOf("s5700") }
    var selectedId by rememberSaveable { mutableStateOf(0L) }
    var editName by rememberSaveable { mutableStateOf("") }
    var editContent by rememberSaveable { mutableStateOf("") }
    var showDeleteConfirm by remember { mutableStateOf(false) }
    var showRunConfirm by remember { mutableStateOf(false) }
    var showDiff by remember { mutableStateOf(false) }
    var diffLoading by remember { mutableStateOf(false) }
    var diffLines by remember { mutableStateOf<List<DiffLine>>(emptyList()) }
    var showResume by remember { mutableStateOf(false) }
    var resumeIndex by remember { mutableIntStateOf(0) }
    var pendingStepMode by remember { mutableStateOf(false) }
    var pendingCommands by remember { mutableStateOf<List<String>>(emptyList()) }
    var pendingName by remember { mutableStateOf("") }
    var pendingVlan by remember { mutableStateOf(0) }
    var pendingAcl by remember { mutableStateOf(0) }
    var pendingPreview by remember { mutableStateOf("") }

    val builtinValues = remember { mutableStateMapOf<String, String>() }
    val customValues = remember { mutableStateMapOf<String, String>() }
    val builtin = remember(builtinId) { Templates.getBuiltinTemplate(builtinId) }
    val model = remember(modelId) { Templates.getDeviceModel(modelId) }

    fun resetBuiltinValues() {
        builtinValues.clear()
        builtin.variables.forEach { def -> builtinValues[def.key] = def.defaultValue }
        Templates.applyModelDefaults(builtinValues, modelId)
    }

    LaunchedEffect(Unit) {
        resetBuiltinValues()
    }

    LaunchedEffect(detected?.id) {
        val item = detected ?: return@LaunchedEffect
        if (item.id != modelId) {
            modelId = item.id
            builtinId = item.family
            builtinValues.clear()
            Templates.getBuiltinTemplate(item.family).variables.forEach { def ->
                builtinValues[def.key] = def.defaultValue
            }
            Templates.applyModelDefaults(builtinValues, item.id)
        }
    }

    LaunchedEffect(tab, editContent, selectedId) {
        if (tab == "custom") {
            val names = Templates.extractVariables(editContent)
            val valid = names.toSet()
            val stale = customValues.keys.filter { it !in valid }
            stale.forEach { customValues.remove(it) }
            names.forEach { key ->
                if (!customValues.containsKey(key)) customValues[key] = ""
            }
        }
    }

    val content = if (tab == "builtin") builtin.content else editContent
    val values = if (tab == "builtin") builtinValues else customValues
    val rendered = Templates.render(content, values)
    val preview = Vrp.maskSecrets(rendered.text)
    val missingText = rendered.missing.joinToString(", ")
    val steps = Templates.buildSteps(
        rendered.text,
        settings.fastTimeout,
        settings.displayTimeout,
        settings.keygenTimeout,
        settings.saveTimeout
    )
    val expectCount = steps.count { it.expects.isNotEmpty() }
    val commandLabel = if (steps.isNotEmpty()) {
        steps.size.toString() + " " + str.t("config.commands")
    } else {
        ""
    }
    val expectLabel = if (expectCount > 0) {
        str.tf("tpl.expectCount", expectCount.toString())
    } else {
        ""
    }

    val definitions = if (tab == "builtin") {
        builtin.variables
    } else {
        Templates.extractVariables(content).map { key ->
            com.switchconfig.core.VariableDef(key, key, "", "")
        }
    }

    fun selectBuiltin(id: String) {
        tab = "builtin"
        selectedId = 0
        builtinId = id
        if (Templates.getDeviceModel(modelId).family != id) {
            modelId = Templates.DEVICE_MODELS.firstOrNull { it.family == id }?.id ?: modelId
        }
        val next = Templates.getBuiltinTemplate(builtinId)
        builtinValues.clear()
        next.variables.forEach { def -> builtinValues[def.key] = def.defaultValue }
        Templates.applyModelDefaults(builtinValues, modelId)
        vm.clearVerify()
    }

    fun selectModel(id: String) {
        modelId = id
        val nextModel = Templates.getDeviceModel(id)
        if (nextModel.family != builtinId) {
            selectBuiltin(nextModel.family)
        } else {
            Templates.applyModelDefaults(builtinValues, id)
        }
        vm.clearVerify()
    }

    fun selectBuiltinTab() {
        selectBuiltin(builtinId)
    }

    fun selectCustomTab() {
        tab = "custom"
        vm.clearVerify()
    }

    fun selectCustom(template: TemplateEntity) {
        tab = "custom"
        selectedId = template.id
        editName = template.name
        editContent = template.content
        customValues.clear()
        Templates.extractVariables(template.content).forEach { key ->
            customValues[key] = ""
        }
        vm.clearVerify()
    }

    fun newTemplate() {
        tab = "custom"
        selectedId = 0
        editName = ""
        editContent = DEFAULT_CUSTOM_TEMPLATE
        customValues.clear()
        Templates.extractVariables(DEFAULT_CUSTOM_TEMPLATE).forEach { key ->
            customValues[key] = ""
        }
        vm.clearVerify()
    }

    fun duplicateBuiltin() {
        tab = "custom"
        selectedId = 0
        editName = str.t(builtin.nameKey) + " · " + str.t("tpl.duplicate")
        editContent = builtin.content
        customValues.clear()
        builtin.variables.forEach { def -> customValues[def.key] = def.defaultValue }
        Templates.applyModelDefaults(customValues, modelId)
        vm.clearVerify()
    }

    fun setVar(key: String, value: String) {
        if (tab == "builtin") {
            builtinValues[key] = value
            if (key == "mgmt_vlan" && builtinValues.containsKey("ssh_source")) {
                val source = Templates.getDeviceModel(modelId).sshSource.replace("{{mgmt_vlan}}", value.trim())
                if (source.isNotEmpty()) builtinValues["ssh_source"] = source
            }
        } else {
            customValues[key] = value
        }
    }

    fun saveTemplate() {
        val name = editName.trim()
        val body = editContent.trim()
        if (name.isEmpty()) {
            showToast(context, str.t("tpl.nameRequired"))
            return
        }
        if (body.isEmpty()) {
            showToast(context, str.t("tpl.contentRequired"))
            return
        }
        val variables = Templates.extractVariables(body).joinToString(",")
        val stepsText = Templates.buildSteps(
            body,
            settings.fastTimeout,
            settings.displayTimeout,
            settings.keygenTimeout
        ).size.toString()
        scope.launch {
            try {
                if (selectedId > 0) {
                    vm.repo.updateTemplate(
                        selectedId,
                        name,
                        body,
                        variables,
                        stepsText,
                        "custom"
                    )
                } else {
                    val id = vm.repo.addTemplate(name, body, variables, stepsText, "custom")
                    selectedId = id
                }
                showToast(context, str.t("tpl.saved"))
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
        }
    }

    fun deleteTemplate() {
        val id = selectedId
        if (id <= 0) return
        scope.launch {
            try {
                vm.repo.deleteTemplate(id)
                selectedId = 0
                editName = ""
                editContent = ""
                customValues.clear()
                showToast(context, str.t("common.success"))
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
        }
    }

    fun openRun(stepMode: Boolean) {
        if (!connected) {
            showToast(context, str.t("common.connectFirst"))
            return
        }
        if (authPrompt.isNotEmpty()) {
            showToast(context, str.t("err.loginRequired"))
            return
        }
        if (steps.isEmpty()) {
            showToast(context, str.t("config.noCommands"))
            return
        }
        if (rendered.missing.isNotEmpty()) {
            showToast(context, str.t("tpl.missingVar") + "：" + missingText)
            return
        }
        val commands = steps.map { it.command }
        val blocked = vm.firstBlocked(commands)
        if (blocked != null) {
            showToast(
                context,
                if (!settings.expertMode) {
                    str.t("common.expertModeRequired")
                } else {
                    str.t("common.blockedByWhitelist")
                }
            )
            return
        }
        pendingCommands = commands
        pendingStepMode = stepMode
        pendingName = if (tab == "builtin") {
            str.t(builtin.nameKey)
        } else {
            editName.ifBlank { str.t("tpl.custom") }
        }
        pendingVlan = values["mgmt_vlan"]?.trim()?.toIntOrNull() ?: 0
        pendingAcl = values["acl_number"]?.trim()?.toIntOrNull() ?: 0
        var message = preview
        if (message.length > 1000) message = message.take(1000) + "\n…"
        pendingPreview = str.t("tpl.runConfirm") + "\n\n" + message
        if (settings.diffBeforeDeploy) {
            showDiff = true
            diffLoading = true
            diffLines = emptyList()
            scope.launch {
                val result = vm.runTerminal("display current-configuration")
                if (!result.success) {
                    diffLoading = false
                    showDiff = false
                    showToast(context, str.t("diff.readFailed"))
                    showRunConfirm = true
                    return@launch
                }
                val current = Vrp.cleanConfigOutput(result.output, "display current-configuration")
                diffLines = Vrp.buildPlannedDiff(current, preview)
                diffLoading = false
            }
        } else {
            showRunConfirm = true
        }
    }

    fun proceedAfterDiff() {
        showDiff = false
        val index = vm.checkpointIndex(pendingCommands)
        if (index > 0 && index < pendingCommands.size) {
            resumeIndex = index
            showResume = true
        } else {
            showRunConfirm = true
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("tpl.title"),
            subtitle = str.t("tpl.subtitle"),
            connected = connected
        )

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(AppColors.CardAlt)
                .border(1.dp, AppColors.Border, RoundedCornerShape(12.dp))
                .padding(4.dp)
        ) {
            Text(
                text = str.t("tpl.builtin"),
                fontSize = 12.sp,
                fontWeight = if (tab == "builtin") FontWeight.Bold else FontWeight.Normal,
                color = if (tab == "builtin") AppColors.BgDeep else AppColors.TextSub,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(9.dp))
                    .background(if (tab == "builtin") AppColors.Accent else AppColors.CardAlt)
                    .clickable { selectBuiltinTab() }
                    .padding(vertical = 9.dp)
            )
            Text(
                text = str.t("tpl.custom"),
                fontSize = 12.sp,
                fontWeight = if (tab == "custom") FontWeight.Bold else FontWeight.Normal,
                color = if (tab == "custom") AppColors.BgDeep else AppColors.TextSub,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(9.dp))
                    .background(if (tab == "custom") AppColors.Accent else AppColors.CardAlt)
                    .clickable { selectCustomTab() }
                    .padding(vertical = 9.dp)
            )
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            if (authPrompt.isNotEmpty()) {
                CardBox(spacing = 8.dp) {
                    Text(
                        text = str.t("term.loginTitle") + " · " + str.t("term.pendingAuth"),
                        fontSize = 12.sp,
                        color = AppColors.Warn
                    )
                    ActionButton(
                        text = str.t("term.submit"),
                        onClick = onOpenTerminal,
                        compact = true,
                        tone = ButtonTone.Warn
                    )
                }
            }

            if (tab == "builtin") {
                CardBox(spacing = 8.dp) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = str.t("tpl.model"),
                            fontSize = 12.sp,
                            color = AppColors.TextSub
                        )
                        Spacer(Modifier.weight(1f))
                        StatusPill(text = model.dialect, tone = PillTone.Info)
                    }
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Templates.DEVICE_MODELS.forEach { item ->
                            val selected = item.id == modelId
                            Text(
                                text = item.label,
                                fontSize = 10.sp,
                                color = if (selected) AppColors.BgDeep else AppColors.TextSub,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(20.dp))
                                    .background(if (selected) AppColors.Accent else AppColors.CardAlt)
                                    .border(1.dp, if (selected) AppColors.Accent else AppColors.Border, RoundedCornerShape(20.dp))
                                    .clickable { selectModel(item.id) }
                                    .padding(horizontal = 10.dp, vertical = 7.dp)
                            )
                        }
                    }
                    Text(
                        text = str.t("tpl.modelHint"),
                        fontSize = 10.sp,
                        color = AppColors.TextFaint
                    )
                }

                CardBox(spacing = 8.dp) {
                    Templates.BUILTIN_TEMPLATES.forEach { item ->
                        val selected = item.id == builtinId
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (selected) AppColors.OkBg else AppColors.CardAlt)
                                .border(1.dp, if (selected) AppColors.Accent else AppColors.Border, RoundedCornerShape(10.dp))
                                .clickable { selectBuiltin(item.id) }
                                .padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = str.t(item.nameKey),
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = if (selected) AppColors.Accent else AppColors.Text
                                )
                                Text(
                                    text = str.t(item.descKey),
                                    fontSize = 10.sp,
                                    lineHeight = 15.sp,
                                    color = AppColors.TextFaint,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            if (selected) {
                                Text(text = "✓", fontSize = 13.sp, color = AppColors.Accent)
                            }
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        StatusPill(text = commandLabel, tone = PillTone.Info)
                        if (expectLabel.isNotEmpty()) {
                            StatusPill(text = expectLabel, tone = PillTone.Warn)
                        }
                        Spacer(Modifier.weight(1f))
                        ActionButton(
                            text = str.t("tpl.duplicate"),
                            onClick = { duplicateBuiltin() },
                            compact = true,
                            tone = ButtonTone.Ghost
                        )
                    }
                    Text(
                        text = str.t("tpl.builtinReadonly"),
                        fontSize = 10.sp,
                        color = AppColors.TextFaint
                    )
                }
            } else {
                CardBox {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = str.t("tpl.custom"),
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Medium,
                            color = AppColors.TextSub
                        )
                        Spacer(Modifier.weight(1f))
                        ActionButton(
                            text = str.t("tpl.new"),
                            onClick = { newTemplate() },
                            compact = true,
                            tone = ButtonTone.Ghost
                        )
                    }
                    if (templates.isEmpty()) {
                        EmptyState(text = str.t("tpl.noTemplates"), glyph = "◇")
                    } else {
                        templates.forEach { template ->
                            val selected = template.id == selectedId
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(if (selected) AppColors.OkBg else AppColors.CardAlt)
                                    .border(
                                        1.dp,
                                        if (selected) AppColors.Accent else AppColors.Border,
                                        RoundedCornerShape(12.dp)
                                    )
                                    .clickable { selectCustom(template) }
                                    .padding(11.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = template.name,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = if (selected) AppColors.Accent else AppColors.Text,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = template.variables.ifBlank { str.t("tpl.noVars") },
                                        fontSize = 9.sp,
                                        color = AppColors.TextFaint,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                Text(
                                    text = "›",
                                    fontSize = 18.sp,
                                    color = AppColors.TextFaint
                                )
                            }
                        }
                    }
                }

                if (selectedId > 0 || editContent.isNotEmpty()) {
                    CardBox {
                        Field(
                            str = str,
                            label = str.t("tpl.name"),
                            value = editName,
                            onValueChange = { editName = it },
                            placeholder = str.t("tpl.name"),
                            required = true
                        )
                        AreaField(
                            label = str.t("tpl.rawEditor"),
                            value = editContent,
                            onValueChange = { editContent = it },
                            placeholder = "system-view\nvlan {{vlan_id}}",
                            required = true
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            ActionButton(
                                text = str.t("tpl.saveTemplate"),
                                onClick = { saveTemplate() },
                                modifier = Modifier.weight(1f),
                                tone = ButtonTone.Primary,
                                enabled = editName.trim().isNotEmpty() &&
                                    editContent.trim().isNotEmpty()
                            )
                            if (selectedId > 0) {
                                ActionButton(
                                    text = str.t("tpl.deleteTemplate"),
                                    onClick = { showDeleteConfirm = true },
                                    modifier = Modifier.weight(1f),
                                    tone = ButtonTone.Danger
                                )
                            }
                        }
                    }
                }
            }

            if (content.isNotEmpty()) {
                SectionLabel(text = str.t("tpl.variables"), hint = str.tf("tpl.varsCount", definitions.size.toString()))
                if (definitions.isEmpty()) {
                    Text(
                        text = str.t("tpl.noVars"),
                        fontSize = 11.sp,
                        color = AppColors.TextFaint
                    )
                } else {
                    CardBox {
                        definitions.forEach { definition ->
                            val label = if (tab == "builtin") {
                                str.t(definition.label)
                            } else {
                                definition.key
                            }
                            Field(
                                str = str,
                                label = label,
                                value = values[definition.key] ?: "",
                                onValueChange = { setVar(definition.key, it) },
                                placeholder = definition.example.ifEmpty { definition.key },
                                required = tab == "builtin",
                                password = definition.key.contains("pwd", ignoreCase = true),
                                helper = definition.example
                            )
                        }
                    }
                }

                CommandPreview(
                    str = str,
                    text = preview,
                    title = str.t("tpl.preview"),
                    hint = expectLabel,
                    height = 190
                )

                if (missingText.isNotEmpty()) {
                    InfoBanner(
                        text = str.t("tpl.missingVar") + "：" + missingText,
                        tone = PillTone.Danger
                    )
                }

                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    ActionButton(
                        text = str.t("tpl.executeAll"),
                        onClick = { openRun(false) },
                        modifier = Modifier.weight(1f),
                        tone = ButtonTone.Accent,
                        enabled = connected && authPrompt.isEmpty() &&
                            missingText.isEmpty() && steps.isNotEmpty()
                    )
                    ActionButton(
                        text = str.t("tpl.stepRun"),
                        onClick = { openRun(true) },
                        modifier = Modifier.weight(1f),
                        tone = ButtonTone.Ghost,
                        enabled = connected && authPrompt.isEmpty() &&
                            missingText.isEmpty() && steps.isNotEmpty()
                    )
                }

                if (!connected) {
                    InfoBanner(text = str.t("config.needConnected"), tone = PillTone.Warn)
                }

                if (verify != null || verifying) {
                    VerifyView(
                        str = str,
                        items = verify?.items ?: emptyList(),
                        summaryText = verify?.summaryText ?: "",
                        loading = verifying
                    )
                }
            }
        }
    }

    if (showRunConfirm) {
        ConfirmDialog(
            str = str,
            title = str.t("common.confirmTitle"),
            message = pendingPreview,
            confirmText = if (pendingStepMode) str.t("tpl.stepRun") else str.t("tpl.executeAll"),
            requireNote = false,
            onConfirm = {
                showRunConfirm = false
                val started = vm.startTemplateDeploy(
                    commands = pendingCommands,
                    stepMode = pendingStepMode,
                    templateName = pendingName,
                    verifyVlan = pendingVlan,
                    verifyAcl = pendingAcl
                )
                if (!started) {
                    showToast(context, str.t("err.busy"))
                }
            },
            onDismiss = { showRunConfirm = false },
            danger = false
        )
    }

    if (showDiff) {
        AlertDialog(
            onDismissRequest = { showDiff = false },
            title = { Text(text = str.t("diff.title"), color = AppColors.Text) },
            text = {
                Column(
                    modifier = Modifier
                        .heightIn(max = 360.dp)
                        .verticalScroll(rememberScrollState())
                ) {
                    if (diffLoading) {
                        Text(text = str.t("diff.loading"), fontSize = 12.sp, color = AppColors.Accent)
                    } else if (diffLines.isEmpty()) {
                        Text(text = str.t("diff.empty"), fontSize = 12.sp, color = AppColors.TextFaint)
                    } else {
                        diffLines.filter { it.type != "same" }.forEach { line ->
                            val prefix = if (line.type == "added") "+ " else if (line.type == "removed") "- " else "  "
                            Text(
                                text = prefix + line.text,
                                fontSize = 10.sp,
                                fontFamily = FontFamily.Monospace,
                                color = when (line.type) {
                                    "added" -> AppColors.Ok
                                    "removed" -> AppColors.Danger
                                    else -> AppColors.TextFaint
                                }
                            )
                        }
                    }
                }
            },
            confirmButton = {
                Text(
                    text = str.t("common.confirm"),
                    fontSize = 13.sp,
                    color = if (diffLines.isEmpty() || diffLoading) AppColors.TextFaint else AppColors.Accent,
                    modifier = Modifier
                        .clickable(enabled = diffLines.isNotEmpty() && !diffLoading) { proceedAfterDiff() }
                        .padding(8.dp)
                )
            },
            dismissButton = {
                Text(
                    text = str.t("common.cancel"),
                    fontSize = 13.sp,
                    color = AppColors.TextSub,
                    modifier = Modifier
                        .clickable { showDiff = false }
                        .padding(8.dp)
                )
            },
            containerColor = AppColors.Card
        )
    }

    if (showResume) {
        AlertDialog(
            onDismissRequest = { showResume = false },
            title = { Text(text = str.t("resume.title"), color = AppColors.Text) },
            text = {
                Text(
                    text = str.tf("resume.found", resumeIndex.toString(), pendingCommands.size.toString()),
                    fontSize = 12.sp,
                    color = AppColors.TextSub
                )
            },
            confirmButton = {
                Text(
                    text = str.t("resume.continue"),
                    fontSize = 13.sp,
                    color = AppColors.Accent,
                    modifier = Modifier
                        .clickable {
                            showResume = false
                            val started = vm.startTemplateDeploy(
                                commands = pendingCommands,
                                stepMode = pendingStepMode,
                                templateName = pendingName,
                                verifyVlan = pendingVlan,
                                verifyAcl = pendingAcl,
                                startIndex = resumeIndex
                            )
                            if (!started) showToast(context, str.t("err.busy"))
                        }
                        .padding(8.dp)
                )
            },
            dismissButton = {
                Row {
                    Text(
                        text = str.t("resume.restart"),
                        fontSize = 12.sp,
                        color = AppColors.TextSub,
                        modifier = Modifier
                            .clickable {
                                showResume = false
                                val started = vm.startTemplateDeploy(
                                    commands = pendingCommands,
                                    stepMode = pendingStepMode,
                                    templateName = pendingName,
                                    verifyVlan = pendingVlan,
                                    verifyAcl = pendingAcl,
                                    startIndex = 0
                                )
                                if (!started) showToast(context, str.t("err.busy"))
                            }
                            .padding(8.dp)
                    )
                    Text(
                        text = str.t("resume.abort"),
                        fontSize = 12.sp,
                        color = AppColors.Danger,
                        modifier = Modifier
                            .clickable { showResume = false }
                            .padding(8.dp)
                    )
                }
            },
            containerColor = AppColors.Card
        )
    }

    if (showDeleteConfirm) {
        ConfirmDialog(
            str = str,
            title = str.t("tpl.deleteTemplate"),
            message = str.t("tpl.deleteWarn"),
            confirmText = str.t("common.delete"),
            requireNote = false,
            onConfirm = {
                showDeleteConfirm = false
                deleteTemplate()
            },
            onDismiss = { showDeleteConfirm = false }
        )
    }
}

