package com.quanganh.core_ads

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TemplateScaleTest {

    @Test
    fun cardScalesWithSlotWidth() {
        assertEquals(1f, TemplateScale.of(360f), 0.001f)
        assertEquals(328f / 360f, TemplateScale.of(328f), 0.001f) // máy 360dp, khung trừ lề 16dp
        assertEquals(411f / 360f, TemplateScale.of(411f), 0.001f) // máy to
    }

    @Test
    fun landscapeStripKeepsThePortraitSize() {
        // Máy 360dp xoay ngang: dải đáy rộng 640dp vẫn tỉ lệ 1.
        assertEquals(1f, TemplateScale.of(640f, screenSmallestDp = 360f), 0.001f)
        // Tablet sw600: to hơn.
        assertEquals(TemplateScale.MAX_SCALE, TemplateScale.of(900f, screenSmallestDp = 600f), 0.001f)
    }

    @Test
    fun scaleIsClampedAtBothEnds() {
        assertEquals(TemplateScale.MIN_SCALE, TemplateScale.of(192f), 0.001f) // ô cố định nhỏ (192dp)
        assertEquals(TemplateScale.MAX_SCALE, TemplateScale.of(800f), 0.001f) // tablet
    }

    @Test
    fun fixedHeightSlotShrinksTheTemplateUntilItFits() {
        // Ô 72dp, ở tỉ lệ 1 nội dung cao 80dp: nhỏ còn 0,9.
        assertEquals(0.9f, TemplateScale.of(360f, heightDp = 72f, current = 1f, contentHeightDp = 80f), 0.001f)
        // Vừa rồi thì không to hơn tỉ lệ theo chiều rộng.
        assertEquals(312f / 360f, TemplateScale.of(312f, heightDp = 96f, current = 0.8f, contentHeightDp = 60f), 0.001f)
        // Thiếu chỗ quá nhiều thì dừng ở mức sàn.
        assertEquals(TemplateScale.MIN_SCALE, TemplateScale.of(312f, heightDp = 40f, current = 1f, contentHeightDp = 120f), 0.001f)
    }

    @Test
    fun fullTemplateFollowsTheSmallerSide() {
        assertEquals(1f, TemplateScale.of(360f, heightDp = 720f, full = true), 0.001f)
        // Máy ngang 732×360dp: theo chiều cao.
        assertEquals(TemplateScale.MIN_SCALE, TemplateScale.of(732f, heightDp = 360f, full = true), 0.001f)
        assertEquals(500f / 640f, TemplateScale.of(732f, heightDp = 500f, full = true), 0.001f)
    }

    @Test
    fun textNeverGoesBelowTheFloor() {
        assertEquals(10.5f, TemplateScale.textSp(15f, 0.7f), 0.001f)
        assertEquals(TemplateScale.MIN_TEXT_SP, TemplateScale.textSp(10f, 0.7f), 0.001f)
        assertEquals(8f, TemplateScale.textSp(8f, 0.7f), 0.001f) // chữ gốc đã nhỏ hơn mức sàn: giữ nguyên
        assertEquals(15f, TemplateScale.textSp(10f, 1.5f), 0.001f)
    }

    @Test
    fun spacingFollowsTheCardsShortSide() {
        assertEquals(1f, TemplateScale.spacing(1f, 300f), 0.001f) // thẻ to: padding đúng thiết kế
        assertEquals(240f / 300f, TemplateScale.spacing(1f, 240f), 0.001f)
        assertEquals(TemplateScale.MIN_SPACING, TemplateScale.spacing(1f, 84f), 0.001f) // dải 84dp ở chân màn
        assertEquals(0.7f, TemplateScale.spacing(0.7f, 600f), 0.001f) // không lớn hơn tỉ lệ chung
        assertEquals(TemplateScale.MIN_SPACING, TemplateScale.spacing(1f, 40f), 0.001f)
        assertEquals(0.9f, TemplateScale.spacing(0.9f, 0f), 0.001f) // chưa đo
    }

    @Test
    fun nearlyEqualScalesCountAsSame() {
        assertTrue(TemplateScale.same(1f, 1.01f))
        assertFalse(TemplateScale.same(1f, 1.1f))
    }

    @Test
    fun `phần không co (media ở mức sàn) không bị tính vào phần thu nhỏ`() {
        // Ô cố định cao 204dp, nội dung 238dp trong đó media 120dp không co: phần còn lại 118dp phải còn 84dp.
        val scale = TemplateScale.of(192f, heightDp = 204f, current = 0.7f, contentHeightDp = 238f, fixedDp = 120f, minScale = 0.45f)
        assertEquals(0.7f * 84f / 118f, scale, 0.001f)
    }

    @Test
    fun `còn tràn một chút thì vẫn nhỏ đi một bước`() {
        assertEquals(0.6f * 0.97f, TemplateScale.of(360f, heightDp = 204f, current = 0.6f, contentHeightDp = 205f, minScale = 0.45f), 0.001f)
    }

    @Test
    fun `gần kín khung thì giữ tỉ lệ, còn trống nhiều mới to lại`() {
        assertEquals(0.6f, TemplateScale.of(360f, heightDp = 204f, current = 0.6f, contentHeightDp = 200f, minScale = 0.45f), 0.001f)
        assertEquals(192f / 360f, TemplateScale.of(192f, heightDp = 300f, current = 0.45f, contentHeightDp = 200f, minScale = 0.45f), 0.001f)
    }

    @Test
    fun `không nhỏ hơn minScale của khung`() {
        assertEquals(0.45f, TemplateScale.of(192f, heightDp = 100f, current = 0.6f, contentHeightDp = 300f, minScale = 0.45f), 0.001f)
    }
}
