package com.quanganh.core_ads

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Trạng thái mạng hai mức cho quyết định tải / chờ quảng cáo, như `NetworkState` của base Android. Gửi sang Dart
 * `{hasInternet, isOnline}` lúc bắt đầu nghe và mỗi khi mạng mặc định đổi:
 * - `hasInternet`: có mạng mặc định với `NET_CAPABILITY_INTERNET` (chắc chắn mất mạng thì sai);
 * - `isOnline`: mạng đó đã được hệ thống xác nhận ra internet (`NET_CAPABILITY_VALIDATED`); Wi-Fi không ra internet
 *   thì sai.
 * Đọc lỗi (thiếu `ACCESS_NETWORK_STATE`, dịch vụ hệ thống lỗi) thì coi là có mạng: không chặn quảng cáo chỉ vì
 * không đọc được trạng thái.
 */
internal class AdsNetworkStream(context: Context) : EventChannel.StreamHandler {
    private val manager = context.applicationContext.getSystemService(ConnectivityManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var callback: ConnectivityManager.NetworkCallback? = null
    private var last: Map<String, Boolean>? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        last = null
        emit(read())
        val cm = manager ?: return
        val cb = object : ConnectivityManager.NetworkCallback() {
            // Callback chạy trên luồng của ConnectivityManager: chuyển về main thread trước khi gửi sang Dart.
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                val state = state(caps)
                main.post { emit(state) }
            }

            // Mạng mặc định mất: báo mất mạng luôn. Không đọc lại activeNetwork ở đây: lúc này nó có thể vẫn trả mạng
            // vừa mất, Dart sẽ kẹt ở "có mạng". Có mạng mặc định mới thì onCapabilitiesChanged báo tiếp.
            override fun onLost(network: Network) {
                main.post { emit(OFFLINE) }
            }
        }
        try {
            cm.registerDefaultNetworkCallback(cb)
            callback = cb
        } catch (e: RuntimeException) {
            // Không đăng ký được (thiếu quyền, quá giới hạn callback): giữ giá trị đã gửi.
        }
    }

    override fun onCancel(arguments: Any?) {
        unregister()
        sink = null
    }

    fun dispose() {
        unregister()
        sink = null
    }

    private fun unregister() {
        val cb = callback ?: return
        callback = null
        try {
            manager?.unregisterNetworkCallback(cb)
        } catch (e: RuntimeException) {
            // Đã gỡ rồi.
        }
    }

    private fun emit(state: Map<String, Boolean>) {
        if (state == last) return
        last = state
        sink?.success(state)
    }

    /** Đọc trạng thái của mạng mặc định ngay lúc này. */
    private fun read(): Map<String, Boolean> = try {
        val cm = manager
        if (cm == null) {
            ONLINE
        } else {
            val network = cm.activeNetwork
            if (network == null) OFFLINE else state(cm.getNetworkCapabilities(network))
        }
    } catch (e: RuntimeException) {
        ONLINE
    }

    private companion object {
        val ONLINE = mapOf("hasInternet" to true, "isOnline" to true)
        val OFFLINE = mapOf("hasInternet" to false, "isOnline" to false)

        /** Có mạng mà không đọc được capability thì coi là có. */
        fun state(caps: NetworkCapabilities?): Map<String, Boolean> {
            if (caps == null) return ONLINE
            val internet = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            val validated = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
            return mapOf("hasInternet" to internet, "isOnline" to (internet && validated))
        }
    }
}
