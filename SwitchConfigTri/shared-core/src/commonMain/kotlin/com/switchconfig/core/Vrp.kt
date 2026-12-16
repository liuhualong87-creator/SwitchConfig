package com.switchconfig.core

object Vrp {
    private val ANSI = Regex("\u001B\\[[0-9;?]*[ -/]*[@-~]")
    private val PROMPT = Regex("^[<\\[][A-Za-z0-9_.~-]+[>\\]]$")
    private val MORE = Regex("----\\s*More\\s*----", RegexOption.IGNORE_CASE)

    fun stripAnsi(text: String): String = ANSI.replace(text, "")

    fun normalizeNewlines(text: String): String =
        text.replace("\r\n", "\n").replace("\r", "\n")

    fun lastNonEmptyLine(text: String): String {
        val lines = normalizeNewlines(stripAnsi(text)).split("\n")
        for (i in lines.indices.reversed()) {
            val line = lines[i].trim()
            if (line.isNotEmpty()) return line
        }
        return ""
    }

    fun isPromptLine(line: String): Boolean = PROMPT.matches(line.trim())

    fun hasPromptAtEnd(text: String): Boolean = isPromptLine(lastNonEmptyLine(text))

    fun promptName(text: String): String {
        val line = lastNonEmptyLine(text)
        if (!isPromptLine(line)) return ""
        return line.substring(1, line.length - 1)
    }

    fun hasMoreMarker(text: String): Boolean = MORE.containsMatchIn(stripAnsi(text))

    fun countMoreMarkers(text: String): Int =
        MORE.findAll(stripAnsi(text)).count()

    fun looksLikeAuthPrompt(text: String): Boolean {
        val tail = text.lowercase()
        return tail.contains("username:") || tail.contains("password:") || tail.contains("login:")
    }

    fun authKind(text: String): String {
        val tail = text.lowercase()
        if (tail.lastIndexOf("username:") > tail.lastIndexOf("password:")) return "aaa"
        if (tail.contains("password:")) return "password"
        return ""
    }

    fun vrpErrorSummary(raw: String): String {
        val lines = normalizeNewlines(stripAnsi(raw)).split("\n")
        for (rawLine in lines) {
            val line = rawLine.trim()
            val lower = line.lowercase()
            if (line.isEmpty()) continue
            if (lower.startsWith("error:") || lower.startsWith("error ") ||
                lower.contains("% unrecognized") ||
                lower.contains("% wrong parameter") ||
                lower.startsWith("wrong parameter") ||
                lower.startsWith("incomplete command") ||
                lower.startsWith("too many parameters") ||
                lower.startsWith("ambiguous command") ||
                lower.startsWith("invalid input") ||
                lower.contains("conflict") ||
                lower.contains("can not find") ||
                lower.contains("cannot find") ||
                lower.contains("already exist") ||
                lower.contains("existed") ||
                lower.contains("not exist") ||
                lower.contains("permission denied")
            ) {
                return line
            }
        }
        return ""
    }

    fun detectVrpError(raw: String): String = vrpErrorSummary(raw)

    fun parseVersionInfo(raw: String): VersionInfo {
        val text = normalizeNewlines(stripAnsi(raw))
        var model = ""
        var version = ""
        val vrp = Regex("VRP\\s*\\(R\\)\\s*software[,\\s]+Version\\s+([^\\s,]+)\\s*\\(([^)]+)\\)", RegexOption.IGNORE_CASE)
            .find(text)
        if (vrp != null) {
            version = vrp.groupValues[1].trim()
            val inner = vrp.groupValues[2].trim()
            val parts = inner.split(Regex("\\s+"))
            if (parts.isNotEmpty()) model = parts[0]
            if (parts.size > 1) version = parts[1]
        }
        if (model.isEmpty()) {
            val series = Regex("\\b(?:S|CE|AC|USG|AR)\\d{3,4}[A-Z0-9-]*\\b", RegexOption.IGNORE_CASE)
                .find(text)
            if (series != null) model = series.value
        }
        if (version.isEmpty()) {
            val ver = Regex("\\bV\\d{3}R\\d{3}C\\d{2}[A-Z0-9]*\\b", RegexOption.IGNORE_CASE).find(text)
            if (ver != null) version = ver.value
        }
        return VersionInfo(model, version)
    }

