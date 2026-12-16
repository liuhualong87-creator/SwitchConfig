package com.switchconfig.core

object Hashes {
    fun fnv1a(text: String): String {
        var hash = 0x811c9dc5.toInt()
        for (ch in text) {
            hash = hash xor ch.code
            hash += (hash shl 1) + (hash shl 4) + (hash shl 7) + (hash shl 8) + (hash shl 24)
        }
        val unsigned = hash.toUInt()
        return unsigned.toString(16).padStart(8, '0')
    }

    fun audit(prevHash: String, deviceId: Long, type: String, content: String,
              operator: String, time: String, result: String, remark: String): String {
        val payload = "$deviceId|$type|$content|$operator|$time|$result|$remark"
        return fnv1a(prevHash + "|" + payload)
    }
}
