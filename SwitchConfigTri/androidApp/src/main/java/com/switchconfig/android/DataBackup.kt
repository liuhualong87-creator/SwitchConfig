package com.switchconfig.android

import android.content.Context
import android.util.Base64
import java.io.File
import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec

object DataBackup {
    private const val MAGIC = "SCDB1:"
    private const val SALT = "SwitchConfig-Offline-Backup"
    private const val DB_NAME = "switchconfig.db"

    private fun keyOf(password: String): SecretKeySpec {
        val md = MessageDigest.getInstance("SHA-256")
        val digest = md.digest((SALT + "|" + password).toByteArray(Charsets.UTF_8))
        return SecretKeySpec(digest, "AES")
    }

    private fun encrypt(plain: ByteArray, password: String): ByteArray {
        val iv = ByteArray(16)
        SecureRandom().nextBytes(iv)
        val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding")
        cipher.init(Cipher.ENCRYPT_MODE, keyOf(password), IvParameterSpec(iv))
        val body = cipher.doFinal(plain)
        return iv + body
    }

    private fun decrypt(payload: ByteArray, password: String): ByteArray {
        val iv = payload.copyOfRange(0, 16)
        val body = payload.copyOfRange(16, payload.size)
        val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding")
        cipher.init(Cipher.DECRYPT_MODE, keyOf(password), IvParameterSpec(iv))
        return cipher.doFinal(body)
    }

    fun export(context: Context, password: String): String {
        val db = SwitchDatabase.get(context)
        db.openHelper.writableDatabase.query("PRAGMA wal_checkpoint(FULL)").use { it.moveToFirst() }
        val dbFile = context.getDatabasePath(DB_NAME)
        require(dbFile.exists()) { "db missing" }
        val raw = dbFile.readBytes()
        val payload = if (password.isEmpty()) raw else {
            (MAGIC + Base64.encodeToString(encrypt(raw, password), Base64.NO_WRAP))
                .toByteArray(Charsets.UTF_8)
        }
        val name = "scdb-" + FileStore.safeStamp() + ".scdb"
        val target = File(FileStore.exportsDir(context), name)
        target.writeBytes(payload)
        return target.absolutePath
    }

    fun import(context: Context, path: String, password: String): Boolean {
        val source = File(path)
        if (!source.exists()) return false
        var bytes = source.readBytes()
        val head = String(bytes.copyOfRange(0, minOf(bytes.size, MAGIC.length)), Charsets.UTF_8)
        if (head == MAGIC) {
            if (password.isEmpty()) return false
            val encoded = String(bytes.copyOfRange(MAGIC.length, bytes.size), Charsets.UTF_8)
            bytes = decrypt(Base64.decode(encoded, Base64.NO_WRAP), password)
        }
        val dbFile = context.getDatabasePath(DB_NAME)
        dbFile.parentFile?.mkdirs()
        SwitchDatabase.closeInstance()
        dbFile.writeBytes(bytes)
        File(dbFile.path + "-wal").delete()
        File(dbFile.path + "-shm").delete()
        return true
    }
}
