package com.switchconfig.android

import com.switchconfig.core.CommandResult
import com.switchconfig.core.CommandStep
import com.switchconfig.core.Vrp
import com.switchconfig.core.Whitelist
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext

data class TaskProgress(
    val index: Int,
    val total: Int,
    val command: String,
    val state: String,
    val detail: String
)

class ConsoleSession(
    private val ble: BleNus,
    private val settings: SettingsStore
) : BleNus.Listener {
    private val lock = Any()
    private val rawBuilder = StringBuilder()
    private val buffer = StringBuilder()

    private val _rawLog = MutableStateFlow("")
    val rawLog: StateFlow<String> = _rawLog.asStateFlow()

    private val _connected = MutableStateFlow(false)
    val connected: StateFlow<Boolean> = _connected.asStateFlow()

    private val _deviceName = MutableStateFlow("")
    val deviceName: StateFlow<String> = _deviceName.asStateFlow()

    private val _deviceAddress = MutableStateFlow("")
    val deviceAddress: StateFlow<String> = _deviceAddress.asStateFlow()

    private val _authPrompt = MutableStateFlow("")
    val authPrompt: StateFlow<String> = _authPrompt.asStateFlow()

    private val _pagingCount = MutableStateFlow(0)
    val pagingCount: StateFlow<Int> = _pagingCount.asStateFlow()

    private val _busy = MutableStateFlow(false)
    val busy: StateFlow<Boolean> = _busy.asStateFlow()

    private val _state = MutableStateFlow("idle")
    val state: StateFlow<String> = _state.asStateFlow()

    private val _loginFailures = MutableStateFlow(0)
    val loginFailures: StateFlow<Int> = _loginFailures.asStateFlow()

    private val _loginLocked = MutableStateFlow(false)
    val loginLocked: StateFlow<Boolean> = _loginLocked.asStateFlow()

    @Volatile
    private var busyFlag = false

    @Volatile
    private var taskFlag = false

    @Volatile
    private var stopped = false

    private var handledMore = 0
    private var expectScanPos = 0
    private var pagingCounter = 0
    private var continueDeferred: CompletableDeferred<Unit>? = null

    @Volatile
    private var lastOutput = ""

    init {
        ble.setListener(this)
    }

    fun isConnected(): Boolean = _connected.value

    fun isBusy(): Boolean = _busy.value

    fun getRawLog(): String = _rawLog.value

    fun getLastOutput(): String = lastOutput

    fun stripForDisplay(raw: String): String = Vrp.normalizeNewlines(Vrp.stripAnsi(raw))

    fun clearLog() {
        synchronized(lock) {
            rawBuilder.setLength(0)
            if (!isBusy()) buffer.setLength(0)
        }
        _rawLog.value = ""
    }

    fun closeAuthPrompt() {
        _authPrompt.value = ""
    }

    suspend fun connect(address: String, name: String) {
        withContext(Dispatchers.Main.immediate) {
            synchronized(lock) {
                rawBuilder.setLength(0)
                buffer.setLength(0)
            }
            _rawLog.value = ""
            _authPrompt.value = ""
            _loginFailures.value = 0
            _loginLocked.value = false
            _pagingCount.value = 0
            _deviceAddress.value = address
            _deviceName.value = name
            try {
                ble.connect(address, name)
            } catch (e: Throwable) {
                systemLine("Connect failed: ${e.message ?: "unknown"}")
                throw e
            }
            _connected.value = true
            _deviceName.value = name
            _deviceAddress.value = address
            systemLine("Connected $name")
            try {
                ble.write("\r")
            } catch (e: Exception) {
                systemLine("Wake failed")
            }
            delay(1500)
        }
    }

    suspend fun reconnect(): Boolean {
        return withContext(Dispatchers.Main.immediate) {
            val address = _deviceAddress.value
            if (address.isEmpty()) {
                false
            } else {
                try {
                    connect(address, _deviceName.value.ifEmpty { address })
                    systemLine("Reconnected. Verify state with display current-configuration")
                    true
                } catch (e: Exception) {
                    systemLine("Reconnect failed")
                    false
                }
            }
        }
    }

    suspend fun disconnect() {
        withContext(Dispatchers.Main.immediate) {
            ble.disconnect()
            _connected.value = false
        }
    }

    suspend fun login(username: String, password: String, kind: String): Boolean {
        return withContext(Dispatchers.Main.immediate) {
            if (_loginLocked.value) return@withContext false
            if (password.isEmpty()) return@withContext false
            if (kind == "aaa" && username.isEmpty()) return@withContext false
            systemLine("Login ($kind)")
            try {
                if (kind == "aaa") {
                    ble.write(username + "\r")
                    var index = 0
                    while (index < 10) {
                        delay(250)
                        if (bufferTail(200).lowercase().contains("password:")) break
                        index++
                    }
                    ble.write(password + "\r")
                } else {
                    ble.write(password + "\r")
                }
            } catch (e: Exception) {
                systemLine("Login write failed")
                return@withContext false
            }
            delay(1600)
            val snapshot = bufferSnapshot()
            if (Vrp.hasPromptAtEnd(snapshot)) {
                _authPrompt.value = ""
                _loginFailures.value = 0
                systemLine("Login submitted")
                return@withContext true
            }
            val tail = snapshot.takeLast(240)
            if (Vrp.looksLikeAuthPrompt(tail)) {
                val failures = _loginFailures.value + 1
                _loginFailures.value = failures
                if (failures >= 3) {
                    _loginLocked.value = true
                }
                val nextKind = Vrp.authKind(tail)
                _authPrompt.value = if (nextKind.isNotEmpty()) nextKind else kind
                systemLine("Login failed")
                false
            } else {
                _authPrompt.value = ""
                _loginFailures.value = 0
                systemLine("Login submitted")
                true
            }
        }
    }

    suspend fun runCommand(command: String, timeoutMs: Int): CommandResult {
        return withContext(Dispatchers.Main.immediate) {
            val cmd = command.trim()
            if (cmd.isEmpty()) return@withContext failureResult(cmd, "empty", 0)
            if (!_connected.value) return@withContext failureResult(cmd, "notConnected", 0)
            if (isBusy()) return@withContext failureResult(cmd, "busy", 0)
            val gate = whitelistGate(cmd)
            if (gate != null) return@withContext gate
            busyFlag = true
            updateBusy()
            stopped = false
            _state.value = "running"
            try {
                val step = CommandStep(cmd, emptyList(), timeoutMs, "")
                performStep(step)
            } finally {
                busyFlag = false
                updateBusy()
                _state.value = "idle"
            }
        }
    }

    suspend fun runSteps(
        steps: List<CommandStep>,
        stepMode: Boolean,
        onProgress: (TaskProgress) -> Unit
    ): List<CommandResult> {
        return withContext(Dispatchers.Main.immediate) {
            val results = mutableListOf<CommandResult>()
            if (steps.isEmpty()) return@withContext results
            if (isBusy()) {
                results.add(failureResult("", "busy", 0))
                return@withContext results
            }
            if (!_connected.value) {
                results.add(failureResult("", "notConnected", 0))
                return@withContext results
            }
            taskFlag = true
            busyFlag = true
            updateBusy()
            stopped = false
            _state.value = "running"
            var aborted = false
            try {
                if (steps.first().command == "system-view") {
                    softReturn()
                }
                var index = 0
                while (index < steps.size) {
                    if (stopped) {
                        aborted = true
                        break
                    }
                    val step = steps[index]
                    onProgress(TaskProgress(index, steps.size, step.command, "running", ""))
                    val gate = whitelistGate(step.command)
                    val result = gate ?: performStep(step)
                    results.add(result)
                    onProgress(
                        TaskProgress(
                            index,
                            steps.size,
                            step.command,
                            if (result.success) "success" else "failed",
                            if (result.success) "" else result.error
                        )
                    )
                    if (!result.success) {
                        aborted = true
                        break
                    }
                    if (stepMode && index < steps.size - 1) {
                        onProgress(TaskProgress(index, steps.size, "", "paused", ""))
                        waitForContinue()
                        if (stopped) {
                            aborted = true
                            break
                        }
                    }
                    index++
                }
            } catch (e: CancellationException) {
                stopped = true
                throw e
            } finally {
                taskFlag = false
                busyFlag = false
                continueDeferred = null
                updateBusy()
                _state.value = if (aborted) "stopped" else "idle"
            }
            results
        }
    }

    fun continueTask() {
        val pending = continueDeferred
        continueDeferred = null
        if (pending != null && !pending.isCompleted) {
            pending.complete(Unit)
        }
    }

    fun requestStop() {
        stopped = true
        continueTask()
    }

    override fun onData(text: String) {
        if (text.isEmpty()) return
        appendLog(text)
        synchronized(lock) {
            buffer.append(text)
            if (!isBusy() && buffer.length > 30000) {
                buffer.delete(0, buffer.length - 8000)
            }
        }
        val tail = bufferTail(240)
        if (Vrp.hasPromptAtEnd(tail)) {
            if (_authPrompt.value.isNotEmpty() && !Vrp.looksLikeAuthPrompt(tail)) {
                _authPrompt.value = ""
            }
        } else if (Vrp.looksLikeAuthPrompt(tail)) {
            val kind = Vrp.authKind(tail)
            if (kind.isNotEmpty() && _authPrompt.value != kind) {
                _authPrompt.value = kind
            }
        }
    }

    override fun onConnectionChange(connected: Boolean, name: String) {
        _connected.value = connected
        if (connected) {
            if (name.isNotBlank()) _deviceName.value = name
            appendLog("\n[BLE] connected: $name\n")
            _state.value = "connected"
        } else {
            _authPrompt.value = ""
            appendLog("\n[BLE] disconnected\n")
            _state.value = "idle"
        }
    }

    private fun updateBusy() {
        _busy.value = busyFlag || taskFlag
    }

    private suspend fun waitForContinue() {
        val deferred = CompletableDeferred<Unit>()
        continueDeferred = deferred
        deferred.await()
        if (continueDeferred === deferred) continueDeferred = null
    }

    private fun whitelistGate(command: String): CommandResult? {
        val check = Whitelist.check(command, settings.current.expertMode)
        if (check.allowed) return null
        systemLine("Blocked by whitelist: $command")
        return failureResult(command, "whitelist", 0)
    }

    private fun failureResult(command: String, error: String, elapsed: Long): CommandResult {
        return CommandResult(command, false, "", elapsed, 0, error)
    }

    private suspend fun performStep(step: CommandStep): CommandResult {
        val started = System.currentTimeMillis()
        synchronized(lock) { buffer.setLength(0) }
        handledMore = 0
        expectScanPos = 0
        pagingCounter = 0
        _pagingCount.value = 0
        val expert = settings.current.expertMode
        if (expert) {
            systemLine("Expert: " + Vrp.maskSecrets(step.command))
        } else {
            systemLine("$ " + Vrp.maskSecrets(step.command))
        }
        try {
            ble.write(step.command + "\r\n")
        } catch (e: Exception) {
            return failureResult(step.command, "write", System.currentTimeMillis() - started)
        }
        val deadline = started + step.timeoutMs
        if (step.expects.isNotEmpty()) {
            var expectIndex = 0
            while (expectIndex < step.expects.size) {
                val rule = step.expects[expectIndex]
                val outcome = waitForExpect(rule.match, rule.send, deadline)
                when (outcome) {
                    "timeout" -> return failureResult(
                        step.command,
                        "timeout",
                        System.currentTimeMillis() - started
                    )
                    "stopped" -> return failureResult(
                        step.command,
                        "stopped",
                        System.currentTimeMillis() - started
                    )
                    "notConnected" -> return failureResult(
                        step.command,
                        "notConnected",
                        System.currentTimeMillis() - started
                    )
                    "login" -> return failureResult(
                        step.command,
                        "login",
                        System.currentTimeMillis() - started
                    )
                    "done" -> return successOrError(step, started)
                }
                expectIndex++
            }
        }
        val promptOutcome = waitForPrompt(deadline)
        if (promptOutcome == "ok") {
            return successOrError(step, started)
        }
        val error = when (promptOutcome) {
            "stopped" -> "stopped"
            "notConnected" -> "notConnected"
            "login" -> "login"
            else -> "timeout"
        }
        return failureResult(step.command, error, System.currentTimeMillis() - started)
    }

    private fun successOrError(step: CommandStep, started: Long): CommandResult {
        val output = bufferSnapshot()
        lastOutput = output
        val vrpError = Vrp.detectVrpError(output)
        return CommandResult(
            command = step.command,
            success = vrpError.isEmpty(),
            output = output,
            elapsedMs = System.currentTimeMillis() - started,
            pages = pagingCounter,
            error = if (vrpError.isEmpty()) "" else "vrpError"
        )
    }

    private suspend fun waitForPrompt(deadline: Long): String {
        while (System.currentTimeMillis() < deadline) {
            if (stopped) return "stopped"
            if (!_connected.value) return "notConnected"
            if (_authPrompt.value.isNotEmpty()) return "login"
            handlePaging()
            if (Vrp.hasPromptAtEnd(bufferTail(1000))) return "ok"
            delay(80)
        }
        return "timeout"
    }

    private suspend fun waitForExpect(pattern: String, send: String, deadline: Long): String {
        val regex = try {
            Regex(pattern, RegexOption.IGNORE_CASE)
        } catch (e: Exception) {
            null
        }
        while (System.currentTimeMillis() < deadline) {
            if (stopped) return "stopped"
            if (!_connected.value) return "notConnected"
            if (_authPrompt.value.isNotEmpty()) return "login"
            handlePaging()
            val snapshot = bufferSnapshot()
            val tail = if (expectScanPos < snapshot.length) {
                snapshot.substring(expectScanPos)
            } else {
                ""
            }
            val matched = if (regex != null) {
                regex.containsMatchIn(tail)
            } else {
                tail.contains(pattern, ignoreCase = true)
            }
            if (matched) {
                expectScanPos = snapshot.length
                if (send.isNotEmpty()) {
                    systemLine("expect matched, input: " + send.trim())
                    try {
                        ble.write(send)
                    } catch (e: Exception) {
                        return "notConnected"
                    }
                    delay(250)
                }
                return "matched"
            }
            if (Vrp.hasPromptAtEnd(snapshot)) {
                return "done"
            }
            delay(80)
        }
        return "timeout"
    }

    private suspend fun handlePaging() {
        val snapshot = bufferSnapshot()
        if (!Vrp.hasMoreMarker(snapshot)) return
        val seen = Vrp.countMoreMarkers(snapshot)
        if (seen <= handledMore) return
        handledMore = seen
        pagingCounter++
        _pagingCount.value = pagingCounter
        try {
            ble.write(" ")
        } catch (e: Exception) {
            return
        }
        delay(120)
    }

    private suspend fun softReturn() {
        if (!_connected.value) return
        val prompt = Vrp.lastNonEmptyLine(bufferSnapshot())
        if (prompt.isEmpty() || !prompt.startsWith("[")) return
        synchronized(lock) { buffer.setLength(0) }
        try {
            ble.write("return\r\n")
        } catch (e: Exception) {
            return
        }
        val deadline = System.currentTimeMillis() + 1500
        while (System.currentTimeMillis() < deadline) {
            if (Vrp.hasPromptAtEnd(bufferTail(1000))) return
            delay(80)
        }
    }

    private fun appendLog(text: String) {
        if (text.isEmpty()) return
        val snapshot: String
        synchronized(lock) {
            rawBuilder.append(text)
            if (rawBuilder.length > MAX_LOG) {
                rawBuilder.delete(0, rawBuilder.length - KEEP_LOG)
            }
            snapshot = rawBuilder.toString()
        }
        _rawLog.value = snapshot
    }

    private fun systemLine(text: String) {
        appendLog("\n[" + Vrp.maskSecrets(text) + "]\n")
    }

    private fun bufferSnapshot(): String {
        synchronized(lock) {
            return buffer.toString()
        }
    }

    private fun bufferTail(length: Int): String {
        synchronized(lock) {
            val len = buffer.length
            if (len <= length) return buffer.toString()
            return buffer.substring(len - length)
        }
    }

    companion object {
        private const val MAX_LOG = 400000
        private const val KEEP_LOG = 260000
    }
}
