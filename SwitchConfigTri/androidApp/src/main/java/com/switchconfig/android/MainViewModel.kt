package com.switchconfig.android

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.switchconfig.core.CheckItem
import com.switchconfig.core.CommandOutcome
import com.switchconfig.core.CommandResult
import com.switchconfig.core.DeviceModel
import com.switchconfig.core.Templates
import com.switchconfig.core.Validator
import com.switchconfig.core.Vrp
import com.switchconfig.core.Whitelist
import com.switchconfig.core.WhitelistResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.net.InetSocketAddress
import java.net.Socket

data class TaskState(
    val title: String,
    val status: String,
    val percent: Int,
    val log: String,
    val running: Boolean,
    val paused: Boolean,
    val finished: Boolean,
    val canStop: Boolean
)

data class VerifyUi(
    val items: List<CheckItem>,
    val summaryText: String
)

data class InspectionSpec(
    val key: String,
    val titleKey: String,
    val command: String
)

data class InspectionResult(
    val key: String,
    val titleKey: String,
    val command: String,
    val success: Boolean,
    val output: String,
    val elapsedMs: Long,
    val error: String,
    val extra: String = ""
)

class MainViewModel(application: Application) : AndroidViewModel(application) {
    private val app = application as SwitchConfigApp
    val repo: Repo = app.repo
    val session: ConsoleSession = app.session
    val ble: BleNus = app.ble
    private val settingsStore: SettingsStore = app.settingsStore

    val settings: StateFlow<SettingsData> = settingsStore.state
    val lang: StateFlow<String> = settingsStore.state
        .map { it.lang }
        .stateIn(viewModelScope, SharingStarted.Eagerly, settingsStore.current.lang)

    val connected: StateFlow<Boolean> = session.connected

    private val _detectedModel = MutableStateFlow<DeviceModel?>(null)
    val detectedModel: StateFlow<DeviceModel?> = _detectedModel
    private val _detectedVersion = MutableStateFlow("")
    val detectedVersion: StateFlow<String> = _detectedVersion

    suspend fun detectModel() {
        if (!session.connected.value) return
        val result = session.runCommand("display version", settings.value.displayTimeout)
        if (!result.success) return
        val info = Vrp.parseVersionInfo(result.output)
        if (info.model.isEmpty()) return
        val model = Templates.matchDeviceModel(series = info.model)
        _detectedModel.value = model
        _detectedVersion.value = info.version
    }
    val deviceName: StateFlow<String> = session.deviceName
    val rawLog: StateFlow<String> = session.rawLog
    val authPrompt: StateFlow<String> = session.authPrompt
    val pagingCount: StateFlow<Int> = session.pagingCount
    val sessionBusy: StateFlow<Boolean> = session.busy
    val loginFailures: StateFlow<Int> = session.loginFailures
    val loginLocked: StateFlow<Boolean> = session.loginLocked

    private val _scanning = MutableStateFlow(false)
    val scanning: StateFlow<Boolean> = _scanning.asStateFlow()

    private val _scanResults = MutableStateFlow<List<BleDevice>>(emptyList())
    val scanResults: StateFlow<List<BleDevice>> = _scanResults.asStateFlow()

    private val _scanSerialOnly = MutableStateFlow(true)
    val scanSerialOnly: StateFlow<Boolean> = _scanSerialOnly.asStateFlow()

    val filteredScanResults: StateFlow<List<BleDevice>> =
        combine(_scanResults, _scanSerialOnly) { list, serialOnly ->
            if (serialOnly) list.filter { BleNus.isSerialModule(it.name) } else list
        }.stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    private val _scanErrorKey = MutableStateFlow("")
    val scanErrorKey: StateFlow<String> = _scanErrorKey.asStateFlow()

    private val _permissionDenied = MutableStateFlow(false)
    val permissionDenied: StateFlow<Boolean> = _permissionDenied.asStateFlow()

    private val _activeDeviceId = MutableStateFlow(0L)
    val activeDeviceId: StateFlow<Long> = _activeDeviceId.asStateFlow()

    private val _activeDeviceName = MutableStateFlow("")
    val activeDeviceName: StateFlow<String> = _activeDeviceName.asStateFlow()

    private val _task = MutableStateFlow<TaskState?>(null)
    val task: StateFlow<TaskState?> = _task.asStateFlow()

    private val _verifyUi = MutableStateFlow<VerifyUi?>(null)
    val verifyUi: StateFlow<VerifyUi?> = _verifyUi.asStateFlow()

