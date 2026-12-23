package com.quanganh.core_ads

import android.content.Context
import android.graphics.Rect
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import com.google.android.libraries.ads.mobile.sdk.common.AdChoicesView
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAdView

/** Chỗ đặt biểu tượng AdChoices ("i") của một mẫu native. */
internal enum class AdChoicesSpot {
    /** Ô riêng trong hàng, cạnh nút CTA (dải Tiny1): thẻ không phải chừa góc. */
    INLINE,

    /** Góc trên trái của thẻ; phần tử đầu thẻ là media hoặc không chạm góc nên nội dung không lùi. */
    CORNER,

    /** Góc trên trái của thẻ; nội dung lùi xuống để phần tử đầu thẻ không nằm dưới biểu tượng. */
    CORNER_RESERVE,
}

/**
 * Biểu tượng AdChoices như base Android: luôn ở phía trên bên trái (trái tuyệt đối, không lật theo ngôn ngữ RTL), góc
 * trên phải để cho nút X / Next / thu gọn mà widget Flutter vẽ đè lên native. Base đặt góc qua request
 * (`setAdChoicesPlacement(TOP_LEFT)`), nhưng nhánh Next-Gen của `google_mobile_ads` không chuyển tuỳ chọn đó vào
 * request (SDK để mặc định góc trên phải), nên mẫu tự đặt [AdChoicesView]. SDK chỉ vẽ vào ô này khi ad cho phép; ad
 * khác (phần lớn ad thật) thì SDK vẽ ở góc mặc định và biểu tượng được dời về ô (xem [follow]).
 *
 * - Thẻ bo góc: ô nằm sau phần bo, trên đoạn thẳng của mép trên, thẳng hàng với nội dung thẻ. Mẫu Full không bo: ô ở
 *   sát góc.
 * - Mẫu có media ở đầu thẻ: biểu tượng đè lên góc media, nội dung không lùi.
 * - Mẫu khác: padding trên của thẻ tối thiểu [TOP_DP] để phần tử đầu thẻ không nằm dưới biểu tượng. Ô Flutter giữ nguyên
 *   chiều cao: mẫu vừa khít ô thì phần dôi ra lấy vào khoảng trống dưới cùng của thẻ (thẻ không cao quá ô, nội dung
 *   dồn xuống phần padding dưới).
 * - Dải Tiny1 (cả dải thu gọn của Collap1 / Collap3): ô AdChoices cạnh nút CTA.
 *
 * Quảng cáo test không vẽ biểu tượng này (base Android ghi như vậy, thử trên emulator cũng thế): chỉ thấy với quảng
 * cáo thật.
 */
internal object AdChoicesCorner {
    /** Cỡ ô AdChoices; SDK vẽ biểu tượng khoảng 15dp (như `ad_choices_size` của base). */
    const val SIZE_DP = 16

    /** Padding trên tối thiểu của thẻ chừa góc AdChoices (như `AdChoicesCorner.TOP_DP` của base). */
    const val TOP_DP = 16

    fun spot(template: NativeAdTemplate): AdChoicesSpot = when (template) {
        NativeAdTemplate.Tiny1,
        NativeAdTemplate.Collap1Collapsed,
        NativeAdTemplate.Collap3Collapsed -> AdChoicesSpot.INLINE
        // Phần tử đầu thẻ (hàng thông tin, nút CTA, tiêu đề) nằm ngay góc trên trái.
        NativeAdTemplate.Small1, NativeAdTemplate.Small2, NativeAdTemplate.Small3, NativeAdTemplate.Small4,
        NativeAdTemplate.Small5,
        NativeAdTemplate.Big3, NativeAdTemplate.Big5, NativeAdTemplate.Big6, NativeAdTemplate.Big7,
        NativeAdTemplate.Big8,
        NativeAdTemplate.LanguageStart2,
        NativeAdTemplate.Collap3Expanded -> AdChoicesSpot.CORNER_RESERVE
        // Media ở đầu thẻ (Big1, 2, 4, 9, LanguageStart1, Collap1Expanded, Card1); hàng đầu để trống (Collap2Expanded);
        // icon căn giữa hàng nên nằm dưới góc (Tiny2, dải thu gọn của Collap2); mẫu Full không có padding, nhãn "Ad"
        // đã dời khỏi góc.
        else -> AdChoicesSpot.CORNER
    }

    fun view(context: Context): AdChoicesView = AdChoicesView(context)

