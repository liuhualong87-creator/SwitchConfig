package com.switchconfig.android

import android.content.Context
import android.content.SharedPreferences
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class SettingsData(
    val lang: String = "zh",
    val expertMode: Boolean = false,
    val fastTimeout: Int = 2000,
    val displayTimeout: Int = 30000,
    val keygenTimeout: Int = 60000,
    val saveTimeout: Int = 15000,
    val operator: String = "engineer",
    val autoVerify: Boolean = true,
    val diffBeforeDeploy: Boolean = true,
    val autoReconnect: Boolean = true,
    val keepaliveEnabled: Boolean = false
)

class SettingsStore(context: Context) {
    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
    private val lock = Any()
    private val _state = MutableStateFlow(read())
    val state: StateFlow<SettingsData> = _state.asStateFlow()

    val current: SettingsData
        get() = _state.value

    private fun read(): SettingsData {
        val rawLang = prefs.getString(KEY_LANG, "zh") ?: "zh"
        val lang = if (rawLang == "en" || rawLang == "fr") rawLang else "zh"
        val fast = prefs.getInt(KEY_FAST, 2000).coerceIn(MIN_TIMEOUT, MAX_TIMEOUT)
        val display = prefs.getInt(KEY_DISPLAY, 30000).coerceIn(MIN_TIMEOUT, MAX_TIMEOUT)
        val keygen = prefs.getInt(KEY_KEYGEN, 60000).coerceIn(MIN_TIMEOUT, MAX_TIMEOUT)
        val save = prefs.getInt(KEY_SAVE, 15000).coerceIn(MIN_TIMEOUT, MAX_TIMEOUT)
        val operator = prefs.getString(KEY_OPERATOR, "engineer")
        return SettingsData(
            lang = lang,
            expertMode = prefs.getBoolean(KEY_EXPERT, false),
            fastTimeout = fast,
            displayTimeout = display,
            keygenTimeout = keygen,
            saveTimeout = save,
            operator = if (operator.isNullOrBlank()) "engineer" else operator.trim(),
            autoVerify = prefs.getBoolean(KEY_AUTO_VERIFY, true),
            diffBeforeDeploy = prefs.getBoolean(KEY_DIFF, true),
            autoReconnect = prefs.getBoolean(KEY_RECONNECT, true),
            keepaliveEnabled = prefs.getBoolean(KEY_KEEPALIVE, false)
        )
    }

    private fun persist(next: SettingsData) {
        prefs.edit()
            .putString(KEY_LANG, next.lang)
            .putBoolean(KEY_EXPERT, next.expertMode)
            .putInt(KEY_FAST, next.fastTimeout)
            .putInt(KEY_DISPLAY, next.displayTimeout)
            .putInt(KEY_KEYGEN, next.keygenTimeout)
            .putInt(KEY_SAVE, next.saveTimeout)
            .putString(KEY_OPERATOR, next.operator)
            .putBoolean(KEY_AUTO_VERIFY, next.autoVerify)
            .putBoolean(KEY_DIFF, next.diffBeforeDeploy)
            .putBoolean(KEY_RECONNECT, next.autoReconnect)
            .putBoolean(KEY_KEEPALIVE, next.keepaliveEnabled)
            .apply()
        _state.value = next
    }

    fun setLanguage(lang: String) {
        val normalized = if (lang == "en" || lang == "fr") lang else "zh"
        synchronized(lock) {
            persist(_state.value.copy(lang = normalized))
        }
    }

    fun setExpertMode(enabled: Boolean) {
        synchronized(lock) {
            persist(_state.value.copy(expertMode = enabled))
        }
    }

    fun setTimeouts(fastTimeout: Int, displayTimeout: Int, keygenTimeout: Int, saveTimeout: Int = 15000): Boolean {
        if (fastTimeout !in MIN_TIMEOUT..MAX_TIMEOUT) return false
        if (displayTimeout !in MIN_TIMEOUT..MAX_TIMEOUT) return false
        if (keygenTimeout !in MIN_TIMEOUT..MAX_TIMEOUT) return false
        if (saveTimeout !in MIN_TIMEOUT..MAX_TIMEOUT) return false
        synchronized(lock) {
            persist(
                _state.value.copy(
                    fastTimeout = fastTimeout,
                    displayTimeout = displayTimeout,
                    keygenTimeout = keygenTimeout,
                    saveTimeout = saveTimeout
                )
            )
        }
        return true
    }

    fun setOperator(operator: String) {
        val value = operator.trim().ifEmpty { "engineer" }
        synchronized(lock) {
            persist(_state.value.copy(operator = value))
        }
    }

    fun setAutoVerify(enabled: Boolean) {
        synchronized(lock) {
            persist(_state.value.copy(autoVerify = enabled))
        }
    }

    fun setDiffBeforeDeploy(enabled: Boolean) {
        synchronized(lock) {
            persist(_state.value.copy(diffBeforeDeploy = enabled))
        }
    }

    fun setAutoReconnect(enabled: Boolean) {
        synchronized(lock) {
            persist(_state.value.copy(autoReconnect = enabled))
        }
    }

    fun setKeepalive(enabled: Boolean) {
        synchronized(lock) {
            persist(_state.value.copy(keepaliveEnabled = enabled))
        }
    }

    fun checkpointIndex(commands: List<String>): Int {
        val saved = prefs.getString(KEY_CP_COMMANDS, null) ?: return 0
        if (saved != commands.joinToString("\n")) return 0
        return prefs.getInt(KEY_CP_INDEX, 0).coerceIn(0, commands.size)
    }

    fun saveCheckpoint(commands: List<String>, nextIndex: Int, name: String) {
        prefs.edit()
            .putString(KEY_CP_COMMANDS, commands.joinToString("\n"))
            .putInt(KEY_CP_INDEX, nextIndex)
            .putString(KEY_CP_NAME, name)
            .apply()
    }

    fun clearCheckpoint() {
        prefs.edit().remove(KEY_CP_COMMANDS).remove(KEY_CP_INDEX).remove(KEY_CP_NAME).apply()
    }

    companion object {
        const val MIN_TIMEOUT = 500
        const val MAX_TIMEOUT = 300000
        private const val PREF_NAME = "switchconfig_settings"
        private const val KEY_LANG = "lang"
        private const val KEY_EXPERT = "expertMode"
        private const val KEY_FAST = "fastTimeout"
        private const val KEY_DISPLAY = "displayTimeout"
        private const val KEY_KEYGEN = "keygenTimeout"
        private const val KEY_SAVE = "saveTimeout"
        private const val KEY_DIFF = "diffBeforeDeploy"
        private const val KEY_RECONNECT = "autoReconnect"
        private const val KEY_KEEPALIVE = "keepaliveEnabled"
        private const val KEY_CP_COMMANDS = "checkpointCommands"
        private const val KEY_CP_INDEX = "checkpointIndex"
        private const val KEY_CP_NAME = "checkpointName"
        private const val KEY_OPERATOR = "operator"
        private const val KEY_AUTO_VERIFY = "autoVerify"
    }
}