    private val _verifyLoading = MutableStateFlow(false)
    val verifyLoading: StateFlow<Boolean> = _verifyLoading.asStateFlow()

    private val _inspectionResults = MutableStateFlow<List<InspectionResult>>(emptyList())
    val inspectionResults: StateFlow<List<InspectionResult>> = _inspectionResults.asStateFlow()

    private val _inspectionSummary = MutableStateFlow("")
    val inspectionSummary: StateFlow<String> = _inspectionSummary.asStateFlow()

    private val _inspectionSavedPath = MutableStateFlow("")
    val inspectionSavedPath: StateFlow<String> = _inspectionSavedPath.asStateFlow()

    @Volatile
    private var stopRequestedFlag = false

    fun t(key: String): String = Localization.t(settings.value.lang, key)

    fun tf(key: String, vararg args: String): String =
        Localization.tf(settings.value.lang, key, *args)

    fun errorLabel(code: String): String = Localization.error(settings.value.lang, code)

    fun hasBlePermissions(): Boolean = BleNus.missingPermissions(app).isEmpty()

    fun missingBlePermissions(): List<String> = BleNus.missingPermissions(app)

    fun hasBleHardware(): Boolean = BleNus.hasBluetooth(app)

    fun setScanSerialOnly(enabled: Boolean) {
        _scanSerialOnly.value = enabled
    }

    fun startScan() {
        _scanErrorKey.value = ""
        if (!BleNus.hasBluetooth(app)) {
            _permissionDenied.value = false
            _scanErrorKey.value = "ble.unsupported"
            _scanning.value = false
            return
        }
        if (BleNus.missingPermissions(app).isNotEmpty()) {
            _permissionDenied.value = true
            _scanErrorKey.value = "ble.permissionDenied"
            _scanning.value = false
            return
        }
        _permissionDenied.value = false
        val started = ble.startScan(
            onResults = { list -> _scanResults.value = list },
            onState = { scanning -> _scanning.value = scanning },
            onError = { code ->
                _scanning.value = false
                _scanErrorKey.value = when (code) {
                    "permission" -> "ble.permissionDenied"
                    "disabled" -> "ble.disabled"
                    "unsupported" -> "ble.unsupported"
                    else -> "ble.scanFailed"
                }
            }
        )
        if (!started) {
            _scanning.value = false
        }
    }

    fun stopScan() {
        ble.stopScan()
        _scanning.value = false
    }

    fun markPermissionDenied() {
        _permissionDenied.value = true
        _scanErrorKey.value = "ble.permissionDenied"
    }

    suspend fun connectDevice(device: BleDevice): String? {
        stopScan()
        val name = device.name.ifBlank { device.address }
        return try {
            session.connect(device.address, name)
            matchProfile(device)
            detectModel()
            null
        } catch (e: Throwable) {
            bleErrorText(e)
        }
    }

    private suspend fun matchProfile(device: BleDevice) {
        val profiles = try {
            repo.listDevices()
        } catch (e: Exception) {
            emptyList()
        }
        val match = profiles.firstOrNull { profile ->
            (profile.bluetoothName.isNotEmpty() && profile.bluetoothName == device.name) ||
                (profile.bluetoothManufacturerData.isNotEmpty() &&
                    profile.bluetoothManufacturerData == device.manufacturerData)
        }
        if (match != null) {
            _activeDeviceId.value = match.id
            _activeDeviceName.value = match.name
        } else {
            _activeDeviceId.value = 0
            _activeDeviceName.value = ""
        }
    }

    suspend fun reconnect(): Boolean = session.reconnect()

    suspend fun disconnect() = session.disconnect()

    fun setActiveDevice(id: Long, name: String) {
        _activeDeviceId.value = id
        _activeDeviceName.value = name
    }

    suspend fun login(username: String, password: String, kind: String): Boolean {
        val ok = session.login(username, password, kind)
        if (ok) detectModel()
        return ok
    }

    fun closeAuthPrompt() = session.closeAuthPrompt()

    fun timeoutFor(command: String): Int {
        val current = settings.value
        val lower = command.trim().lowercase()
        return when {
            lower.startsWith("display ") || lower.startsWith("ping ") ||
                lower.startsWith("tracert ") -> current.displayTimeout
            lower.startsWith("rsa local-key-pair create") -> current.keygenTimeout
            lower == "save" -> maxOf(current.fastTimeout, 15000)
            else -> current.fastTimeout
        }
    }

