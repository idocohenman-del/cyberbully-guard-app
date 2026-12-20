package com.cyberbullyguard.cyberbully_guard

import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

/** Outcome of one HTTP call. Bodies are never logged (they may echo message data). */
sealed class HttpResult {
    data class Ok(val code: Int, val body: String) : HttpResult()
    data class Error(val code: Int, val body: String) : HttpResult()
    data class Network(val cause: IOException) : HttpResult()
}

/**
 * Minimal blocking JSON-over-HTTPS client (platform HttpURLConnection, no
 * extra dependency). Call only from a background thread. Connections are
 * kept alive by the platform, so several calls in one flush share a socket
 * and one radio wake-up.
 */
class ApiClient(private val baseUrl: String, private val token: String) {

    fun post(path: String, json: String): HttpResult {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(baseUrl + path).openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = CONNECT_TIMEOUT_MS
                // The free Render instance can need ~60 s to wake from sleep.
                readTimeout = READ_TIMEOUT_MS
                doOutput = true
                useCaches = false
                setRequestProperty("Content-Type", "application/json; charset=utf-8")
                setRequestProperty("Accept", "application/json")
                setRequestProperty("Authorization", "Bearer $token")
            }
            val bytes = json.toByteArray(Charsets.UTF_8)
            conn.setFixedLengthStreamingMode(bytes.size)
            conn.outputStream.use { it.write(bytes) }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val body = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
            if (code in 200..299) HttpResult.Ok(code, body) else HttpResult.Error(code, body)
        } catch (e: IOException) {
            // Only on failure: disconnect() on success would close the keep-alive socket.
            conn?.disconnect()
            HttpResult.Network(e)
        } catch (e: RuntimeException) {
            // Malformed URL / security exceptions: treat as a network failure.
            conn?.disconnect()
            HttpResult.Network(IOException(e.javaClass.simpleName))
        }
    }

    companion object {
        const val CONNECT_TIMEOUT_MS = 15_000
        const val READ_TIMEOUT_MS = 70_000
    }
}