    fun buildPlannedDiff(currentConfig: String, targetConfig: String): List<DiffLine> {
        val currentSet = normalizeNewlines(stripAnsi(currentConfig)).split("\n")
            .map { it.trim() }.filter { it.isNotEmpty() }.toSet()
        val targetLines = normalizeNewlines(stripAnsi(targetConfig)).split("\n")
        val result = mutableListOf<DiffLine>()
        for (raw in targetLines) {
            val line = raw.trim()
            if (line.isEmpty()) continue
            if (line == "system-view" || line == "quit" || line == "return") continue
            when {
                currentSet.contains(line) -> result.add(DiffLine("same", line))
                line.startsWith("undo ") -> result.add(DiffLine("removed", line))
                else -> result.add(DiffLine("added", line))
            }
        }
        return result
    }

    fun parseAlarmSeverity(raw: String): AlarmSummary {
        var critical = 0
        var major = 0
        var minor = 0
        var warning = 0
        for (line in normalizeNewlines(stripAnsi(raw)).lowercase().split("\n")) {
            when {
                line.contains("critical") -> critical++
                line.contains("major") -> major++
                line.contains("minor") -> minor++
                line.contains("warning") -> warning++
            }
        }
        return AlarmSummary(critical, major, minor, warning)
    }

    fun parseDdmAlerts(raw: String): List<DdmAlert> {
        val alerts = mutableListOf<DdmAlert>()
        var currentPort = ""
        for (line in normalizeNewlines(stripAnsi(raw)).split("\n")) {
            Regex("((?:GigabitEthernet|XGigabitEthernet|Eth-Trunk|GE|XGE)[0-9/.:]+)", RegexOption.IGNORE_CASE)
                .find(line)?.let { currentPort = it.value }
            val matches = Regex("-?\\d+(?:\\.\\d+)?\\s*dBm", RegexOption.IGNORE_CASE).findAll(line)
            for (match in matches) {
                val token = match.value
                val value = token.lowercase().replace("dbm", "").trim().toDoubleOrNull() ?: continue
                if (value < -25 || value > 5) {
                    alerts.add(DdmAlert(currentPort.ifEmpty { "-" }, token,
                        if (value < -25) "RX/TX power too low" else "RX/TX power too high"))
                }
            }
        }
        return alerts
    }

    fun parseApSummary(raw: String): ApSummary {
        var total = 0
        var online = 0
        var offline = 0
        val names = mutableListOf<String>()
        for (rawLine in normalizeNewlines(stripAnsi(raw)).split("\n")) {
            val line = rawLine.trim()
            if (line.isEmpty()) continue
            val lower = line.lowercase()
            if (lower.contains("ap name") || lower.contains("ap id") || lower.contains("----")) continue
            val tokens = line.split(Regex("\\s+"))
            if (tokens.size < 5) continue
            if (lower.contains("total") && lower.contains(":")) continue
            var state = ""
            for (token in tokens) {
                val t = token.lowercase()
                if (t == "nor" || t == "normal") { state = "online"; break }
                if (t == "fault" || t == "offline" || t == "down" || t == "idle") { state = "offline"; break }
            }
            if (state.isEmpty()) continue
            total++
            if (state == "online") online++ else {
                offline++
                if (names.size < 10) names.add(tokens[0])
            }
        }
        return ApSummary(total, online, offline, names)
    }

    fun parseLicenseSummary(raw: String): LicenseSummary {
        var total = 0
        var expired = 0
        var expiring = 0
        val notes = mutableListOf<String>()
        for (rawLine in normalizeNewlines(stripAnsi(raw)).split("\n")) {
            val line = rawLine.trim()
            if (line.isEmpty()) continue
            val lower = line.lowercase()
            if (lower.contains("license") && lower.contains("total")) {
                Regex("(\\d+)").find(line)?.let { total = it.groupValues[1].toIntOrNull() ?: total }
            }
            if (lower.contains("expired") && !lower.contains("not")) {
                expired++
                if (notes.size < 10) notes.add(line)
                continue
            }
            val days = Regex("(\\d+)\\s*days?\\s*(left|remaining)").find(lower)
            if (days != null) {
                val value = days.groupValues[1].toIntOrNull() ?: 0
                if (value <= 90) {
                    expiring++
                    if (notes.size < 10) notes.add(line)
                }
            }
        }
        return LicenseSummary(total, expired, expiring, notes)
    }

    fun isLocalStandby(raw: String): Boolean {
        for (line in normalizeNewlines(stripAnsi(raw)).split("\n")) {
            val lower = line.lowercase()
            if (lower.contains("standby") || lower.contains("slave")) {
                if (line.contains("*") || lower.contains("local") || lower.contains("current")) return true
            }
        }
        return false
    }

