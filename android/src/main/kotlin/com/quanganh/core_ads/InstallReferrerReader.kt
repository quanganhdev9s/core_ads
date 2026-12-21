package com.quanganh.core_ads

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener

/**
 * Đọc Google Play Install Referrer một lần cho Dart (`AdAudience`), như `AdAudience.readInstallReferrer` của base
 * Android. Trả map `status` (`ok` / `not_supported` / `error`) và `referrer` khi `ok`. Mọi lỗi trả `error` để lần mở
 * sau đọc lại; máy không có Play trả `not_supported`.
 */
internal object InstallReferrerReader {
    private val mainHandler = Handler(Looper.getMainLooper())

    fun read(context: Context, reply: (Map<String, Any?>) -> Unit) {
        val client = runCatching { InstallReferrerClient.newBuilder(context).build() }.getOrNull()
        if (client == null) {
            reply(mapOf("status" to "error"))
            return
        }
        var done = false
        fun finish(result: Map<String, Any?>) {
            mainHandler.post {
                if (done) return@post
                done = true
                runCatching { client.endConnection() }
                reply(result)
            }
        }
        try {
            client.startConnection(object : InstallReferrerStateListener {
                override fun onInstallReferrerSetupFinished(responseCode: Int) {
                    when (responseCode) {
                        InstallReferrerClient.InstallReferrerResponse.OK -> {
                            val referrer = runCatching { client.installReferrer.installReferrer }
                            finish(
                                if (referrer.isSuccess) mapOf("status" to "ok", "referrer" to referrer.getOrNull())
                                else mapOf("status" to "error"),
                            )
                        }
                        InstallReferrerClient.InstallReferrerResponse.FEATURE_NOT_SUPPORTED ->
                            finish(mapOf("status" to "not_supported"))
                        else -> finish(mapOf("status" to "error", "code" to responseCode))
                    }
                }

                override fun onInstallReferrerServiceDisconnected() = finish(mapOf("status" to "error"))
            })
        } catch (_: Exception) {
            finish(mapOf("status" to "error"))
        }
    }
}
