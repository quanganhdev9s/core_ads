package com.quanganh.core_ads

/**
 * Tỉ lệ của một mẫu native theo khung chứa, chép từ `TemplateScale` của base Android. Mọi số dp / sp của mẫu
 * ([NativeAdDesign], [NativeAdLayouts], style của config web như `cta_height_dp`) là cỡ ở khung chuẩn rộng
 * [REF_WIDTH_DP]; khung rộng / hẹp hơn thì cả mẫu to / nhỏ theo. Hàm thuần, không đụng View - [TemplateScaler] áp kết
 * quả lên cây view. Bản Dart (`TemplateScale` trong `lib/src/ads/native/template_scale.dart`) và Swift
 * (`TemplateScale.swift`) phải giữ cùng công thức.
 */
internal object TemplateScale {
    const val REF_WIDTH_DP = 360f

    /** Chiều cao chuẩn của mẫu Full (toàn màn): máy ngang / màn thấp thì mẫu nhỏ theo chiều cao. */
    const val REF_FULL_HEIGHT_DP = 640f
    const val MIN_SCALE = 0.7f
    const val MAX_SCALE = 1.5f

    /**
     * Cạnh ngắn chuẩn của thẻ cho padding viền thẻ: ở thẻ có cạnh ngắn này, padding đúng cỡ thiết kế (12dp ≈ 4%).
     * Thẻ thấp (dải ở chân màn) thì padding nhỏ theo.
     */
    const val REF_SHORT_SIDE_DP = 300f

    /** Padding viền thẻ không nhỏ hơn tỉ lệ này của cỡ thiết kế. */
    const val MIN_SPACING = 0.5f

    /** Mỗi lượt đo mà mẫu còn tràn khung thì tỉ lệ nhỏ đi ít nhất chừng này. */
    private const val SHRINK_STEP = 0.97f

    /** Mẫu chỉ to lại khi còn trống hơn chừng này của khung (nội dung thấp hơn [GROW_BELOW] × khung). */
    private const val GROW_BELOW = 0.92f

    /** Phần không co ([of] `fixedDp`) tính tối đa chừng này của khung / nội dung, để phép chia luôn có nghĩa. */
    private const val MAX_FIXED_SHARE = 0.9f

    /** Chữ không nhỏ hơn mức này dù tỉ lệ nhỏ. */
    const val MIN_TEXT_SP = 9f

    /**
     * Tỉ lệ cho khung rộng [widthDp], không to hơn tỉ lệ theo cạnh ngắn của màn [screenSmallestDp] (máy xoay ngang: dải
     * quảng cáo rộng cả màn vẫn giữ cỡ như máy dọc, không phình ra đè lên màn; tablet mới to hơn).
     * - Mẫu Full ([full]): theo cả rộng lẫn [heightDp] (lấy chiều nhỏ hơn).
     * - Mẫu thẻ trong khung cao cố định ([heightDp] != null): đo ở tỉ lệ [current] mà nội dung cao [contentHeightDp]
     *   hơn khung thì nhỏ thêm cho vừa (nội dung coi như cao theo tỉ lệ), không to hơn tỉ lệ theo chiều rộng.
     *   Phần cao [fixedDp] của nội dung không co theo tỉ lệ (media đã ở mức sàn 120dp): chỉ phần còn lại nhỏ đi.
     * Kết quả luôn trong [[minScale], [MAX_SCALE]].
     */
    fun of(
        widthDp: Float,
        screenSmallestDp: Float = Float.MAX_VALUE,
        heightDp: Float? = null,
        full: Boolean = false,
        current: Float = 1f,
        contentHeightDp: Float? = null,
        fixedDp: Float = 0f,
        minScale: Float = MIN_SCALE,
    ): Float {
        if (widthDp <= 0f) return current.coerceIn(minScale, MAX_SCALE)
        var scale = minOf(widthDp, screenSmallestDp) / REF_WIDTH_DP
        if (full && heightDp != null && heightDp > 0f) scale = minOf(scale, heightDp / REF_FULL_HEIGHT_DP)
        if (!full && heightDp != null && heightDp > 0f && contentHeightDp != null && contentHeightDp > 0f) {
            val fixed = fixedDp.coerceIn(0f, minOf(heightDp, contentHeightDp) * MAX_FIXED_SHARE)
            val fit = current * (heightDp - fixed) / (contentHeightDp - fixed)
            scale = when {
                // Còn tràn: nhỏ đi ít nhất một bước - vài phần không co theo tỉ lệ (chữ tối thiểu, chỗ chừa AdChoices)
                // làm phép chia ước thiếu.
                contentHeightDp > heightDp -> minOf(scale, fit, current * SHRINK_STEP)
                // Gần kín khung: giữ nguyên, không to lại rồi tràn rồi nhỏ lại mãi.
                contentHeightDp > heightDp * GROW_BELOW -> minOf(scale, current)
                else -> minOf(scale, fit)
            }
        }
        return scale.coerceIn(minScale, MAX_SCALE)
    }

    /**
     * Tỉ lệ cho padding viền thẻ: theo phần trăm cạnh ngắn [shortSideDp] của thẻ, không lớn hơn tỉ lệ
     * chung [scale] của mẫu, không nhỏ hơn [MIN_SPACING]. Chưa biết cạnh ngắn (≤ 0) thì dùng [scale].
     */
    fun spacing(scale: Float, shortSideDp: Float): Float {
        if (shortSideDp <= 0f) return scale
        return minOf(scale, shortSideDp / REF_SHORT_SIDE_DP).coerceAtLeast(minOf(MIN_SPACING, scale))
    }

    /** Hai tỉ lệ coi như bằng nhau (khỏi đo lại vì sai số làm tròn). */
    fun same(a: Float, b: Float): Boolean = kotlin.math.abs(a - b) < 0.02f * maxOf(a, b)

    /** Cỡ chữ (sp) sau khi nhân tỉ lệ, không nhỏ hơn [MIN_TEXT_SP] (chữ gốc nhỏ hơn mức đó thì giữ nguyên). */
    fun textSp(originSp: Float, scale: Float): Float = maxOf(originSp * scale, minOf(originSp, MIN_TEXT_SP))
}
