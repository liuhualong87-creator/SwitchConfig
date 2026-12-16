package com.switchconfig.android.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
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
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.switchconfig.android.MainViewModel
import com.switchconfig.android.Strings
import kotlinx.coroutines.launch

@Composable
fun AssetScreen(vm: MainViewModel, str: Strings, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val assets by vm.repo.assets.collectAsState(initial = emptyList())
    val licenses by vm.repo.licenses.collectAsState(initial = emptyList())

    var name by rememberSaveable { mutableStateOf("") }
    var model by rememberSaveable { mutableStateOf("") }
    var serial by rememberSaveable { mutableStateOf("") }
    var warranty by rememberSaveable { mutableStateOf("") }
    var remark by rememberSaveable { mutableStateOf("") }
    var saving by remember { mutableStateOf(false) }

    BackHandler { onBack() }

    fun addAsset() {
        if (name.trim().isEmpty()) {
            showToast(context, str.t("asset.nameRequired"))
            return
        }
        saving = true
        scope.launch {
            try {
                vm.repo.addAsset(name.trim(), model.trim(), serial.trim(), warranty.trim(), remark.trim())
                name = ""
                model = ""
                serial = ""
                warranty = ""
                remark = ""
                showToast(context, str.t("common.success"))
            } catch (e: Exception) {
                showToast(context, str.t("common.operationFailed"))
            }
            saving = false
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(str = str, title = str.t("asset.title"), subtitle = str.t("asset.subtitle"),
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
                Field(str = str, label = str.t("asset.name"), value = name,
                    onValueChange = { name = it }, placeholder = "S5720-28X")
                Field(str = str, label = str.t("asset.model"), value = model,
                    onValueChange = { model = it }, placeholder = "S5720-28X-SI-AC")
                Field(str = str, label = str.t("asset.serial"), value = serial,
                    onValueChange = { serial = it }, placeholder = "2102351XXX")
                Field(str = str, label = str.t("asset.warranty"), value = warranty,
                    onValueChange = { warranty = it }, placeholder = "2027-12-31")
                Field(str = str, label = str.t("common.note"), value = remark,
                    onValueChange = { remark = it }, placeholder = str.t("common.optional"))
                ActionButton(text = str.t("common.add"), onClick = { addAsset() },
                    tone = ButtonTone.Primary, enabled = !saving)
            }

            SectionLabel(text = str.t("asset.ledger"),
                hint = assets.size.toString() + " " + str.t("common.items"))
            if (assets.isEmpty()) {
                CardBox { EmptyState(text = str.t("asset.empty"), glyph = "▦") }
            } else {
                assets.forEach { asset ->
                    CardBox(spacing = 4.dp) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(text = asset.name + (if (asset.model.isEmpty()) "" else " · " + asset.model),
                                    fontSize = 12.sp, fontWeight = FontWeight.Medium, color = AppColors.Text)
                                Text(text = (asset.serialNo.ifEmpty { "-" }) + " · " +
                                    (asset.warranty.ifEmpty { "-" }),
                                    fontSize = 9.sp, color = AppColors.TextFaint)
                            }
                            Text(text = str.t("common.delete"), fontSize = 10.sp, color = AppColors.Danger,
                                modifier = Modifier
                                    .clickable { scope.launch { vm.repo.deleteAsset(asset.id) } }
                                    .padding(6.dp))
                        }
                    }
                }
            }

            SectionLabel(text = str.t("asset.licenses"),
                hint = licenses.size.toString() + " " + str.t("common.items"))
            if (licenses.isEmpty()) {
                CardBox { EmptyState(text = str.t("asset.noLicense"), glyph = "◎") }
            } else {
                licenses.forEach { lic ->
                    CardBox(spacing = 4.dp) {
                        Text(text = lic.deviceName.ifEmpty { str.t("bak.noDevice") },
                            fontSize = 12.sp, color = AppColors.Text)
                        Text(text = str.t("ins.licenseTotal") + " " + lic.total + " · " +
                            str.t("ins.licenseExpired") + " " + lic.expired + " · " +
                            str.t("ins.licenseExpiring") + " " + lic.expiring,
                            fontSize = 9.sp, color = AppColors.TextFaint)
                        if (lic.notes.isNotEmpty()) {
                            Text(text = lic.notes, fontSize = 9.sp, color = AppColors.TextFaint,
                                maxLines = 2)
                        }
                    }
                }
            }
        }
    }
}

