package com.switchconfig.core

data class PortRow(
    val port: String,
    val linkType: String,
    val pvid: String,
    val tagged: String,
    val untagged: String,
    val description: String,
    val location: String
)

object Report {
    fun parsePortConfig(configText: String): List<PortRow> {
        val rows = mutableListOf<PortRow>()
        var port = ""
        var linkType = ""
        var pvid = ""
        var tagged = ""
        var untagged = ""
        var description = ""
        fun flush() {
            if (port.isNotEmpty()) {
                rows.add(PortRow(port, linkType, pvid, tagged, untagged, description, ""))
            }
            port = ""; linkType = ""; pvid = ""; tagged = ""; untagged = ""; description = ""
        }
        for (raw in Vrp.normalizeNewlines(Vrp.stripAnsi(configText)).split("\n")) {
            val line = raw.trim()
            if (line.isEmpty()) continue
            when {
                line.startsWith("interface ") -> {
                    flush()
                    port = line.removePrefix("interface ").trim()
                }
                line == "#" || line == "!" -> flush()
                line.startsWith("port link-type ") -> linkType = line.removePrefix("port link-type ").trim()
                line.startsWith("port default vlan ") -> pvid = line.removePrefix("port default vlan ").trim()
                line.startsWith("port trunk pvid vlan ") -> pvid = line.removePrefix("port trunk pvid vlan ").trim()
                line.startsWith("port hybrid pvid vlan ") -> pvid = line.removePrefix("port hybrid pvid vlan ").trim()
                line.startsWith("port trunk allow-pass vlan ") -> tagged = line.removePrefix("port trunk allow-pass vlan ").trim()
                line.startsWith("port hybrid tagged vlan ") -> tagged = line.removePrefix("port hybrid tagged vlan ").trim()
                line.startsWith("port hybrid untagged vlan ") -> untagged = line.removePrefix("port hybrid untagged vlan ").trim()
                line.startsWith("description ") -> description = line.removePrefix("description ").trim()
            }
        }
        flush()
        return rows
    }

    fun portsCsv(configText: String, locations: Map<String, String>, lang: String): String {
        val sb = StringBuilder("\uFEFF")
        sb.append(I18n.t(lang, "rep.port")).append(",")
            .append(I18n.t(lang, "rep.linkType")).append(",")
            .append(I18n.t(lang, "rep.pvid")).append(",")
            .append(I18n.t(lang, "rep.tagged")).append(",")
            .append(I18n.t(lang, "rep.untagged")).append(",")
            .append(I18n.t(lang, "rep.desc")).append(",")
            .append(I18n.t(lang, "rep.location")).append("\n")
        for (row in parsePortConfig(configText)) {
            val location = locations[row.port] ?: row.location
            sb.append(csv(row.port)).append(",").append(csv(row.linkType)).append(",")
                .append(csv(row.pvid)).append(",").append(csv(row.tagged)).append(",")
                .append(csv(row.untagged)).append(",").append(csv(row.description)).append(",")
                .append(csv(location)).append("\n")
        }
        return sb.toString()
    }

    private fun csv(value: String): String =
        if (value.contains(",") || value.contains("\"") || value.contains("\n"))
            "\"" + value.replace("\"", "\"\"") + "\"" else value

    fun acceptanceHtml(items: List<CheckItem>, deviceName: String, model: String,
                        version: String, operator: String, lang: String): String {
        fun esc(v: String) = v.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
        val sb = StringBuilder()
        sb.append("<!DOCTYPE html><html><head><meta charset=\"utf-8\"><title>")
            .append(esc(I18n.t(lang, "rep.title"))).append("</title>")
            .append("<style>body{font-family:-apple-system,Helvetica,Arial,sans-serif;margin:28px;color:#1d2939;}")
            .append("table{border-collapse:collapse;width:100%;margin-top:10px;}")
            .append("th,td{border:1px solid #ccd3dd;padding:6px 8px;font-size:12px;text-align:left;}")
            .append("th{background:#f2f5f9;}</style></head><body>")
        sb.append("<h1>").append(esc(I18n.t(lang, "rep.title"))).append("</h1><p>")
            .append(esc(I18n.t(lang, "rep.device"))).append(": ").append(esc(deviceName)).append("<br/>")
            .append(esc(I18n.t(lang, "rep.model"))).append(": ").append(esc(model)).append("<br/>")
            .append(esc(I18n.t(lang, "rep.version"))).append(": ").append(esc(version)).append("<br/>")
            .append(esc(I18n.t(lang, "rep.operator"))).append(": ").append(esc(operator))
            .append("</p><table><tr><th>").append(esc(I18n.t(lang, "rep.item")))
            .append("</th><th>").append(esc(I18n.t(lang, "common.status")))
            .append("</th><th>").append(esc(I18n.t(lang, "rep.detail"))).append("</th></tr>")
        for (item in items) {
            sb.append("<tr><td>").append(esc(item.key)).append("</td><td>")
                .append(esc(item.status)).append("</td><td>").append(esc(item.detailKey)).append("</td></tr>")
        }
        sb.append("</table></body></html>")
        return sb.toString()
    }
}
