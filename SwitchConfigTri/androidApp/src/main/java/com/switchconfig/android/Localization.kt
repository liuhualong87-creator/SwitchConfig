package com.switchconfig.android

import com.switchconfig.core.I18n

object Localization {
    private val EXTRA: Map<String, Map<String, String>> = mapOf(
        "zh" to mapOf(
            "nav.home" to "首页",
            "nav.term" to "终端",
            "nav.config" to "配置",
            "nav.templates" to "模板",
            "nav.backup" to "备份",
            "nav.more" to "更多",
            "more.title" to "更多",
            "more.subtitle" to "项目 · 巡检 · 设置",
            "more.tools" to "现场工具",
            "term.auto" to "AUTO",
            "term.hold" to "HOLD",
            "term.attempts" to "第 {0} / 3 次",
            "ble.disabled" to "蓝牙未开启",
            "ble.unsupported" to "本机不支持 BLE",
            "ble.scanFailed" to "扫描失败",
            "ble.bindTo" to "绑定到",
            "ble.selectProfileFirst" to "请先选择设备档案",
            "ble.enableHint" to "请开启蓝牙并授予权限后重试。",
            "ble.locationHint" to "Android 11 及以下扫描 BLE 需要开启定位服务。",
            "config.invalidAcl" to "ACL 编号必须为 2000-3999",
            "config.invalidWildcard" to "通配符掩码格式不正确",
            "config.secretMasked" to "预览中的密码已脱敏，下发时使用真实值",
            "dev.bindAction" to "绑定 BLE",
            "dev.cascadeWarn" to "删除项目或站点会同时删除其下设备档案，操作不可恢复。",
            "ins.tapExpand" to "点击展开原始回显",
            "common.path" to "路径",
            "common.attempts" to "尝试次数"
        ),
        "en" to mapOf(
            "nav.home" to "Home",
            "nav.term" to "Term",
            "nav.config" to "Config",
            "nav.templates" to "Tpl",
            "nav.backup" to "Backup",
            "nav.more" to "More",
            "more.title" to "More",
            "more.subtitle" to "Projects · Inspection · Settings",
            "more.tools" to "Field tools",
            "term.auto" to "AUTO",
            "term.hold" to "HOLD",
            "term.attempts" to "Attempt {0} / 3",
            "ble.disabled" to "Bluetooth is off",
            "ble.unsupported" to "BLE is not supported on this device",
            "ble.scanFailed" to "Scan failed",
            "ble.bindTo" to "Bind to",
            "ble.selectProfileFirst" to "Select a device profile first",
            "ble.enableHint" to "Enable Bluetooth and grant permissions, then retry.",
            "ble.locationHint" to "Android 11 and below require location services for BLE scanning.",
            "config.invalidAcl" to "ACL number must be 2000-3999",
            "config.invalidWildcard" to "Invalid wildcard mask",
            "config.secretMasked" to "Secrets are masked in the preview and written unmasked on deploy",
            "dev.bindAction" to "Bind BLE",
            "dev.cascadeWarn" to "Deleting a project or site also deletes its device profiles. This cannot be undone.",
            "ins.tapExpand" to "Tap to expand raw output",
            "common.path" to "Path",
            "common.attempts" to "Attempts"
        ),
        "fr" to mapOf(
            "nav.home" to "Accueil",
            "nav.term" to "Term",
            "nav.config" to "Config",
            "nav.templates" to "Modèles",
            "nav.backup" to "Sauv.",
            "nav.more" to "Plus",
            "more.title" to "Plus",
            "more.subtitle" to "Projets · Inspection · Paramètres",
            "more.tools" to "Outils terrain",
            "term.auto" to "AUTO",
            "term.hold" to "FIGÉ",
            "term.attempts" to "Tentative {0} / 3",
            "ble.disabled" to "Bluetooth désactivé",
            "ble.unsupported" to "BLE non pris en charge sur cet appareil",
            "ble.scanFailed" to "Échec de l’analyse",
            "ble.bindTo" to "Associer à",
            "ble.selectProfileFirst" to "Sélectionnez d’abord une fiche appareil",
            "ble.enableHint" to "Activez le Bluetooth et accordez les permissions, puis réessayez.",
            "ble.locationHint" to "Android 11 et antérieurs nécessitent la localisation pour scanner le BLE.",
            "config.invalidAcl" to "Le numéro ACL doit être 2000-3999",
            "config.invalidWildcard" to "Masque générique invalide",
            "config.secretMasked" to "Les secrets sont masqués dans l’aperçu et écrits en clair au déploiement",
            "dev.bindAction" to "Associer BLE",
            "dev.cascadeWarn" to "Supprimer un projet ou un site supprime aussi ses fiches appareils. Action irréversible.",
            "ins.tapExpand" to "Touchez pour développer la sortie brute",
            "common.path" to "Chemin",
            "common.attempts" to "Tentatives"
        )
    )

    fun t(lang: String, key: String): String {
        val base = I18n.t(lang, key)
        if (base != key) return base
        return EXTRA[lang]?.get(key) ?: EXTRA["en"]?.get(key) ?: key
    }

    fun tf(lang: String, key: String, vararg args: String): String {
        var text = t(lang, key)
        args.forEachIndexed { index, value ->
            text = text.replace("{" + index + "}", value)
        }
        return text
    }

    fun error(lang: String, code: String): String {
        if (code.isEmpty()) return ""
        val key = "err.$code"
        val text = t(lang, key)
        return if (text == key) code else text
    }

    fun auditLabel(lang: String, type: String): String {
        val key = "audit.$type"
        val text = t(lang, key)
        return if (text == key) type else text
    }
}

class Strings(val lang: String) {
    fun t(key: String): String = Localization.t(lang, key)

    fun tf(key: String, vararg args: String): String = Localization.tf(lang, key, *args)

    fun error(code: String): String = Localization.error(lang, code)

    fun audit(type: String): String = Localization.auditLabel(lang, type)
}
