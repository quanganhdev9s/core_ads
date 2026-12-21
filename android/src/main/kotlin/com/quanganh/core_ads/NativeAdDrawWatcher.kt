package com.quanganh.core_ads

import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.ViewTreeObserver

/**
 * Báo một lần khi [view] của native được vẽ trên màn: đã gắn vào cửa sổ, có kích thước và đang hiện.
 *
 * `AdWidget` của google_mobile_ads là platform view: lúc Flutter đã thấy ô native trong vùng nhìn thấy, view Android
 * có thể chưa gắn vào cửa sổ hoặc chưa vẽ khung đầu (chậm vài trăm ms). Dart chờ báo này rồi mới coi native là
 * `shown`, để nút Next (hay đồng hồ đếm của native toàn màn) không chạy trước lúc ad hiện ra.
 *
 * Kết quả: true = đã vẽ; false = view rời cửa sổ trước khi vẽ, hoặc quá [TIMEOUT_MS] chưa vẽ.
 */
internal class NativeAdDrawWatcher private constructor(
    private val view: View,
    private val onResult: (Boolean) -> Unit,
) : ViewTreeObserver.OnPreDrawListener, View.OnAttachStateChangeListener {
    /** Observer lúc đăng ký; view chưa gắn cửa sổ thì đây là observer tạm, gộp vào cửa sổ khi gắn. */
    private val observer: ViewTreeObserver = view.viewTreeObserver
    private var listening = false
    private var done = false
    private val timeout = Runnable { finish(false) }

    private fun start() {
        listening = true
        observer.addOnPreDrawListener(this)
        view.addOnAttachStateChangeListener(this)
        mainHandler.postDelayed(timeout, TIMEOUT_MS)
        // View đã nằm trên màn mà không có gì đổi thì cửa sổ không vẽ lại: xin một lượt vẽ.
        view.invalidate()
    }

    override fun onPreDraw(): Boolean {
        if (!done && view.width > 0 && view.height > 0 && view.isShown) {
            stopListening()
            // onPreDraw chạy ngay trước lượt vẽ: báo ở lượt sau của main thread, lúc view đã vẽ xong.
            mainHandler.post { finish(true) }
        }
        return true
    }

    override fun onViewAttachedToWindow(v: View) {
        view.invalidate()
    }

    override fun onViewDetachedFromWindow(v: View) {
        finish(false)
    }

    private fun stopListening() {
        if (!listening) return
        listening = false
        // Observer tạm đã gộp vào cửa sổ (isAlive = false): gỡ ở observer hiện tại của view.
        if (observer.isAlive) observer.removeOnPreDrawListener(this)
        else view.viewTreeObserver.removeOnPreDrawListener(this)
        view.removeOnAttachStateChangeListener(this)
        mainHandler.removeCallbacks(timeout)
    }

    private fun finish(drawn: Boolean) {
        if (done) return
        done = true
        stopListening()
        onResult(drawn)
    }

    companion object {
        /** Chờ lâu nhất; bên Dart còn tự hết giờ sớm hơn. */
        private const val TIMEOUT_MS = 5_000L

        private val mainHandler = Handler(Looper.getMainLooper())

        /** Gọi [onResult] đúng một lần, trên main thread. */
        fun await(view: View, onResult: (Boolean) -> Unit) {
            NativeAdDrawWatcher(view, onResult).start()
        }
    }
}