    suspend fun runTerminal(command: String): CommandResult {
        val result = session.runCommand(command, timeoutFor(command))
        when {
            result.success -> audit(
                "terminal",
                listOf(command),
                "success",
                if (result.pages > 0) "${result.pages} pages" else ""
            )
            result.error == "whitelist" -> audit(
                "terminal",
                listOf(command),
                "failed",
                "blocked by whitelist"
            )
            else -> audit("terminal", listOf(command), "failed", errorLabel(result.error))
        }
        return result
    }

    suspend fun audit(
        operateType: String,
        commands: List<String>,
        result: String,
        remark: String = ""
    ) {
        try {
            repo.addAudit(
                deviceId = _activeDeviceId.value,
                operateType = operateType,
                commands = commands,
                result = result,
                remark = remark,
                operator = settings.value.operator
            )
        } catch (e: Exception) {
            // Auditing must not break an in-flight operation.
        }
    }

    suspend fun auditContent(
        operateType: String,
        content: String,
        result: String,
        remark: String = ""
    ) {
        try {
            repo.addAuditContent(
                deviceId = _activeDeviceId.value,
                operateType = operateType,
                content = content,
                result = result,
                remark = remark,
                operator = settings.value.operator
            )
        } catch (e: Exception) {
            // Auditing must not break an in-flight operation.
        }
    }

    suspend fun saveSerialLog(prefix: String, content: String): String? {
        return try {
            val path = withContext(Dispatchers.IO) {
                FileStore.saveLog(app, prefix, content)
            }
            repo.addSerialLog(path, _activeDeviceId.value, nowIso(), FileStore.size(path))
            path
        } catch (e: Exception) {
            null
        }
    }

    suspend fun saveExport(prefix: String, extension: String, content: String): String? {
        return try {
            withContext(Dispatchers.IO) {
                FileStore.saveExport(app, prefix, extension, content)
            }
        } catch (e: Exception) {
            null
        }
    }

    suspend fun exportRawLog(): String? = saveSerialLog("serial", session.getRawLog())

    fun firstBlocked(commands: List<String>): Pair<String, WhitelistResult>? {
        val expert = settings.value.expertMode
        for (command in commands) {
            val check = Whitelist.check(command, expert)
            if (!check.allowed) return command to check
        }
        return null
    }

    fun clearVerify() {
        _verifyUi.value = null
        _verifyLoading.value = false
    }

    suspend fun verifyBaseline(
        vlanId: Int,
        aclNumber: Int,
        onStep: (key: String, index: Int, total: Int) -> Unit = { _, _, _ -> }
    ): List<CheckItem> {
        _verifyLoading.value = true
        val commands = mutableListOf<String>()
        val total = if (aclNumber > 0) 5 else 2
        return try {
            onStep("verify.vlan", 1, total)
            val vlanResult = runDisplay("display vlan")
            commands.add("display vlan")

            onStep("verify.vlanif", 2, total)
            val vlanifCommand = "display interface Vlanif$vlanId"
            val vlanifResult = runDisplay(vlanifCommand)
            commands.add(vlanifCommand)

            var sshResult: CommandResult? = null
            var vtyResult: CommandResult? = null
            var aclResult: CommandResult? = null
            if (aclNumber > 0) {
                onStep("verify.ssh", 3, total)
                sshResult = runDisplay("display ssh server status")
                commands.add("display ssh server status")

                onStep("verify.vty", 4, total)
                vtyResult = runDisplay("display user-interface vty 0 4")
                commands.add("display user-interface vty 0 4")

                onStep("verify.acl", 5, total)
                val aclCommand = "display acl $aclNumber"
                aclResult = runDisplay(aclCommand)
                commands.add(aclCommand)
            }

            val items = Validator.validate(
                vlanId = vlanId,
                aclNumber = aclNumber,
                vlanOutcome = outcomeOf(vlanResult),
                vlanifOutcome = outcomeOf(vlanifResult),
                sshOutcome = sshResult?.let { outcomeOf(it) },
                vtyOutcome = vtyResult?.let { outcomeOf(it) },
                aclOutcome = aclResult?.let { outcomeOf(it) }
            )
            val summary = Validator.summary(items)
            val summaryText = Validator.summaryText(settings.value.lang, summary)
            _verifyUi.value = VerifyUi(items, summaryText)
            val failed = summary.failCount > 0
            audit("query", commands, if (failed) "failed" else "success", "verification")
            items
        } finally {
            _verifyLoading.value = false
        }
    }

    private suspend fun runDisplay(command: String): CommandResult {
        return session.runCommand(command, settings.value.displayTimeout)
    }

