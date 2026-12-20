package com.cyberbullyguard.cyberbully_guard

import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** One message waiting to be classified by the server. */
data class QueueItem(
    val id: String,
    val text: String,
    val app: String,
    val sender: String,
    val postedAt: Long,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("id", id).put("text", text).put("app", app)
        .put("sender", sender).put("t", postedAt)

    companion object {
        fun create(text: String, app: String, sender: String) =
            QueueItem(UUID.randomUUID().toString(), text, app, sender, System.currentTimeMillis())

        fun fromJson(o: JSONObject) = QueueItem(
            o.getString("id"), o.getString("text"), o.optString("app"),
            o.optString("sender"), o.getLong("t"),
        )
    }
}

/**
 * Outgoing messages.
 *
 * Privacy rules (children's data):
 *  - Normally items live only in memory for the few seconds before a send.
 *  - Only when a send has to wait (offline, server down, Doze) is the queue
 *    written to disk, and then encrypted with an Android Keystore AES-256-GCM
 *    key, in noBackupFilesDir (excluded from cloud backup).
 *  - The file is deleted as soon as the queue drains.
 *  - Items older than [MAX_AGE_MS] are dropped unsent; the queue is capped at
 *    [MAX_ITEMS] (oldest dropped first).
 *
 * All methods are synchronized; in practice they are called from the
 * [Pipeline] thread, plus [size] from the main thread for status.
 */
object MessageQueue {
    const val MAX_ITEMS = 200
    const val MAX_AGE_MS = 24L * 60 * 60 * 1000

    private const val FILE_NAME = "cbg_queue.bin"
    private const val KEY_ALIAS = "cbg_queue_key_v1"

    private val items = ArrayDeque<QueueItem>()
    private var restored = false

    @Synchronized fun size(): Int = items.size

    @Synchronized fun add(item: QueueItem) {
        dropExpired()
        while (items.size >= MAX_ITEMS) items.removeFirst()
        items.addLast(item)
    }

    @Synchronized fun peek(n: Int): List<QueueItem> {
        dropExpired()
        return items.take(n)
    }

    @Synchronized fun remove(ids: Collection<String>) {
        if (ids.isEmpty()) return
        val set = ids.toHashSet()
        items.removeAll { it.id in set }
    }

    @Synchronized fun clear(ctx: Context) {
        items.clear()
        file(ctx).delete()
    }

    private fun dropExpired() {
        val cutoff = System.currentTimeMillis() - MAX_AGE_MS
        items.removeAll { it.postedAt < cutoff }
    }

    private fun file(ctx: Context) = File(ctx.noBackupFilesDir, FILE_NAME)

    /** Writes the queue to disk (encrypted) if non-empty, deletes the file otherwise. */
    @Synchronized fun persist(ctx: Context) {
        dropExpired()
        val f = file(ctx)
        if (items.isEmpty() || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            // Below API 23 there is no Keystore AES: memory only, never plain disk.
            f.delete()
            return
        }
        runCatching {
            val arr = JSONArray()
            items.forEach { arr.put(it.toJson()) }
            val tmp = File(f.parentFile, "$FILE_NAME.tmp")
            tmp.writeBytes(encrypt(arr.toString().toByteArray(Charsets.UTF_8)))
            if (!tmp.renameTo(f)) {
                f.delete()
                tmp.renameTo(f)
            }
        }.onFailure { f.delete() }
    }

    /** Loads a persisted queue once per process (after a reboot or process death). */
    @Synchronized fun restoreOnce(ctx: Context) {
        if (restored) return
        restored = true
        val f = file(ctx)
        if (!f.exists()) return
        runCatching {
            val arr = JSONArray(String(decrypt(f.readBytes()), Charsets.UTF_8))
            val known = items.map { it.id }.toHashSet()
            for (i in 0 until arr.length()) {
                val item = QueueItem.fromJson(arr.getJSONObject(i))
                if (item.id !in known) items.addLast(item)
            }
            dropExpired()
        }.onFailure {
            // Corrupt or key lost (e.g. device restore): nothing to recover.
            f.delete()
        }
    }

    // ── Keystore AES-GCM ─────────────────────────────────────────────────────

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return gen.generateKey()
    }

    private fun encrypt(plain: ByteArray): ByteArray {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key())
        val iv = c.iv
        return byteArrayOf(iv.size.toByte()) + iv + c.doFinal(plain)
    }

    private fun decrypt(blob: ByteArray): ByteArray {
        val ivLen = blob[0].toInt()
        val iv = blob.copyOfRange(1, 1 + ivLen)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, iv))
        return c.doFinal(blob, 1 + ivLen, blob.size - 1 - ivLen)
    }
}