    /** Đặt [view] ở góc trên trái của [root] (trên thẻ; lớp phủ của SDK vẫn nằm trên cùng). */
    fun addToCorner(root: NativeAdView, view: AdChoicesView) {
        val size = NativeAdDesign.dp(root.context, SIZE_DP)
        // Trái tuyệt đối, kể cả ngôn ngữ RTL: nút X / Next / thu gọn của Flutter luôn ở bên phải.
        root.addView(view, FrameLayout.LayoutParams(size, size, Gravity.TOP or Gravity.LEFT))
    }

    /**
     * Giữ biểu tượng ở đúng ô [cell] của mẫu, cả khi SDK không vẽ vào ô đó.
     *
     * SDK chỉ vẽ vào `NativeAdView.adChoicesView` khi ad cho phép (`allow_pub_rendering`). Ad khác thì SDK tự tạo một
     * [AdChoicesView] phủ kín lớp trên cùng và đặt biểu tượng ở góc trên phải. Biểu tượng được dời bằng translation
     * (không đổi cây view, không đo lại, vẫn bấm được). SDK đổi cấu trúc thì biểu tượng chỉ về lại góc mặc định.
     * Gọi sau khi gắn ad; dựng lại mẫu thì thay listener cũ.
     */
    fun follow(root: NativeAdView, content: View, cell: AdChoicesView, spot: AdChoicesSpot) {
        (root.getTag(R.id.core_ads_choices_follow) as? View.OnLayoutChangeListener)
            ?.let(root::removeOnLayoutChangeListener)
        // SDK thêm biểu tượng (bất đồng bộ) hay TemplateScaler đổi cỡ đều làm root layout lại, nên chỉ cần nghe ở đây.
        val listener = View.OnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
            if (spot != AdChoicesSpot.INLINE) avoidRoundedCorner(content, cell)
            val icon = sdkIcon(root, cell) ?: return@OnLayoutChangeListener
            val from = rectIn(root, icon)
            val to = rectIn(root, cell)
            icon.translationX = to.exactCenterX() - from.exactCenterX() + cell.translationX
            icon.translationY = to.exactCenterY() - from.exactCenterY()
        }
        root.setTag(R.id.core_ads_choices_follow, listener)
        root.addOnLayoutChangeListener(listener)
    }

    /** Dời ô ở góc ra khỏi phần bo: nằm trên đoạn thẳng của mép trên, thẳng hàng với nội dung thẻ. */
    private fun avoidRoundedCorner(content: View, cell: View) {
        val radius = (content.background as? GradientDrawable)?.cornerRadius ?: 0f
        // Mẫu Full không bo góc: giữ ở góc như cũ.
        if (radius <= 0f) return
        cell.translationX = maxOf(radius, content.paddingLeft.toFloat())
    }

    /** Biểu tượng SDK tự đặt; null khi SDK đã vẽ vào [cell], hoặc chưa có biểu tượng (ad test). */
    private fun sdkIcon(view: View, cell: AdChoicesView): View? {
        if (view === cell || view !is ViewGroup) return null
        if (view is AdChoicesView) return view.getChildAt(0)
        return (0 until view.childCount).firstNotNullOfOrNull { sdkIcon(view.getChildAt(it), cell) }
    }

    /** Khung của [view] trong [root], không tính translation. */
    private fun rectIn(root: ViewGroup, view: View) =
        Rect(0, 0, view.width, view.height).also { root.offsetDescendantRectToMyCoords(view, it) }

    /** Padding dưới nhỏ nhất khi lấy bớt cho phần đã lùi (thẻ mặc định: trên 16, dưới 10). */
    const val MIN_BOTTOM_DP = 10

    /**
     * Lùi nội dung [card] xuống tối thiểu [TOP_DP]. Gọi sau khi áp style (`card_padding_dp` đã vào padding).
     * [fixedHeight]: thẻ cao theo nội dung trong ô Flutter vừa khít (Small, LanguageStart): phần lùi lấy vào padding
     * dưới (không xuống dưới [MIN_BOTTOM_DP] trừ khi vốn đã nhỏ hơn) để thẻ không cao hơn ô. Thẻ kéo đầy ô (Big,
     * Expanded) giữ padding dưới, media co lại.
     */
    fun reserve(card: View, fixedHeight: Boolean) {
        // TemplateScaler thu nhỏ mẫu thì padding trên vẫn giữ tối thiểu TOP_DP.
        card.setTag(R.id.core_ads_choices_top, true)
        val top = NativeAdDesign.dp(card.context, TOP_DP)
        val extra = top - card.paddingTop
        if (extra <= 0) return
        val bottom = if (fixedHeight) {
            maxOf(card.paddingBottom - extra, minOf(card.paddingBottom, NativeAdDesign.dp(card.context, MIN_BOTTOM_DP)))
        } else {
            card.paddingBottom
        }
        card.setPaddingRelative(card.paddingStart, top, card.paddingEnd, bottom)
    }
}