    private fun outcomeOf(result: CommandResult): CommandOutcome {
        return CommandOutcome(
            success = result.success,
            output = result.output,
            errorCode = result.error,
            errorText = if (result.error.isBlank()) {
                ""
            } else {
                errorLabel(result.error)
            }
        )
    }

    fun isTaskActive(): Boolean {
        val current = _task.value
        return (current != null && (current.running || current.paused)) || session.isBusy()
    }

    fun startConfigDeploy(
        commands: List<String>,
        note: String,
        verifyVlan: Int,
        verifyAcl: Int
    ): Boolean {
        val current = settings.value
        return startCommandTask(
            title = t("config.progress"),
            initialStatus = t("config.progress"),
            commands = commands,
            stepMode = false,
            auditType = "config",
            auditRemark = note,
            successText = t("config.deploySuccess"),
            failureText = t("config.deployFailed"),
            verifyVlan = verifyVlan,
            verifyAcl = verifyAcl,
            runAutoVerify = current.autoVerify
        )
    }

    fun checkpointIndex(commands: List<String>): Int = settingsStore.checkpointIndex(commands)

    fun startTemplateDeploy(
        commands: List<String>,
        stepMode: Boolean,
        templateName: String,
        verifyVlan: Int,
        verifyAcl: Int,
        startIndex: Int = 0
    ): Boolean {
        val current = settings.value
        return startCommandTask(
            title = t("tpl.progress"),
            initialStatus = t("tpl.progress"),
            commands = commands,
            stepMode = stepMode,
            auditType = "template",
            auditRemark = templateName,
            successText = t("tpl.taskDone"),
            failureText = t("tpl.taskFailed"),
            verifyVlan = verifyVlan,
            verifyAcl = verifyAcl,
            runAutoVerify = current.autoVerify,
            startIndex = startIndex
        )
    }

    private fun startCommandTask(
        title: String,
        initialStatus: String,
        commands: List<String>,
        stepMode: Boolean,
        auditType: String,
        auditRemark: String,
        successText: String,
        failureText: String,
        verifyVlan: Int,
        verifyAcl: Int,
        runAutoVerify: Boolean,
        startIndex: Int = 0
    ): Boolean {
        if (!beginTask(title, initialStatus, clearVerify = true)) return false
        viewModelScope.launch {
            try {
                executeCommandTask(
                    commands = commands,
                    stepMode = stepMode,
                    auditType = auditType,
                    auditRemark = auditRemark,
                    successText = successText,
                    failureText = failureText,
                    verifyVlan = verifyVlan,
                    verifyAcl = verifyAcl,
                    runAutoVerify = runAutoVerify,
                    startIndex = startIndex
                )
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                appendTask("✗ " + (e.message ?: t("err.unknown")))
                audit(auditType, commands, "failed", auditRemark)
                finishTask(false, failureText)
            }
        }
        return true
    }