    fun cleanConfigOutput(raw: String, command: String): String {
        val lines = normalizeNewlines(stripAnsi(raw)).split("\n")
        val result = mutableListOf<String>()
        var started = false
        val cmd = command.trim()
        for (original in lines) {
            val line = original.replace(Regex("\\s+$"), "")
            val trimmed = line.trim()
            if (!started) {
                if (trimmed == cmd ||
                    (trimmed.length > cmd.length && trimmed.endsWith(cmd))
                ) {
                    continue
                }
                if (trimmed.isEmpty()) continue
                if (isPromptLine(trimmed)) continue
                if (trimmed.startsWith("display current-configuration")) continue
                if (trimmed.startsWith("Warning:") || trimmed.startsWith("Info:")) continue
                started = true
            }
            if (isPromptLine(trimmed)) continue
            if (trimmed.contains("---- More ----")) continue
            result.add(line)
        }
        while (result.isNotEmpty() && result.last().trim().isEmpty()) {
            result.removeAt(result.size - 1)
        }
        return result.joinToString("\n")
    }

    fun parseVlanPresence(raw: String, vlanId: Int): Boolean {
        val idText = vlanId.toString()
        val lines = normalizeNewlines(stripAnsi(raw)).split("\n")
        for (rawLine in lines) {
            val line = rawLine.trim()
            if (line.contains("VID") && line.contains("Status")) continue
            if (line == idText) return true
            val tokens = line.split(Regex("\\s+"))
            if (tokens.size >= 2 && tokens[0] == idText) {
                val rest = line.lowercase()
                if (rest.contains("enable") || rest.contains("disable") ||
                    rest.contains("common") || rest.contains("vlan")
                ) {
                    return true
                }
            }
        }
        return false
    }

    fun parseVlanifState(raw: String, vlanId: Int): String {
        val text = normalizeNewlines(stripAnsi(raw))
        if (!text.lowercase().contains("vlanif$vlanId")) return "missing"
        for (rawLine in text.split("\n")) {
            val line = rawLine
            val lower = line.lowercase()
            if (lower.contains("current state")) {
                val upper = line.uppercase()
                return if (upper.contains("UP") && !upper.contains("DOWN")) "up" else "down"
            }
            if (lower.contains("line protocol current state")) {
                return if (line.uppercase().contains("UP")) "up" else "down"
            }
        }
        if (text.contains("Internet Address is") || text.contains("ip address")) return "up"
        return "unknown"
    }

    fun extractIpAddress(raw: String): String {
        val text = normalizeNewlines(stripAnsi(raw))
        val slash = Regex("Internet Address is\\s+([0-9.]+)/([0-9]+)", RegexOption.IGNORE_CASE).find(text)
        if (slash != null) {
            return "${slash.groupValues[1]}/${slash.groupValues[2]}"
        }
        val space = Regex("Internet Address is\\s+([0-9.]+)\\s+([0-9.]+)", RegexOption.IGNORE_CASE).find(text)
        if (space != null) {
            return "${space.groupValues[1]} ${space.groupValues[2]}"
        }
        return ""
    }

    fun parseSshEnabled(raw: String): String {
        val text = normalizeNewlines(stripAnsi(raw)).lowercase()
        if (text.contains("stelnet server")) {
            if (text.contains("disabled") || text.contains("disable")) return "disabled"
            if (text.contains("enabled") || text.contains("enable")) return "enabled"
        }
        if (text.contains("ssh server is enabled")) return "enabled"
        if (text.contains("ssh server is disabled")) return "disabled"
        return "unknown"
    }

    fun parseVtyAuth(raw: String): String {
        val text = normalizeNewlines(stripAnsi(raw))
        for (line in text.split("\n")) {
            val lower = line.lowercase()
            if (lower.contains("authentication mode") || lower.contains("authentication-mode")) {
                return if (line.uppercase().contains("AAA")) "aaa" else "other"
            }
        }
        return "unknown"
    }

    fun countAclRules(raw: String): Int {
        val text = normalizeNewlines(stripAnsi(raw))
        var count = 0
        for (line in text.split("\n")) {
            val lower = line.trim().lowercase()
            if (lower.startsWith("rule ") || (lower.startsWith("rule") && lower.contains("permit"))) {
                count++
            }
        }
        return count
    }

    fun countSshSessions(raw: String): Int {
        val text = normalizeNewlines(stripAnsi(raw))
        var count = 0
        for (rawLine in text.split("\n")) {
            val line = rawLine.trim()
            if (line.isNotEmpty() && line.contains(":") && line.contains("+")) {
                count++
            }
        }
        return count
    }

