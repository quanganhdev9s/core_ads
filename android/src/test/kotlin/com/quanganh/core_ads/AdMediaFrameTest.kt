package com.quanganh.core_ads

import android.view.View.MeasureSpec
import org.junit.Assert.assertEquals
import org.junit.Test

/** Chiều cao khung media ([AdMediaFrame.resolveHeight]) - phép tính của onMeasure, không cần View. */
class AdMediaFrameTest {

    private fun height(
        mode: Int,
        size: Int = 0,
        width: Int = 320,
        fixedHeight: Int = 0,
        maxHeight: Int = 0,
        heightCap: Int = 0,
    ) = AdMediaFrame.resolveHeight(mode, size, width, fixedHeight, maxHeight, heightCap)

    @Test
    fun flexibleMediaTakesTheRemainingSpaceUpToMediaHeight() {
        // Media co giãn (weight) được cấp chính xác phần còn lại của thẻ.
        assertEquals(500, height(MeasureSpec.EXACTLY, size = 500))
        // media_height_dp 300: không cao quá trần dù còn chỗ (như base: media không giãn quá cấu hình).
        assertEquals(300, height(MeasureSpec.EXACTLY, size = 500, maxHeight = 300))
        // Thiếu chỗ: media co theo phần còn lại.
        assertEquals(200, height(MeasureSpec.EXACTLY, size = 200, maxHeight = 300))
    }

    @Test
    fun naturalHeightUsesMediaHeightThen16By9() {
        // Đo tự nhiên (TemplateScaler đo cả mẫu không giới hạn): media_height_dp của style.
        assertEquals(300, height(MeasureSpec.UNSPECIFIED, fixedHeight = 300, maxHeight = 300))
        // Không đặt: 16:9 theo chiều rộng.
        assertEquals(180, height(MeasureSpec.UNSPECIFIED, width = 320))
        // AT_MOST: không quá chỗ cha cấp.
        assertEquals(150, height(MeasureSpec.AT_MOST, size = 150, fixedHeight = 300))
    }

    @Test
    fun mediaHeightCapDoesNotScaleBelowMinMedia() {
        val min = 315 // 120dp ở mật độ 2.625
        // media_height_dp 120 ở ô hẹp (tỉ lệ 0.97): giữ 120dp, không 116dp (AdMob không phân phát ad video).
        assertEquals(315, AdMediaFrame.scaledCap(315, 0.97f, min))
        // media_height_dp 160 ở tỉ lệ 0.7: 112dp < 120dp nên giữ 120dp.
        assertEquals(315, AdMediaFrame.scaledCap(420, 0.7f, min))
        // Còn trên 120dp: nhân theo tỉ lệ như phần còn lại của mẫu.
        assertEquals(399, AdMediaFrame.scaledCap(420, 0.95f, min))
        assertEquals(473, AdMediaFrame.scaledCap(315, 1.5f, min))
    }

    @Test
    fun heightCapIsTheLastLimit() {
        // Mẫu Card1 (media cao cố định) đã thu hết mức mà vẫn tràn: TemplateScaler đặt trần.
        assertEquals(105, height(MeasureSpec.EXACTLY, size = 315, heightCap = 105))
        assertEquals(105, height(MeasureSpec.EXACTLY, size = 500, maxHeight = 300, heightCap = 105))
    }
}