    private suspend fun executeCommandTask(
        commands: List<String>,
        stepMode: Boolean,
        auditType: String,
        auditRemark: String,
        successText: String,
        failureText: String,
        verifyVlan: Int,
        verifyAcl: Int,
        runAutoVerify: Boolean,
        startIndex: Int
    ) {
        val current = settings.value
        val steps = Templates.buildSteps(
            commands.joinToString("\n"),
            current.fastTimeout,
            current.displayTimeout,
            current.keygenTimeout,
            current.saveTimeout
        )
        if (steps.isEmpty()) {
            appendTask("✗ " + t("config.noCommands"))
            finishTask(false, failureText)
            return
        }
        val safeStart = startIndex.coerceIn(0, maxOf(0, steps.size - 1))
        val runSteps = if (safeStart > 0) steps.subList(safeStart, steps.size) else steps
        appendTask("> ${runSteps.size} ${t("config.commands")}")
        val results = session.runSteps(runSteps, stepMode) { progress ->
            when (progress.state) {
                "running" -> {
                    updateTaskStatus(
                        tf(
                            "tpl.stepOf",
                            (progress.index + 1).toString(),
                            progress.total.toString()
                        )
                    )
                    updateTask { it.copy(running = true, paused = false) }
                    appendTask("→ " + Vrp.maskSecrets(progress.command))
                }
                "success" -> {
                    val percent = if (progress.total > 0) {
                        (progress.index + 1) * 100 / progress.total
                    } else {
                        0
                    }
                    updateTask { it.copy(percent = percent) }
                    appendTask("✓ " + Vrp.maskSecrets(progress.command))
                    if (auditType == "template") {
                        settingsStore.saveCheckpoint(
                            commands,
                            safeStart + progress.index + 1,
                            auditRemark
                        )
                    }
                }
                "failed" -> {
                    appendTask(
                        "✗ " + Vrp.maskSecrets(progress.command) + " · " +
                            errorLabel(progress.detail)
                    )
                    updateTaskStatus(t("config.stepFailed"))
                }
                "paused" -> {
                    updateTask {
                        it.copy(
                            running = false,
                            paused = true,
                            status = t("tpl.waitingConfirm")
                        )
                    }
                }
            }
        }
        val success = results.size == runSteps.size && results.all { it.success }
        if (success && auditType == "template") settingsStore.clearCheckpoint()
        val stoppedNow = results.any { it.error == "stopped" } || stopRequestedFlag
        val status = when {
            success -> successText
            stoppedNow -> t("common.stopped")
            else -> failureText
        }
        if (success) {
            updateTask { it.copy(percent = 100) }
            appendTask("✓ $successText")
        } else {
            appendTask("✗ $status")
        }
        audit(auditType, commands, if (success) "success" else "failed", auditRemark)
        var verified = false
        if (success && runAutoVerify && verifyVlan > 0) {
            verified = true
            appendTask("> " + t("config.validate"))
            val items = verifyBaseline(verifyVlan, verifyAcl) { key, index, total ->
                updateTaskStatus("${t(key)} ($index/$total)")
                appendTask("· ${t(key)}")
            }
            val summaryText = _verifyUi.value?.summaryText ?: ""
            appendTask(summaryText)
            if (items.isEmpty()) {
                appendTask("✗ " + t("verify.notRun"))
            }
        }
        finishTask(
            success = success,
            status = if (success && verified) t("common.done") else status
        )
    }

    private fun beginTask(title: String, initialStatus: String, clearVerify: Boolean): Boolean {
        if (isTaskActive()) return false
        if (clearVerify) clearVerify()
        stopRequestedFlag = false
        _task.value = TaskState(
            title = title,
            status = initialStatus,
            percent = 0,
            log = "",
            running = true,
            paused = false,
            finished = false,
            canStop = true
        )
        return true
    }

    fun stopTask() {
        stopRequestedFlag = true
        session.requestStop()
        updateTask {
            it.copy(
                status = t("common.stopped"),
                running = false,
                paused = false
            )
        }
    }

    fun continueTask() {
        val current = _task.value ?: return
        if (!current.paused) return
        session.continueTask()
        updateTask {
            it.copy(
                running = true,
                paused = false,
                status = t("tpl.progress")
            )
        }
    }

    fun dismissTask() {
        val current = _task.value ?: return
        if (current.finished) {
            _task.value = null
        }
    }

    private fun updateTask(transform: (TaskState) -> TaskState) {
        val current = _task.value ?: return
        _task.value = transform(current)
    }

    private fun updateTaskStatus(status: String) {
        updateTask { it.copy(status = status) }
    }

    private fun appendTask(line: String) {
        updateTask { current ->
            val next = current.log + line + "\n"
            val capped = if (next.length > TASK_LOG_LIMIT) {
                next.takeLast(TASK_LOG_KEEP)
            } else {
                next
            }
            current.copy(log = capped)
        }
    }

    private fun finishTask(success: Boolean, status: String) {
        updateTask {
            it.copy(
                status = status,
                percent = if (success) 100 else it.percent,
                running = false,
                paused = false,
                finished = true,
                canStop = false
            )
        }
    }

    fun startInspection(specs: List<InspectionSpec>): Boolean {
        if (specs.isEmpty()) return false
        if (!beginTask(t("ins.title"), t("ins.running"), clearVerify = false)) return false
        _inspectionResults.value = emptyList()
        _inspectionSummary.value = ""
        _inspectionSavedPath.value = ""
        viewModelScope.launch {
            try {
                executeInspection(specs)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                appendTask("✗ " + (e.message ?: t("err.unknown")))
                finishTask(false, t("ins.failed"))
            }
        }
        return true
    }

