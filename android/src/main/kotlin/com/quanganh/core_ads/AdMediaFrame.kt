package com.quanganh.core_ads

import android.content.Context
import android.graphics.Outline
import android.view.View
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import kotlin.math.ceil

/**
 * Khung chứa `MediaView`, như `AdMediaFrame` của base Android.
 * - Chiều cao: [fixedHeight] nếu đặt (mẫu Full: 412 / 232dp), không thì 16:9 theo chiều rộng; cha cấp chiều cao
 *   chính xác (media co giãn theo weight, `match_parent`) thì lấy đúng chiều cao đó.
 * - Không cao hơn chỗ cha cấp: mẫu Full ở máy ngang mà media giữ 412dp thì tràn ra ngoài `NativeAdView`, AdMob báo
 *   "assets outside native ad view". Thiếu chỗ thì khung thấp lại, ảnh co vừa bên trong (`FIT_CENTER`).
 * - [maxHeight]: chiều cao tối đa - `media_height_dp` của style với media co giãn: media lấy phần còn lại của thẻ
 *   nhưng không cao quá số này (như base Android: media không giãn quá cấu hình). [TemplateScaler] nhân theo tỉ lệ
 *   nhưng không xuống dưới 120dp ([scaledCap]).
 * - [heightCap]: trần [TemplateScaler] đặt khi mẫu đã nhỏ hết mức mà vẫn tràn ô.
 */
internal class AdMediaFrame(context: Context) : FrameLayout(context) {

    /** Chiều cao cố định (px) thay cho 16:9; 0 = theo tỉ lệ. [TemplateScaler] nhân theo tỉ lệ của mẫu. */
    var fixedHeight = 0
        set(value) {
            if (field == value) return
            field = value
            requestLayout()
        }

    /** Chiều cao tối đa (px) ở mọi cách đo; 0 = không giới hạn. [TemplateScaler] nhân theo tỉ lệ của mẫu. */
    var maxHeight = 0
        set(value) {
            if (field == value) return
            field = value
            requestLayout()
        }

    /**
     * Trần chiều cao (px); 0 = không giới hạn. Không gọi requestLayout: [TemplateScaler] đặt giá trị này trong lượt
     * preDraw rồi tự yêu cầu đo lại. Đổi trần thì đánh dấu khung phải đo lại: media cao cố định nhận cùng một
     * MeasureSpec ở mọi lượt, View dùng lại kết quả đo cũ và bỏ qua trần mới nếu không đánh dấu.
     */
    var heightCap = 0
        set(value) {
            if (field == value) return
            field = value
            forceLayout()
        }

    /** Media co giãn theo phần còn lại của thẻ (weight), không phải cao cố định. */
    val isFlexible: Boolean
        get() = ((layoutParams as? android.widget.LinearLayout.LayoutParams)?.weight ?: 0f) > 0f

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val height = resolveHeight(
            mode = MeasureSpec.getMode(heightMeasureSpec),
            size = MeasureSpec.getSize(heightMeasureSpec),
            width = MeasureSpec.getSize(widthMeasureSpec),
            fixedHeight = fixedHeight,
            maxHeight = maxHeight,
            heightCap = heightCap,
        )
        super.onMeasure(widthMeasureSpec, MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))
    }

    companion object {
        /** Media không co dưới mức này trước khi thu nhỏ cả mẫu: cỡ tối thiểu AdMob đòi cho video. */
        const val MIN_MEDIA_DP = 120

        /** Media nhỏ nhất khi mẫu đã thu hết mức mà vẫn không vừa ô (như `LAST_RESORT_MEDIA_DP` của base). */
        const val LAST_RESORT_MEDIA_DP = 40

        /**
         * Trần `media_height_dp` ([origin] px, ở tỉ lệ 1) sau khi nhân [scale]: không dưới [minPx] (120dp) - AdMob không
         * phân phát ad video vào MediaView nhỏ hơn 120dp; trần gốc thấp hơn [minPx] thì giữ trần gốc. Chỉ khi ô không đủ
         * chỗ cả lúc mẫu đã thu hết mức thì media mới thấp hơn (lấy phần còn lại của thẻ theo weight).
         */
        fun scaledCap(origin: Int, scale: Float, minPx: Int): Int =
            maxOf((origin * scale + 0.5f).toInt(), minOf(origin, minPx))

        /**
         * Chiều cao khung (px) khi cha cấp [mode] / [size] (MeasureSpec), rộng [width]: cha cấp chính xác thì lấy đúng
         * số đó, không thì [fixedHeight] hoặc 16:9; rồi không quá chỗ cha cấp (AT_MOST), [maxHeight] và [heightCap].
         */
        fun resolveHeight(mode: Int, size: Int, width: Int, fixedHeight: Int, maxHeight: Int, heightCap: Int): Int {
            var height = when {
                mode == MeasureSpec.EXACTLY -> size
                fixedHeight > 0 -> fixedHeight
                else -> ceil(width * 9.0 / 16.0).toInt()
            }
            if (mode == MeasureSpec.AT_MOST) height = minOf(height, size)
            if (maxHeight > 0) height = minOf(height, maxHeight)
            if (heightCap > 0) height = minOf(height, heightCap)
            return height
        }

        fun find(view: View): AdMediaFrame? = when (view) {
            is AdMediaFrame -> view
            is android.view.ViewGroup ->
                (0 until view.childCount).firstNotNullOfOrNull { find(view.getChildAt(it)) }
            else -> null
        }
    }
}

/** Bo góc của icon / media; [TemplateScaler] nhân [radius] theo tỉ lệ của mẫu. */
internal class RoundedOutline(var radius: Float) : ViewOutlineProvider() {
    override fun getOutline(view: View, outline: Outline) {
        outline.setRoundRect(0, 0, view.width, view.height, radius)
    }
}
