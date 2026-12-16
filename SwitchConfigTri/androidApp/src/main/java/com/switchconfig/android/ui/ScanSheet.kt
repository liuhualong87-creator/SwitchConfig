package com.switchconfig.android.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.switchconfig.android.BleNus
import com.switchconfig.android.DeviceEntity
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import kotlinx.coroutines.launch

@Composable
fun ScanSheet(
    vm: MainViewModel,
    str: Strings,
    bindTarget: DeviceEntity?,
    onDismiss: () -> Unit,
    onConnected: () -> Unit,
    onOpenDevices: () -> Unit = {}
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val scanning by vm.scanning.collectAsState()
    val devices by vm.filteredScanResults.collectAsState()
    val allDevices by vm.scanResults.collectAsState()
    val serialOnly by vm.scanSerialOnly.collectAsState()
    val errorKey by vm.scanErrorKey.collectAsState()
    val permissionDenied by vm.permissionDenied.collectAsState()
    val profiles by vm.repo.devices.collectAsState(initial = emptyList())

    var selectedAddress by remember { mutableStateOf("") }
    var selectedProfileId by remember { mutableStateOf(0L) }
    var connecting by remember { mutableStateOf(false) }
    var connectError by remember { mutableStateOf("") }

    val selectedDevice = allDevices.firstOrNull { it.address == selectedAddress }

    LaunchedEffect(profiles, bindTarget) {
        if (bindTarget != null) {
            selectedProfileId = bindTarget.id
        } else if (selectedProfileId == 0L && profiles.isNotEmpty()) {
            selectedProfileId = profiles.first().id
        }
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestMultiplePermissions()
    ) { result ->
        val granted = result.values.all { it }
        if (granted || vm.hasBlePermissions()) {
            vm.startScan()
        } else {
            vm.markPermissionDenied()
        }
    }

    fun beginScan() {
        val missing = vm.missingBlePermissions()
        if (missing.isNotEmpty()) {
            permissionLauncher.launch(missing.toTypedArray())
        } else {
            vm.startScan()
        }
    }

    LaunchedEffect(Unit) {
        beginScan()
    }

    DisposableEffect(Unit) {
        onDispose { vm.stopScan() }
    }

    fun dismiss() {
        vm.stopScan()
        onDismiss()
    }

    fun connect() {
        val device = selectedDevice
        if (device == null) {
            showToast(context, str.t("ble.selectDeviceFirst"))
            return
        }
        if (connecting) return
        connecting = true
        connectError = ""
        scope.launch {
            val error = vm.connectDevice(device)
            connecting = false
            if (error == null) {
                showToast(
                    context,
                    str.t("ble.connectedTo") + " " + device.name.ifBlank { device.address }
                )
                onConnected()
                onDismiss()
            } else {
                connectError = error
                showToast(context, error)
            }
        }
    }

    fun bind() {
        val device = selectedDevice
        if (device == null) {
            showToast(context, str.t("ble.selectDeviceFirst"))
            return
        }
        val target = bindTarget ?: profiles.firstOrNull { it.id == selectedProfileId }
        if (target == null) {
            showToast(context, str.t("ble.selectProfileFirst"))
            return
        }
        scope.launch {
            try {
                vm.repo.updateDeviceBinding(target.id, device.name, device.manufacturerData)
                vm.setActiveDevice(target.id, target.name)
                vm.audit(
                    "bind",
                    listOf(
                        "bind " + target.name + " <= " + device.name + " " +
                            device.manufacturerData
                    ),
                    "success",
                    "BLE binding updated"
                )
                showToast(context, str.t("ble.bindSuccess") + "：" + target.name)
                onDismiss()
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
        }
    }

    Dialog(
        onDismissRequest = { dismiss() },
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            dismissOnClickOutside = false,
            dismissOnBackPress = true
        )
    ) {
        Surface(modifier = Modifier.fillMaxSize(), color = AppColors.Bg) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = str.t("ble.title"),
                            fontSize = 20.sp,
                            fontWeight = FontWeight.Bold,
                            color = AppColors.Text
                        )
                        Text(
                            text = str.t("ble.subtitle"),
                            fontSize = 10.sp,
                            color = AppColors.TextFaint
                        )
                    }
                    ActionButton(
                        text = str.t("common.close"),
                        onClick = { dismiss() },
                        compact = true,
                        tone = ButtonTone.Ghost
                    )
                }

                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    ActionButton(
                        text = if (scanning) str.t("ble.stopScan") else str.t("ble.startScan"),
                        onClick = {
                            if (scanning) {
                                vm.stopScan()
                            } else {
                                beginScan()
                            }
                        },
                        modifier = Modifier.weight(1f),
                        tone = if (scanning) ButtonTone.Ghost else ButtonTone.Primary,
                        enabled = !connecting
                    )
                    ActionButton(
                        text = str.t("ble.refreshList"),
                        onClick = { beginScan() },
                        tone = ButtonTone.Ghost,
                        compact = true,
                        enabled = !connecting
                    )
                }

                Row(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    ChipButton(
                        text = str.t("ble.filterNus"),
                        selected = serialOnly,
                        onClick = { vm.setScanSerialOnly(true) }
                    )
                    ChipButton(
                        text = str.t("ble.showAll"),
                        selected = !serialOnly,
                        onClick = { vm.setScanSerialOnly(false) }
                    )
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = if (scanning) str.t("ble.scanning") else
                            devices.size.toString() + " " + str.t("common.items"),
                        fontSize = 10.sp,
                        color = if (scanning) AppColors.Accent else AppColors.TextFaint
                    )
                }

                val scanError = when (errorKey) {
                    "" -> ""
                    "ble.permissionDenied" -> str.t("ble.permissionDenied")
                    "ble.disabled" -> str.t("ble.disabled") + " · " + str.t("ble.enableHint")
                    "ble.unsupported" -> str.t("ble.unsupported")
                    else -> str.t(errorKey)
                }
                if (scanError.isNotEmpty()) {
                    InfoBanner(text = scanError, tone = PillTone.Warn)
                }
                if (permissionDenied) {
                    InfoBanner(text = str.t("ble.permissionHint"), tone = PillTone.Danger)
                }
                if (connectError.isNotEmpty()) {
                    InfoBanner(text = connectError, tone = PillTone.Danger)
                }

                InfoBanner(text = str.t("ble.guide"), tone = PillTone.Info)

                Box(modifier = Modifier.weight(1f)) {
                    if (devices.isEmpty()) {
                        Column(
                            modifier = Modifier.fillMaxSize(),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Spacer(Modifier.height(24.dp))
                            EmptyState(text = str.t("ble.noDevices"), glyph = "BT")
                        }
                    } else {
                        LazyColumn(
                            modifier = Modifier.fillMaxSize(),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            items(devices, key = { it.address }) { device ->
                                val selected = device.address == selectedAddress
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(
                                            if (selected) AppColors.OkSoft else AppColors.CardAlt
                                        )
                                        .border(
                                            1.dp,
                                            if (selected) AppColors.Accent else AppColors.Border,
                                            RoundedCornerShape(12.dp)
                                        )
                                        .clickable {
                                            selectedAddress = device.address
                                            connectError = ""
                                        }
                                        .padding(11.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .width(40.dp)
                                            .height(40.dp)
                                            .clip(RoundedCornerShape(12.dp))
                                            .background(
                                                if (selected) AppColors.Accent else AppColors.InfoBg
                                            ),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            text = "BT",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (selected) AppColors.AccentInk else AppColors.Cyan
                                        )
                                    }
                                    Spacer(Modifier.width(10.dp))
                                    Column(modifier = Modifier.weight(1f)) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Text(
                                                text = device.name.ifBlank { str.t("common.unknown") },
                                                fontSize = 14.sp,
                                                fontWeight = FontWeight.Medium,
                                                color = AppColors.Text,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                            if (BleNus.isSerialModule(device.name)) {
                                                Spacer(Modifier.width(6.dp))
                                                StatusPill(text = "NUS", tone = PillTone.Info)
                                            }
                                        }
                                        Text(
                                            text = device.address,
                                            fontSize = 9.sp,
                                            color = AppColors.TextFaint,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        if (device.manufacturerData.isNotEmpty()) {
                                            Text(
                                                text = str.t("ble.manufacturer") + ": " +
                                                    device.manufacturerData,
                                                fontSize = 9.sp,
                                                fontFamily = FontFamily.Monospace,
                                                color = AppColors.TextFaint,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                    }
                                    Column(horizontalAlignment = Alignment.End) {
                                        Text(
                                            text = device.rssi.toString() + " dBm",
                                            fontSize = 10.sp,
                                            color = if (device.rssi > -70) AppColors.Ok else AppColors.Warn
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                if (selectedDevice != null) {
                    Text(
                        text = str.t("common.device") + "：" +
                            selectedDevice.name.ifBlank { selectedDevice.address },
                        fontSize = 11.sp,
                        color = AppColors.TextSub,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }

                if (bindTarget == null && profiles.isNotEmpty()) {
                    Text(
                        text = str.t("ble.selectProfile"),
                        fontSize = 10.sp,
                        color = AppColors.TextFaint
                    )
                    ChipRow {
                        profiles.forEach { profile ->
                            ChipButton(
                                text = profile.name,
                                selected = profile.id == selectedProfileId,
                                onClick = { selectedProfileId = profile.id }
                            )
                        }
                    }
                } else if (bindTarget == null) {
                    // 对齐鸿蒙：无设备档案时给出空态与前往设备档案的入口
                    Text(
                        text = str.t("ble.bindingTitle"),
                        fontSize = 10.sp,
                        color = AppColors.TextFaint
                    )
                    EmptyState(text = str.t("dev.noDevices"), glyph = "□")
                    ActionButton(
                        text = str.t("dev.title"),
                        onClick = {
                            onDismiss()
                            onOpenDevices()
                        },
                        modifier = Modifier.fillMaxWidth(),
                        tone = ButtonTone.Ghost
                    )
                }

                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    ActionButton(
                        text = if (connecting) str.t("ble.connecting") else str.t("ble.connectAndOpen"),
                        onClick = { connect() },
                        modifier = Modifier.weight(1f),
                        tone = ButtonTone.Accent,
                        enabled = !connecting && selectedDevice != null
                    )
                    ActionButton(
                        text = if (bindTarget != null) {
                            str.t("ble.bindTo") + " " + bindTarget.name
                        } else {
                            str.t("ble.bindingTitle")
                        },
                        onClick = { bind() },
                        modifier = Modifier.weight(1f),
                        tone = ButtonTone.Ghost,
                        enabled = selectedDevice != null &&
                            (bindTarget != null || profiles.isNotEmpty())
                    )
                }
                Text(
                    text = str.t("ble.scanTip"),
                    fontSize = 9.sp,
                    color = AppColors.TextFaint,
                    lineHeight = 13.sp
                )
            }
        }
    }
}