    private suspend fun executeInspection(specs: List<InspectionSpec>) {
        val collected = mutableListOf<InspectionResult>()
        var successCount = 0
        val commands = specs.map { it.command }
        val displayTimeout = settings.value.displayTimeout
        for ((index, spec) in specs.withIndex()) {
            if (stopRequestedFlag) break
            updateTaskStatus("${t(spec.titleKey)} (${index + 1}/${specs.size})")
            updateTask { it.copy(running = true, paused = false) }
            appendTask("> ${spec.command}")
            val result = session.runCommand(spec.command, displayTimeout)
            val extra = if (result.success) inspectionExtra(spec.key, result.output) else ""
            val item = InspectionResult(
                key = spec.key,
                titleKey = spec.titleKey,
                command = spec.command,
                success = result.success,
                output = Vrp.excerptForDisplay(result.output, 6000),
                elapsedMs = result.elapsedMs,
                error = result.error,
                extra = extra
            )
            collected.add(item)
            _inspectionResults.value = collected.toList()
            if (result.success) {
                successCount++
                appendTask("✓ ${t(spec.titleKey)} (${result.elapsedMs} ms)")
            } else {
                appendTask("✗ ${t(spec.titleKey)} · ${errorLabel(result.error)}")
                if (result.error == "stopped") break
            }
            updateTask {
                it.copy(percent = (index + 1) * 100 / specs.size)
            }
        }
        val stoppedNow = stopRequestedFlag || collected.any { it.error == "stopped" }
        val success = !stoppedNow && collected.size == specs.size && successCount == specs.size
        val summary = "$successCount/${specs.size} · ${t("ins.summary")}"
        _inspectionSummary.value = summary
        appendTask("${t("ins.summary")}：$summary")
        audit("inspect", commands, if (success) "success" else "failed", summary)
        saveInspectionReport(collected)
        persistLicense(collected)
        finishTask(success, if (stoppedNow) t("common.stopped") else t("ins.done"))
    }

    private fun inspectionExtra(key: String, output: String): String {
        return when (key) {
            "alarm" -> {
                val a = Vrp.parseAlarmSeverity(raw = output)
                "${t("ins.critical")} ${a.critical} · ${t("ins.major")} ${a.major} · " +
                    "${t("ins.minor")} ${a.minor} · ${t("ins.warning")} ${a.warning}"
            }
            "optical" -> {
                val alerts = Vrp.parseDdmAlerts(raw = output)
                if (alerts.isEmpty()) t("ins.ddmOk")
                else t("ins.ddmAlerts") + " " + alerts.size + " · " +
                    alerts.take(4).joinToString(" / ") { it.port + " " + it.value }
            }
            "ap" -> {
                val ap = Vrp.parseApSummary(raw = output)
                "${t("ins.apTotal")} ${ap.total} · ${t("ins.apOnline")} ${ap.online} · " +
                    "${t("ins.apOffline")} ${ap.offline}" +
                    if (ap.offlineNames.isEmpty()) "" else " · " + ap.offlineNames.joinToString(",")
            }
            "license" -> {
                val lic = Vrp.parseLicenseSummary(raw = output)
                "${t("ins.licenseTotal")} ${lic.total} · ${t("ins.licenseExpired")} ${lic.expired} · " +
                    "${t("ins.licenseExpiring")} ${lic.expiring}"
            }
            else -> ""
        }
    }

    private suspend fun persistLicense(results: List<InspectionResult>) {
        val item = results.firstOrNull { it.key == "license" && it.success } ?: return
        val lic = Vrp.parseLicenseSummary(raw = item.output)
        try {
            repo.addLicense(
                _activeDeviceId.value,
                _activeDeviceName.value,
                lic.total,
                lic.expired,
                lic.expiring,
                lic.notes.joinToString(" | ")
            )
        } catch (e: Exception) {
            // ignore license persistence failure
        }
    }

    private suspend fun saveInspectionReport(results: List<InspectionResult>) {
        if (results.isEmpty()) return
        val content = buildString {
            append("SwitchConfig inspection report\n")
            append(nowIso())
            append("\n\n")
            for (item in results) {
                append("### ")
                append(t(item.titleKey))
                append("\n$ ")
                append(item.command)
                append("\n")
                append(item.output)
                append("\n\n")
            }
        }
        val path = saveSerialLog("inspect", content)
        if (path != null) {
            _inspectionSavedPath.value = path
            appendTask("✓ ${t("ins.recordSaved")}: $path")
        }
    }

    fun clearInspectionResults() {
        _inspectionResults.value = emptyList()
        _inspectionSummary.value = ""
        _inspectionSavedPath.value = ""
    }

    fun startBackup(deviceId: Long, note: String): Boolean {
        if (!beginTask(t("bak.title"), t("bak.creating"), clearVerify = false)) return false
        viewModelScope.launch {
            try {
                val ok = captureBackup(deviceId, note)
                if (ok) {
                    audit("backup", listOf("display current-configuration"), "success", note)
                    finishTask(true, t("bak.done"))
                } else {
                    audit("backup", listOf("display current-configuration"), "failed", note)
                    finishTask(false, t("bak.readFail"))
                }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                appendTask("✗ " + (e.message ?: t("err.file")))
                finishTask(false, t("bak.readFail"))
            }
        }
        return true
    }