    fun buildDiff(oldText: String, newText: String): List<DiffLine> {
        val oldLines = normalizeNewlines(oldText).split("\n")
        val newLines = normalizeNewlines(newText).split("\n")
        if (oldLines.size > 1200 || newLines.size > 1200) {
            return simpleDiff(oldLines, newLines)
        }
        val rows = oldLines.size + 1
        val cols = newLines.size + 1
        val table = IntArray(rows * cols)
        for (i in oldLines.indices.reversed()) {
            for (j in newLines.indices.reversed()) {
                table[i * cols + j] = if (oldLines[i] == newLines[j]) {
                    table[(i + 1) * cols + j + 1] + 1
                } else {
                    maxOf(table[(i + 1) * cols + j], table[i * cols + j + 1])
                }
            }
        }
        val result = mutableListOf<DiffLine>()
        var i = 0
        var j = 0
        while (i < oldLines.size && j < newLines.size) {
            if (oldLines[i] == newLines[j]) {
                result.add(DiffLine("same", oldLines[i]))
                i++
                j++
            } else if (table[(i + 1) * cols + j] >= table[i * cols + j + 1]) {
                result.add(DiffLine("removed", oldLines[i]))
                i++
            } else {
                result.add(DiffLine("added", newLines[j]))
                j++
            }
        }
        while (i < oldLines.size) {
            result.add(DiffLine("removed", oldLines[i]))
            i++
        }
        while (j < newLines.size) {
            result.add(DiffLine("added", newLines[j]))
            j++
        }
        return result
    }

    private fun simpleDiff(oldLines: List<String>, newLines: List<String>): List<DiffLine> {
        val result = mutableListOf<DiffLine>()
        val newSet = newLines.toSet()
        val oldSet = oldLines.toSet()
        for (line in oldLines) {
            if (line !in newSet) result.add(DiffLine("removed", line))
        }
        for (line in newLines) {
            if (line !in oldSet) result.add(DiffLine("added", line))
        }
        return result
    }

    fun summarizeDiff(lines: List<DiffLine>): DiffSummary {
        var added = 0
        var removed = 0
        var same = 0
        for (line in lines) {
            when (line.type) {
                "added" -> added++
                "removed" -> removed++
                else -> same++
            }
        }
        return DiffSummary(added, removed, same)
    }

    fun extractConfigCommands(configText: String): List<String> {
        val commands = mutableListOf<String>()
        for (rawLine in normalizeNewlines(configText).split("\n")) {
            val trimmed = rawLine.trim()
            if (trimmed.isEmpty()) continue
            if (trimmed.startsWith("#") || trimmed.startsWith("!")) continue
            if (trimmed.startsWith("display ") || trimmed.startsWith("screen-length")) continue
            if (trimmed.contains("---- More ----")) continue
            if (isPromptLine(trimmed)) continue
            if (trimmed == "return" || trimmed == "quit") continue
            commands.add(trimmed)
        }
        return commands
    }

    fun truncate(text: String, max: Int): String =
        if (text.length <= max) text else text.substring(0, max) + "\n…"

    fun excerptForDisplay(raw: String, max: Int): String {
        val clean = normalizeNewlines(stripAnsi(raw)).trim()
        return if (clean.length <= max) clean else clean.substring(0, max) + "\n…"
    }

    fun countLines(text: String): Int {
        if (text.isEmpty()) return 0
        return normalizeNewlines(text).split("\n").size
    }

    fun isPrivateIp(ip: String): Boolean {
        val parts = ip.trim().split(".")
        if (parts.size != 4) return false
        val a = parts[0].toIntOrNull() ?: return false
        val b = parts[1].toIntOrNull() ?: return false
        if (a == 10) return true
        if (a == 172 && b in 16..31) return true
        if (a == 192 && b == 168) return true
        if (a == 127) return true
        return false
    }

    fun validIp(ip: String): Boolean {
        val parts = ip.trim().split(".")
        if (parts.size != 4) return false
        for (part in parts) {
            if (part.isEmpty()) return false
            val value = part.toIntOrNull() ?: return false
            if (value !in 0..255) return false
        }
        return true
    }

    fun maskToWildcard(mask: String): String {
        val parts = mask.trim().split(".")
        if (parts.size != 4) return ""
        val result = mutableListOf<String>()
        for (part in parts) {
            val value = part.toIntOrNull() ?: return ""
            if (value !in 0..255) return ""
            result.add((255 - value).toString())
        }
        return result.joinToString(".")
    }

    fun maskSecrets(text: String): String {
        var masked = Regex(
            "(password\\s+(?:cipher|irreversible-cipher|simple)\\s+)(\\S+)",
            RegexOption.IGNORE_CASE
        ).replace(text, "\$1******")
        masked = Regex(
            "(local-user\\s+\\S+\\s+password\\s+cipher\\s+)(\\S+)",
            RegexOption.IGNORE_CASE
        ).replace(masked, "\$1******")
        return masked
    }
}
