package com.switchconfig.core

data class ExpectRule(
    val match: String,
    val send: String,
    val then: String
)

data class CommandStep(
    val command: String,
    val expects: List<ExpectRule>,
    val timeoutMs: Int,
    val note: String
)

data class CommandResult(
    val command: String,
    val success: Boolean,
    val output: String,
    val elapsedMs: Long,
    val pages: Int,
    val error: String
)

data class CommandOutcome(
    val success: Boolean,
    val output: String,
    val errorCode: String,
    val errorText: String
)

data class CheckItem(
    val key: String,
    val status: String,
    val detailKey: String,
    val detailArgs: List<String>,
    val raw: String
)

data class VerifySummary(
    val passCount: Int,
    val warnCount: Int,
    val failCount: Int,
    val unknownCount: Int
)

data class DiffLine(
    val type: String,
    val text: String
)

data class DiffSummary(
    val added: Int,
    val removed: Int,
    val unchanged: Int
)

data class VariableDef(
    val key: String,
    val label: String,
    val example: String,
    val defaultValue: String
)

class RenderResult(
    val text: String,
    val missing: List<String>,
    val variables: List<String>
)

class WhitelistResult(
    val allowed: Boolean,
    val expertRequired: Boolean,
    val reason: String
)

data class TemplateDefinition(
    val name: String,
    val description: String,
    val content: String,
    val variables: List<VariableDef>,
    val builtin: Boolean
)

data class DeviceModel(
    val id: String,
    val label: String,
    val family: String,
    val ifPrefix: String,
    val sshSource: String,
    val dialect: String
)

data class BuiltinTemplate(
    val id: String,
    val nameKey: String,
    val descKey: String,
    val content: String,
    val variables: List<VariableDef>,
    val verifyKind: String
)

data class VersionInfo(val model: String, val version: String)

data class AlarmSummary(val critical: Int, val major: Int, val minor: Int, val warning: Int) {
    fun total(): Int = critical + major + minor + warning
}

data class DdmAlert(val port: String, val value: String, val reason: String)

data class ApSummary(val total: Int, val online: Int, val offline: Int, val offlineNames: List<String>)

data class LicenseSummary(val total: Int, val expired: Int, val expiring: Int, val notes: List<String>)