    private suspend fun captureBackup(deviceId: Long, note: String): Boolean {
        appendTask("> screen-length 0 temporary")
        session.runCommand("screen-length 0 temporary", settings.value.fastTimeout)
        updateTask { it.copy(percent = 20, status = t("bak.creating")) }
        appendTask("> display current-configuration")
        val result = session.runCommand(
            "display current-configuration",
            settings.value.displayTimeout
        )
        if (!result.success) {
            appendTask("✗ " + errorLabel(result.error))
            session.runCommand("screen-length 24", settings.value.fastTimeout)
            return false
        }
        val cleaned = Vrp.cleanConfigOutput(result.output, "display current-configuration")
        if (cleaned.isBlank()) {
            appendTask("✗ empty configuration")
            session.runCommand("screen-length 24", settings.value.fastTimeout)
            return false
        }
        updateTask { it.copy(percent = 65) }
        val fileName = "backup-" + (if (deviceId > 0) deviceId.toString() else "local") +
            "-" + FileStore.safeStamp() + ".cfg"
        val path = withContext(Dispatchers.IO) {
            FileStore.writeText(FileStore.backupsDir(app), fileName, cleaned)
        }
        val id = repo.addBackup(deviceId, path, note, nowIso())
        session.runCommand("screen-length 24", settings.value.fastTimeout)
        appendTask("✓ $path")
        appendTask("✓ ${t("bak.created")} #$id")
        updateTask { it.copy(percent = 100) }
        return true
    }

    fun startRestore(backupId: Long, note: String, fallbackDeviceId: Long): Boolean {
        if (!beginTask(t("bak.title"), t("bak.rollbackCreated"), clearVerify = false)) return false
        viewModelScope.launch {
            try {
                executeRestore(backupId, note, fallbackDeviceId)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                appendTask("✗ " + (e.message ?: t("err.unknown")))
                finishTask(false, t("bak.restoreAbort"))
            }
        }
        return true
    }

    private suspend fun executeRestore(backupId: Long, note: String, fallbackDeviceId: Long) {
        val record = try {
            repo.findBackup(backupId)
        } catch (e: Exception) {
            null
        }
        if (record == null) {
            appendTask("✗ " + t("bak.noFile"))
            finishTask(false, t("bak.readFail"))
            return
        }
        val content = withContext(Dispatchers.IO) {
            FileStore.readText(record.filePath)
        }
        if (content.isNullOrBlank()) {
            appendTask("✗ " + t("bak.noFile"))
            finishTask(false, t("bak.readFail"))
            return
        }
        val commands = Vrp.extractConfigCommands(content).toMutableList()
        if (commands.isEmpty()) {
            appendTask("✗ " + t("bak.noFile"))
            finishTask(false, t("bak.readFail"))
            return
        }
        val blocked = firstBlocked(commands)
        if (blocked != null) {
            appendTask("✗ " + t("common.blockedByWhitelist") + "：" + blocked.first)
            audit("restore", commands, "failed", note)
            finishTask(false, t("bak.restoreAbort"))
            return
        }
        if (commands.first() != "system-view") {
            commands.add(0, "system-view")
        }
        appendTask("> " + tf("bak.previewCommands", commands.size.toString()))
        val deviceId = if (record.deviceId > 0) record.deviceId else fallbackDeviceId
        updateTask { it.copy(status = t("bak.rollbackCreated")) }
        val rollbackOk = captureBackup(deviceId, "rollback-before-restore")
        if (!rollbackOk) {
            appendTask("✗ " + t("bak.readFail"))
            audit("restore", commands, "failed", note)
            finishTask(false, t("bak.readFail"))
            return
        }
        audit("backup", listOf("display current-configuration"), "success", "rollback-before-restore")
        appendTask("✓ " + t("bak.rollbackCreated"))
        updateTask { it.copy(percent = 10, status = t("bak.restoring")) }
        commands.add("return")
        val steps = Templates.buildSteps(
            commands.joinToString("\n"),
            settings.value.fastTimeout,
            settings.value.displayTimeout,
            settings.value.keygenTimeout,
            settings.value.saveTimeout
        )
        val results = session.runSteps(steps, false) { progress ->
            when (progress.state) {
                "running" -> {
                    val percent = if (progress.total > 0) {
                        10 + (progress.index * 85 / progress.total)
                    } else {
                        10
                    }
                    updateTask {
                        it.copy(
                            percent = percent,
                            status = tf(
                                "tpl.stepOf",
                                (progress.index + 1).toString(),
                                progress.total.toString()
                            ),
                            running = true,
                            paused = false
                        )
                    }
                    appendTask("→ " + Vrp.maskSecrets(progress.command))
                }
                "success" -> appendTask("✓ " + Vrp.maskSecrets(progress.command))
                "failed" -> appendTask(
                    "✗ " + Vrp.maskSecrets(progress.command) + " · " +
                        errorLabel(progress.detail)
                )
            }
        }
        val success = results.size == steps.size && results.all { it.success }
        val stoppedNow = results.any { it.error == "stopped" } || stopRequestedFlag
        val status = if (success) t("bak.restoreDone") else t("bak.restoreAbort")
        if (success) {
            appendTask("✓ " + t("bak.restoreDone"))
            appendTask(t("bak.verifyHint"))
        } else {
            appendTask("✗ " + t("bak.restoreAbort"))
        }
        audit("restore", commands, if (success) "success" else "failed", note)
        finishTask(success, if (stoppedNow) t("common.stopped") else status)
    }

