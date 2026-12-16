package com.switchconfig.android

import android.content.Context
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object FileStore {
    fun backupsDir(context: Context): File = ensureDir(File(context.filesDir, "backups"))

    fun logsDir(context: Context): File = ensureDir(File(context.filesDir, "logs"))

    fun exportsDir(context: Context): File = ensureDir(File(context.filesDir, "exports"))

    fun safeStamp(): String {
        val format = SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US)
        return format.format(Date())
    }

    fun writeText(dir: File, fileName: String, content: String): String {
        ensureDir(dir)
        val file = File(dir, fileName)
        file.writeText(content, Charsets.UTF_8)
        return file.absolutePath
    }

    fun readText(path: String): String? {
        val file = File(path)
        if (!file.exists() || !file.isFile) return null
        return try {
            file.readText(Charsets.UTF_8)
        } catch (e: Exception) {
            null
        }
    }

    fun delete(path: String): Boolean {
        val file = File(path)
        return try {
            !file.exists() || file.delete()
        } catch (e: Exception) {
            false
        }
    }

    fun size(path: String): Long {
        val file = File(path)
        return if (file.exists()) file.length() else 0L
    }

    fun saveLog(context: Context, prefix: String, content: String): String {
        val name = prefix + "-" + safeStamp() + ".log"
        return writeText(logsDir(context), name, content)
    }

    fun saveExport(context: Context, prefix: String, extension: String, content: String): String {
        val name = prefix + "-" + safeStamp() + "." + extension
        return writeText(exportsDir(context), name, content)
    }

    private fun ensureDir(dir: File): File {
        if (!dir.exists()) dir.mkdirs()
        return dir
    }
}
