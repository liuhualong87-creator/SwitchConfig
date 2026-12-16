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
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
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
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.DeviceEntity
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.SiteEntity
import com.switchconfig.android.Strings
import kotlinx.coroutines.launch

@Composable
fun ProjectsScreen(
    vm: MainViewModel,
    str: Strings,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val projects by vm.repo.projects.collectAsState(initial = emptyList())
    val allSites by vm.repo.sites.collectAsState(initial = emptyList())
    val devices by vm.repo.devices.collectAsState(initial = emptyList())

    var tab by rememberSaveable { mutableStateOf("projects") }
    var selectedProjectId by rememberSaveable { mutableStateOf(0L) }
    var selectedSiteId by rememberSaveable { mutableStateOf(0L) }
    var showProjectForm by rememberSaveable { mutableStateOf(false) }
    var showSiteForm by rememberSaveable { mutableStateOf(false) }
    var showDeviceForm by rememberSaveable { mutableStateOf(false) }

    var projectName by rememberSaveable { mutableStateOf("") }
    var projectCountry by rememberSaveable { mutableStateOf("") }
    var projectRemark by rememberSaveable { mutableStateOf("") }
    var siteName by rememberSaveable { mutableStateOf("") }
    var siteLocation by rememberSaveable { mutableStateOf("") }

    var deviceName by rememberSaveable { mutableStateOf("") }
    var deviceBtName by rememberSaveable { mutableStateOf("") }
    var deviceManufacturer by rememberSaveable { mutableStateOf("") }
    var deviceSerial by rememberSaveable { mutableStateOf("") }
    var deviceMgmtIp by rememberSaveable { mutableStateOf("") }
    var deviceVlan by rememberSaveable { mutableStateOf("10") }
    var deviceRemark by rememberSaveable { mutableStateOf("") }

    var bindTarget by remember { mutableStateOf<DeviceEntity?>(null) }
    var showDelete by remember { mutableStateOf(false) }
    var deleteKind by remember { mutableStateOf("") }
    var deleteId by remember { mutableStateOf(0L) }
    var deleteMessage by remember { mutableStateOf("") }

    val projectSites = allSites.filter { it.projectId == selectedProjectId }

    fun projectNameOf(projectId: Long): String {
        return projects.firstOrNull { it.id == projectId }?.name ?: str.t("common.none")
    }

    fun siteNameOf(siteId: Long): String {
        return allSites.firstOrNull { it.id == siteId }?.name ?: str.t("common.none")
    }

    fun siteLabel(site: SiteEntity): String {
        return projectNameOf(site.projectId) + " / " + site.name
    }

    fun addProject() {
        val name = projectName.trim()
        if (name.isEmpty()) {
            showToast(context, str.t("dev.required"))
            return
        }
        scope.launch {
            try {
                val id = vm.repo.addProject(name, projectCountry.trim(), projectRemark.trim())
                selectedProjectId = id
                projectName = ""
                projectCountry = ""
                projectRemark = ""
                showProjectForm = false
                showToast(context, str.t("dev.added"))
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
        }
    }

    fun addSite() {
        if (selectedProjectId <= 0) {
            showToast(context, str.t("dev.selectProject"))
            return
        }
        val name = siteName.trim()
        if (name.isEmpty()) {
            showToast(context, str.t("dev.required"))
            return
        }
        scope.launch {
            try {
                val id = vm.repo.addSite(selectedProjectId, name, siteLocation.trim())
                selectedSiteId = id
                siteName = ""
                siteLocation = ""
                showSiteForm = false
                showToast(context, str.t("dev.added"))
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
        }
    }

    fun addDevice() {
        if (selectedSiteId <= 0) {
            showToast(context, str.t("dev.selectSite"))
            return
        }
        val name = deviceName.trim()
        if (name.isEmpty()) {
            showToast(context, str.t("dev.required"))
            return
        }
        val entity = DeviceEntity(
            siteId = selectedSiteId,
            name = name,
            bluetoothName = deviceBtName.trim(),
            bluetoothManufacturerData = deviceManufacturer.trim(),
            serialNo = deviceSerial.trim(),
            managementIp = deviceMgmtIp.trim(),
            vlanId = deviceVlan.trim().toIntOrNull() ?: 0,
            remark = deviceRemark.trim()
        )
        scope.launch {
            try {
                vm.repo.addDevice(entity)
                deviceName = ""
                deviceBtName = ""
                deviceManufacturer = ""
                deviceSerial = ""
                deviceMgmtIp = ""
                deviceRemark = ""
                showDeviceForm = false
                showToast(context, str.t("dev.added"))
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
        }
    }

    fun askDelete(kind: String, id: Long, name: String) {
        deleteKind = kind
        deleteId = id
        deleteMessage = str.t("dev.deleteWarn") + "\n" +
            str.t("dev.cascadeWarn") + "\n" + name
        showDelete = true
    }

    fun performDelete() {
        val kind = deleteKind
        val id = deleteId
        showDelete = false
        if (id <= 0) return
        scope.launch {
            try {
                when (kind) {
                    "project" -> {
                        vm.repo.deleteProject(id)
                        if (selectedProjectId == id) {
                            selectedProjectId = 0
                            selectedSiteId = 0
                        }
                    }
                    "site" -> {
                        vm.repo.deleteSite(id)
                        if (selectedSiteId == id) selectedSiteId = 0
                    }
                    else -> vm.repo.deleteDevice(id)
                }
                showToast(context, str.t("dev.deleted"))
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            str = str,
            title = str.t("dev.title"),
            subtitle = str.t("dev.subtitle"),
            onBack = onBack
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
                text = str.t("dev.projects"),
                fontSize = 12.sp,
                fontWeight = if (tab == "projects") FontWeight.Bold else FontWeight.Normal,
                color = if (tab == "projects") AppColors.AccentInk else AppColors.TextSub,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(9.dp))
                    .background(if (tab == "projects") AppColors.Accent else AppColors.CardAlt)
                    .clickable { tab = "projects" }
                    .padding(vertical = 9.dp)
            )
            Text(
                text = str.t("dev.devices"),
                fontSize = 12.sp,
                fontWeight = if (tab == "devices") FontWeight.Bold else FontWeight.Normal,
                color = if (tab == "devices") AppColors.AccentInk else AppColors.TextSub,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(9.dp))
                    .background(if (tab == "devices") AppColors.Accent else AppColors.CardAlt)
                    .clickable { tab = "devices" }
                    .padding(vertical = 9.dp)
            )
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 9.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            if (tab == "projects") {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = str.t("dev.projects"),
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        color = AppColors.Text
                    )
                    Spacer(Modifier.weight(1f))
                    ActionButton(
                        text = if (showProjectForm) {
                            str.t("common.close")
                        } else {
                            str.t("dev.newProject")
                        },
                        onClick = { showProjectForm = !showProjectForm },
                        compact = true,
                        tone = ButtonTone.Ghost
                    )
                }

                if (showProjectForm) {
                    CardBox {
                        Field(
                            str = str,
                            label = str.t("dev.projectName"),
                            value = projectName,
                            onValueChange = { projectName = it },
                            placeholder = "Togo University",
                            required = true
                        )
                        Field(
                            str = str,
                            label = str.t("dev.country"),
                            value = projectCountry,
                            onValueChange = { projectCountry = it },
                            placeholder = "Togo / Ethiopia"
                        )
                        Field(
                            str = str,
                            label = str.t("common.note"),
                            value = projectRemark,
                            onValueChange = { projectRemark = it }
                        )
                        ActionButton(
                            text = str.t("common.add"),
                            onClick = { addProject() },
                            tone = ButtonTone.Primary,
                            enabled = projectName.trim().isNotEmpty()
                        )
                    }
                }

                if (projects.isEmpty()) {
                    CardBox {
                        EmptyState(text = str.t("dev.noProjects"), glyph = "□")
                    }
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        projects.forEach { project ->
                            val selected = project.id == selectedProjectId
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(if (selected) AppColors.OkBg else AppColors.Card)
                                    .border(
                                        1.dp,
                                        if (selected) AppColors.Accent else AppColors.Border,
                                        RoundedCornerShape(12.dp)
                                    )
                                    .clickable {
                                        selectedProjectId = project.id
                                        selectedSiteId = 0
                                    }
                                    .padding(11.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(38.dp)
                                        .clip(RoundedCornerShape(11.dp))
                                        .background(if (selected) AppColors.Accent else AppColors.InfoBg),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = "PRJ",
                                        fontSize = 9.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (selected) AppColors.AccentInk else AppColors.Cyan
                                    )
                                }
                                Spacer(Modifier.width(9.dp))
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = project.name,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = AppColors.Text,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = (project.country.ifBlank { str.t("common.none") }) +
                                            (if (project.remark.isNotBlank()) {
                                                " · " + project.remark
                                            } else {
                                                ""
                                            }),
                                        fontSize = 9.sp,
                                        color = AppColors.TextFaint,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                Text(
                                    text = "✕",
                                    fontSize = 12.sp,
                                    color = AppColors.Danger,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(6.dp))
                                        .background(AppColors.DangerBg)
                                        .clickable {
                                            askDelete("project", project.id, project.name)
                                        }
                                        .padding(horizontal = 7.dp, vertical = 3.dp)
                                )
                            }
                        }
                    }
                }

                if (selectedProjectId > 0) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = str.t("dev.sites"),
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold,
                            color = AppColors.Text
                        )
                        Spacer(Modifier.weight(1f))
                        ActionButton(
                            text = if (showSiteForm) {
                                str.t("common.close")
                            } else {
                                str.t("dev.newSite")
                            },
                            onClick = { showSiteForm = !showSiteForm },
                            compact = true,
                            tone = ButtonTone.Ghost
                        )
                    }
                    if (showSiteForm) {
                        CardBox {
                            Field(
                                str = str,
                                label = str.t("dev.siteName"),
                                value = siteName,
                                onValueChange = { siteName = it },
                                placeholder = "DC-1 / 2F",
                                required = true
                            )
                            Field(
                                str = str,
                                label = str.t("dev.location"),
                                value = siteLocation,
                                onValueChange = { siteLocation = it }
                            )
                            ActionButton(
                                text = str.t("common.add"),
                                onClick = { addSite() },
                                tone = ButtonTone.Primary,
                                enabled = siteName.trim().isNotEmpty()
                            )
                        }
                    }
                    if (projectSites.isEmpty()) {
                        CardBox {
                            EmptyState(text = str.t("dev.noSites"), glyph = "△")
                        }
                    } else {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            projectSites.forEach { site ->
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(AppColors.CardAlt)
                                        .border(1.dp, AppColors.Border, RoundedCornerShape(12.dp))
                                        .padding(11.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = site.name,
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Medium,
                                            color = AppColors.Text
                                        )
                                        Text(
                                            text = site.location.ifBlank { str.t("common.none") },
                                            fontSize = 9.sp,
                                            color = AppColors.TextFaint
                                        )
                                    }
                                    Text(
                                        text = "DEV",
                                        fontSize = 9.sp,
                                        color = AppColors.Accent,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(5.dp))
                                            .background(AppColors.OkBg)
                                            .clickable {
                                                selectedSiteId = site.id
                                                tab = "devices"
                                                showDeviceForm = true
                                            }
                                            .padding(horizontal = 6.dp, vertical = 3.dp)
                                    )
                                    Spacer(Modifier.width(5.dp))
                                    Text(
                                        text = "✕",
                                        fontSize = 11.sp,
                                        color = AppColors.Danger,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(5.dp))
                                            .background(AppColors.DangerBg)
                                            .clickable {
                                                askDelete("site", site.id, site.name)
                                            }
                                            .padding(horizontal = 6.dp, vertical = 3.dp)
                                    )
                                }
                            }
                        }
                    }
                }

                Text(
                    text = str.t("dev.tip"),
                    fontSize = 9.sp,
                    lineHeight = 14.sp,
                    color = AppColors.TextFaint
                )
            } else {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = str.t("dev.devices"),
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        color = AppColors.Text
                    )
                    Spacer(Modifier.weight(1f))
                    ActionButton(
                        text = if (showDeviceForm) {
                            str.t("common.close")
                        } else {
                            str.t("dev.newDevice")
                        },
                        onClick = { showDeviceForm = !showDeviceForm },
                        compact = true,
                        tone = ButtonTone.Ghost
                    )
                }

                if (showDeviceForm) {
                    CardBox {
                        Text(
                            text = str.t("dev.selectSite"),
                            fontSize = 11.sp,
                            color = AppColors.TextSub
                        )
                        if (allSites.isEmpty()) {
                            Text(
                                text = str.t("dev.noSites"),
                                fontSize = 10.sp,
                                color = AppColors.TextFaint
                            )
                        } else {
                            ChipRow {
                                allSites.forEach { site ->
                                    ChipButton(
                                        text = site.name,
                                        selected = site.id == selectedSiteId,
                                        onClick = { selectedSiteId = site.id }
                                    )
                                }
                            }
                        }
                        Field(
                            str = str,
                            label = str.t("dev.deviceName"),
                            value = deviceName,
                            onValueChange = { deviceName = it },
                            placeholder = "SW-ACC-01",
                            required = true
                        )
                        Field(
                            str = str,
                            label = str.t("dev.bluetoothName"),
                            value = deviceBtName,
                            onValueChange = { deviceBtName = it },
                            placeholder = "SC-BCL21-<SN>"
                        )
                        Field(
                            str = str,
                            label = str.t("dev.manufacturerData"),
                            value = deviceManufacturer,
                            onValueChange = { deviceManufacturer = it },
                            placeholder = str.t("common.optional")
                        )
                        Field(
                            str = str,
                            label = str.t("dev.serialNo"),
                            value = deviceSerial,
                            onValueChange = { deviceSerial = it },
                            placeholder = "210235..."
                        )
                        Field(
                            str = str,
                            label = str.t("dev.mgmtIp"),
                            value = deviceMgmtIp,
                            onValueChange = { deviceMgmtIp = it },
                            placeholder = "192.168.10.2"
                        )
                        Field(
                            str = str,
                            label = str.t("dev.mgmtVlan"),
                            value = deviceVlan,
                            onValueChange = { deviceVlan = it },
                            placeholder = "10",
                            numeric = true
                        )
                        Field(
                            str = str,
                            label = str.t("common.note"),
                            value = deviceRemark,
                            onValueChange = { deviceRemark = it },
                            placeholder = str.t("dev.bindHint")
                        )
                        ActionButton(
                            text = str.t("common.add"),
                            onClick = { addDevice() },
                            tone = ButtonTone.Primary,
                            enabled = deviceName.trim().isNotEmpty() && selectedSiteId > 0
                        )
                    }
                }

                if (devices.isEmpty()) {
                    CardBox {
                        EmptyState(text = str.t("dev.noDevices"), glyph = "▣")
                    }
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        devices.forEach { device ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(AppColors.Card)
                                    .border(1.dp, AppColors.Border, RoundedCornerShape(12.dp))
                                    .padding(11.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(38.dp)
                                        .clip(RoundedCornerShape(11.dp))
                                        .background(AppColors.OkBg),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = "SW",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = AppColors.Accent
                                    )
                                }
                                Spacer(Modifier.width(9.dp))
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = device.name,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = AppColors.Text,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = projectNameOf(
                                            allSites.firstOrNull { it.id == device.siteId }?.projectId
                                                ?: 0L
                                        ) + " / " + siteNameOf(device.siteId) +
                                            (if (device.managementIp.isNotBlank()) {
                                                " · " + device.managementIp
                                            } else {
                                                ""
                                            }),
                                        fontSize = 9.sp,
                                        color = AppColors.TextFaint,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = device.bluetoothName.ifBlank { str.t("ble.unbound") },
                                        fontSize = 9.sp,
                                        color = if (device.bluetoothName.isNotBlank()) {
                                            AppColors.Cyan
                                        } else {
                                            AppColors.TextFaint
                                        },
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                Column(horizontalAlignment = Alignment.End) {
                                    Text(
                                        text = str.t("dev.bindAction"),
                                        fontSize = 8.sp,
                                        color = AppColors.Accent,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(5.dp))
                                            .background(AppColors.OkBg)
                                            .clickable { bindTarget = device }
                                            .padding(horizontal = 6.dp, vertical = 3.dp)
                                    )
                                    Spacer(Modifier.height(4.dp))
                                    Text(
                                        text = "✕",
                                        fontSize = 11.sp,
                                        color = AppColors.Danger,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(5.dp))
                                            .background(AppColors.DangerBg)
                                            .clickable {
                                                askDelete("device", device.id, device.name)
                                            }
                                            .padding(horizontal = 6.dp, vertical = 3.dp)
                                    )
                                }
                            }
                        }
                    }
                }

                CardBox {
                    Text(
                        text = str.t("dev.bindHint"),
                        fontSize = 10.sp,
                        lineHeight = 16.sp,
                        color = AppColors.TextSub
                    )
                    Text(
                        text = str.t("ble.guide"),
                        fontSize = 9.sp,
                        lineHeight = 14.sp,
                        color = AppColors.TextFaint
                    )
                }
            }
        }
    }

    if (showDelete) {
        ConfirmDialog(
            str = str,
            title = str.t("common.delete"),
            message = deleteMessage,
            confirmText = str.t("common.delete"),
            requireNote = false,
            onConfirm = { performDelete() },
            onDismiss = { showDelete = false }
        )
    }

    val target = bindTarget
    if (target != null) {
        ScanSheet(
            vm = vm,
            str = str,
            bindTarget = target,
            onDismiss = { bindTarget = null },
            onConnected = { bindTarget = null }
        )
    }
}