    suspend fun testSsh(ip: String, port: Int): Boolean {
        if (!Vrp.isPrivateIp(ip)) return false
        val reachable = withContext(Dispatchers.IO) {
            try {
                Socket().use { socket ->
                    socket.connect(InetSocketAddress(ip, port), 5000)
                }
                true
            } catch (e: Exception) {
                false
            }
        }
        audit(
            "query",
            listOf("tcp $ip:$port"),
            if (reachable) "success" else "failed",
            "ssh reachability"
        )
        return reachable
    }

    fun setLanguage(code: String) {
        settingsStore.setLanguage(code)
    }

    fun setAutoVerify(enabled: Boolean) {
        settingsStore.setAutoVerify(enabled)
    }

    fun setDiffBeforeDeploy(enabled: Boolean) {
        settingsStore.setDiffBeforeDeploy(enabled)
    }

    fun setAutoReconnect(enabled: Boolean) {
        settingsStore.setAutoReconnect(enabled)
    }

    fun setKeepalive(enabled: Boolean) {
        settingsStore.setKeepalive(enabled)
    }

    fun saveSettings(
        fastText: String,
        displayText: String,
        keygenText: String,
        saveText: String,
        operatorText: String,
        autoVerify: Boolean
    ): Boolean {
        val fast = fastText.trim().toIntOrNull() ?: return false
        val display = displayText.trim().toIntOrNull() ?: return false
        val keygen = keygenText.trim().toIntOrNull() ?: return false
        val save = saveText.trim().toIntOrNull() ?: return false
        if (fast !in SettingsStore.MIN_TIMEOUT..SettingsStore.MAX_TIMEOUT) return false
        if (display !in SettingsStore.MIN_TIMEOUT..SettingsStore.MAX_TIMEOUT) return false
        if (keygen !in SettingsStore.MIN_TIMEOUT..SettingsStore.MAX_TIMEOUT) return false
        if (save !in SettingsStore.MIN_TIMEOUT..SettingsStore.MAX_TIMEOUT) return false
        if (!settingsStore.setTimeouts(fast, display, keygen, save)) return false
        settingsStore.setOperator(operatorText)
        settingsStore.setAutoVerify(autoVerify)
        return true
    }

    suspend fun setExpertMode(enabled: Boolean, note: String): Boolean {
        if (enabled && note.trim().isEmpty()) return false
        settingsStore.setExpertMode(enabled)
        audit(
            "expert",
            listOf(if (enabled) "expert mode enabled" else "expert mode disabled"),
            "success",
            if (enabled) note else ""
        )
        return true
    }

    private fun bleErrorText(error: Throwable): String {
        return when ((error as? BleException)?.code) {
            "permission" -> t("ble.permissionDenied")
            "unsupported" -> t("ble.unsupported")
            "disabled" -> t("ble.disabled")
            "nus" -> t("ble.nusNotFound")
            "timeout" -> t("err.timeout")
            "write" -> t("err.write")
            "notConnected" -> t("err.notConnected")
            "busy" -> t("err.busy")
            else -> t("ble.connectFailed") + " · " + t("ble.guide")
        }
    }

    companion object {
        private const val TASK_LOG_LIMIT = 24000
        private const val TASK_LOG_KEEP = 18000
    }
}
