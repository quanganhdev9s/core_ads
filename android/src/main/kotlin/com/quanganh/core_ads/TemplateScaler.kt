package com.quanganh.core_ads

import android.graphics.Rect
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.widget.TextView
import androidx.core.widget.TextViewCompat
import com.google.android.libraries.ads.mobile.sdk.common.AdChoicesView
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAdView

/** Cách mẫu chiếm ô Flutter, quyết định [TemplateScaler] co giãn ra sao. */
internal enum class TemplateFit {
    /**
     * Mẫu cao cố định (Tiny, Small, Card, dải thu gọn): Dart đã nhân chiều cao ô theo cùng tỉ lệ, padding viền thẻ
     * theo tỉ lệ chung (không theo cạnh ngắn như base) để nội dung khít ô.
     */
    FIXED,

    /** Media co giãn theo phần còn lại của ô (Big, LanguageStart, Collap mở rộng). */
    FILL,

    /** Toàn màn (Full): theo cả chiều rộng lẫn chiều cao màn. */
    FULL,
}

/**
 * Cho một mẫu native co giãn theo ô Flutter, như `TemplateScaler` của base Android: trước mỗi lần vẽ so ô với tỉ lệ
 * đang áp ([TemplateScale.of]); khác thì nhân lại mọi kích thước của mẫu - cỡ view, margin, padding, cỡ tối thiểu,
 * cỡ chữ, chiều cao dòng, bo góc nền / icon / media, chiều cao media - từ giá trị gốc (lưu ở tag lần đầu, nên đo nhiều
 * lần không bị nhân chồng), rồi bỏ lượt vẽ đó để đo lại. `match_parent`, `wrap_content`, `0dp` + weight giữ nguyên.
 *
 * Khác base: ô là `NativeAdView` do Flutter cấp cỡ (không có khung `AdFitFrame`), thẻ là con đầu tiên của nó. Ô luôn
 * cao cố định: mẫu cao hơn ô thì nhỏ thêm cho vừa (media co giãn giữ tối thiểu 120dp, phần còn lại nhỏ tới
 * [TemplateScale.MIN_SCALE]); vẫn không vừa thì media co tiếp tới 40dp. Biểu tượng AdChoices giữ cỡ (SDK vẽ cỡ cố
 * định).
 *
 * Gọi ở cuối mỗi lần dựng mẫu ([NativeAdLayouts.render]), sau style và [AdChoicesCorner.reserve]: cỡ của config cũng
 * được nhân.
 */
internal object TemplateScaler {

    fun attach(root: NativeAdView, fit: TemplateFit) {
        // Mỗi lần dựng (cả thu gọn / mở rộng, chuyển ad sang placement khác) là cây view mới ở tỉ lệ 1.
        root.setTag(R.id.core_ads_scale_fit, fit)
        root.setTag(R.id.core_ads_scale, null)
        root.setTag(R.id.core_ads_spacing, null)
        root.setTag(R.id.core_ads_scale_checked, null)
        // Mẫu Full: áp ngay tỉ lệ theo cỡ màn, trước lượt đo đầu - máy ngang (cao ~400dp) mà đo ở cỡ gốc thì nút CTA bị
        // đẩy ra ngoài NativeAdView, bộ kiểm tra AdMob bắt đúng lượt đó ("assets outside native ad view").
        if (fit == TemplateFit.FULL) {
            val config = root.resources.configuration
            apply(
                root,
                TemplateScale.of(
                    widthDp = config.screenWidthDp.toFloat(),
                    screenSmallestDp = config.smallestScreenWidthDp.toFloat(),
                    heightDp = config.screenHeightDp.toFloat(),
                    full = true,
                ),
            )
        }
        if (root.getTag(R.id.core_ads_scale_listener) != null) {
            root.requestLayout()
            return
        }
        val listener = ViewTreeObserver.OnPreDrawListener { update(root) }
        root.setTag(R.id.core_ads_scale_listener, listener)
        root.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(v: View) = v.viewTreeObserver.addOnPreDrawListener(listener)
            override fun onViewDetachedFromWindow(v: View) = v.viewTreeObserver.removeOnPreDrawListener(listener)
        })
        if (root.isAttachedToWindow) root.viewTreeObserver.addOnPreDrawListener(listener)
    }

    /**
     * Tỉ lệ nhỏ nhất của mẫu cao cố định (Tiny, Small, Card, dải thu gọn). Dart đặt chiều cao ô = chiều cao thiết kế ×
     * tỉ lệ theo chiều rộng, nhưng chữ không nhỏ dưới 9sp và lề chừa AdChoices không co, nên ô hẹp (tỉ lệ ~0.7) thì nội
     * dung vẫn cao hơn ô: cho nhỏ tiếp tới mức này thay vì cắt đáy (nút CTA).
     */
    private const val FIXED_MIN_SCALE = 0.5f

    /** Chiều rộng ứng với tỉ lệ [TemplateScale.MIN_SCALE]. */
    private const val FIXED_FLOOR_WIDTH_DP = TemplateScale.MIN_SCALE * TemplateScale.REF_WIDTH_DP

    private fun minScaleOf(fit: TemplateFit) =
        if (fit == TemplateFit.FIXED) FIXED_MIN_SCALE else TemplateScale.MIN_SCALE

    /** Tỉ lệ đang áp lên [root] (1 khi chưa áp). */
    fun scaleOf(root: View): Float = root.getTag(R.id.core_ads_scale) as? Float ?: 1f

    /** Tỉ lệ padding viền thẻ đang áp lên [root] (1 khi chưa áp). */
    private fun spacingOf(root: View): Float = root.getTag(R.id.core_ads_spacing) as? Float ?: 1f

    /** true: giữ lượt vẽ. false: vừa đổi cỡ, bỏ lượt vẽ này để đo lại. */
    private fun update(root: NativeAdView): Boolean {
        val width = root.width
        val height = root.height
        val content = root.getChildAt(0)
        if (width <= 0 || height <= 0 || content == null) return true
        val current = scaleOf(root)
        // Ô và tỉ lệ không đổi từ lần xét trước: khỏi đo lại mỗi khung hình.
        val checked = Triple(width, height, current)
        if (root.getTag(R.id.core_ads_scale_checked) == checked) return true

        val density = root.resources.displayMetrics.density
        val fit = root.getTag(R.id.core_ads_scale_fit) as? TemplateFit ?: TemplateFit.FIXED
        val need = if (fit == TemplateFit.FULL) null else neededHeight(content, width, fit, density)
        val fixed = fit == TemplateFit.FIXED
        val target = TemplateScale.of(
            // Mẫu cao cố định: ô hẹp hơn mức 0.7 vẫn tính như ô ở mức đó (Dart cũng kẹp tỉ lệ chiều cao ô ở 0.7), chỉ
            // nhỏ dưới 0.7 khi nội dung còn tràn (xem FIXED_MIN_SCALE).
            widthDp = if (fixed) maxOf(width / density, FIXED_FLOOR_WIDTH_DP) else width / density,
            screenSmallestDp = root.resources.configuration.smallestScreenWidthDp.toFloat(),
            heightDp = height / density,
            full = fit == TemplateFit.FULL,
            current = current,
            contentHeightDp = need?.let { it.px / density },
            fixedDp = need?.let { it.fixedPx / density } ?: 0f,
            minScale = minScaleOf(fit),
        )
        // Padding viền thẻ theo phần trăm cạnh ngắn của ô (mẫu có media co giãn: phần bớt ra cho media); mẫu cao cố
        // định và Full theo tỉ lệ chung.
        val spacing = if (fit == TemplateFit.FILL) {
            TemplateScale.spacing(target, minOf(width, height) / density)
        } else {
            target
        }
        if (!TemplateScale.same(target, current) || !TemplateScale.same(spacing, spacingOf(root))) {
            apply(root, target, spacing)
            return false
        }
        if (need != null && !capMedia(content, need, height, current, minScaleOf(fit), density)) return false
        if (!balanceChoicesTop(root, content, fit)) return false
        root.setTag(R.id.core_ads_scale_checked, checked)
        return true
    }

    /** Chiều cao thẻ cần ở tỉ lệ hiện tại ([px]); [fixedPx]: phần không co theo tỉ lệ (media ở mức sàn). */
    private class Need(val px: Int, val fixedPx: Int, val media: AdMediaFrame?, val mediaPx: Int)

    private fun neededHeight(content: View, width: Int, fit: TemplateFit, density: Float): Need {
        val media = AdMediaFrame.find(content)
        // Đo không kèm trần media: trần chỉ là phương án cuối, không được làm mẫu tưởng là đã vừa.
        val cap = media?.heightCap ?: 0
        media?.heightCap = 0
        content.measure(
            View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED),
        )
        media?.heightCap = cap
        val measured = content.measuredHeight
        if (fit != TemplateFit.FILL || media == null || !media.isFlexible || media.visibility == View.GONE) {
            return Need(measured, 0, media, media?.measuredHeight ?: 0)
        }
        // Media co giãn: đo tự nhiên ra 16:9 (hoặc media_height_dp của style, không dưới 120dp - xem
        // [AdMediaFrame.scaledCap]), nhưng chỉ cần tối thiểu 120dp; phần đó không co theo tỉ lệ.
        val natural = media.measuredHeight
        val floor = minOf((AdMediaFrame.MIN_MEDIA_DP * density).toInt(), natural)
        return Need(measured - natural + floor, floor, media, floor)
    }

    /**
     * Mẫu đã nhỏ hết mức mà vẫn cao hơn ô: media co tiếp, tới [AdMediaFrame.LAST_RESORT_MEDIA_DP] - thà media nhỏ còn
     * hơn nút CTA, tiêu đề bị cắt ra ngoài ô. Media co giãn (kể cả media có `media_height_dp` của style: co giãn
     * có trần) tự lấy phần còn lại nên chỉ cần với media cao cố định (Card1). false = vừa đổi trần, đo lại.
     */
    private fun capMedia(content: View, need: Need, height: Int, scale: Float, minScale: Float, density: Float): Boolean {
        val media = need.media ?: return true
        val atMin = scale <= minScale + 0.01f
        val overflow = need.px - height
        var cap = if (atMin && overflow > 0 && !media.isFlexible) {
            maxOf((AdMediaFrame.LAST_RESORT_MEDIA_DP * density).toInt(), need.mediaPx - overflow)
        } else {
            0
        }
        if (cap >= need.mediaPx) cap = 0
        if (media.heightCap == cap) return true
        media.heightCap = cap
        content.requestLayout()
        return false
    }

    /**
     * Thẻ chừa góc AdChoices bằng padding trên (≥ [AdChoicesCorner.TOP_DP]) mà padding dưới mỏng hơn: hạ padding trên
     * về phía padding dưới, chừng nào góc trên trái cỡ [AdChoicesCorner.TOP_DP] vẫn chưa chạm phần tử nào - trên dưới
     * cân hơn (như `balanceChoicesTop` của base). Mẫu cao cố định giữ chiều cao thẻ: phần hạ dời xuống padding dưới,
     * nên chỉ hạ tới khi hai bên bằng nhau. Quyết một lần cho mỗi lần dựng mẫu. false = vừa đổi padding, đo lại.
     */
    private fun balanceChoicesTop(root: ViewGroup, content: View, fit: TemplateFit): Boolean {
        if (content.getTag(R.id.core_ads_choices_top) != true || content.getTag(R.id.core_ads_choices_free) != null) {
            return true
        }
        val extra = content.paddingTop - content.paddingBottom
        if (extra <= 0) {
            content.setTag(R.id.core_ads_choices_free, 0f)
            return true
        }
        val box = (AdChoicesCorner.TOP_DP * root.resources.displayMetrics.density).toInt()
        val limit = if (fit == TemplateFit.FIXED) extra / 2 else extra
        val shift = minOf(limit, roomAboveCorner(root, content, box)).coerceAtLeast(0)
        content.setTag(R.id.core_ads_choices_free, shift.toFloat() / extra)
        if (shift == 0) return true
        val bottom = if (fit == TemplateFit.FIXED) content.paddingBottom + shift else content.paddingBottom
        content.setPaddingRelative(content.paddingStart, content.paddingTop - shift, content.paddingEnd, bottom)
        return false
    }

    /**
     * Nội dung của [view] dời lên được bao nhiêu px mà chưa phần tử nào vào ô vuông [box] px ở góc trên trái [root]
     * (chỉ xét phần tử nằm trong cột của ô đó).
     */
    private fun roomAboveCorner(root: ViewGroup, view: View, box: Int): Int {
        if (view.visibility != View.VISIBLE) return Int.MAX_VALUE
        if (view is ViewGroup && view !is AdMediaFrame && view.childCount > 0) {
            return (0 until view.childCount).minOf { roomAboveCorner(root, view.getChildAt(it), box) }
        }
        if (view.width == 0 || view.height == 0) return Int.MAX_VALUE
        val rect = Rect(0, 0, view.width, view.height)
        root.offsetDescendantRectToMyCoords(view, rect)
        // Ô nằm sau phần bo góc (AdChoicesCorner.avoidRoundedCorner), không sát mép trái.
        return if (rect.left < root.getChildAt(0).paddingLeft + box && rect.right > 0) rect.top - box else Int.MAX_VALUE
    }

    /**
     * Nhân kích thước các view con của [root] với [scale] (cỡ view, chữ, bo góc, media, khoảng cách bên trong) và
     * [spacing] (padding viền thẻ), tính từ giá trị gốc. Không đụng `NativeAdView` (cỡ do ô Flutter quyết) và ô
     * AdChoices.
     */
    fun apply(root: NativeAdView, scale: Float, spacing: Float = scale) {
        root.setTag(R.id.core_ads_scale, scale)
        root.setTag(R.id.core_ads_spacing, spacing)
        val metrics = root.resources.displayMetrics
        val limits = Limits(
            choicesTopPx = (AdChoicesCorner.TOP_DP * metrics.density).toInt(),
            minTextPx = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, TemplateScale.MIN_TEXT_SP, metrics),
            fixedFit = root.getTag(R.id.core_ads_scale_fit) == TemplateFit.FIXED,
        )
        for (i in 0 until root.childCount) {
            val child = root.getChildAt(i)
            if (child is AdChoicesView) continue
            scaleTree(child, outer = i == 0, scale, spacing, limits)
        }
        root.requestLayout()
    }

    private class Limits(val choicesTopPx: Int, val minTextPx: Float, val fixedFit: Boolean)

    private fun scaleTree(view: View, outer: Boolean, scale: Float, spacing: Float, limits: Limits) {
        // Dải nút đóng của mẫu Full phải bằng nút Flutter vẽ đè, mà nút đó không co giãn theo mẫu (như base 1.1.1).
        if (view is AdChoicesView || view.id == R.id.core_ads_close_strip) return
        val origin = view.getTag(R.id.core_ads_scale_origin) as? Origin
            ?: Origin.of(view).also { view.setTag(R.id.core_ads_scale_origin, it) }
        // Chỉ padding viền thẻ theo [spacing]; khoảng cách bên trong (icon - chữ, nhãn, đệm trong nút) theo tỉ lệ
        // chung để không bị dính vào nhau.
        origin.applyTo(view, scale, if (outer) spacing else scale, limits)
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) scaleTree(view.getChildAt(i), false, scale, spacing, limits)
        }
    }

    private fun px(value: Int, scale: Float) = if (value > 0) maxOf(1, (value * scale + 0.5f).toInt()) else value

    /** Kích thước gốc (ở tỉ lệ 1) của một view. */
    private class Origin(
        val hasLayoutParams: Boolean,
        val width: Int,
        val height: Int,
        val margins: IntArray?,
        val padding: IntArray,
        val minWidth: Int,
        val minHeight: Int,
        val textPx: Float,
        val lineHeightPx: Int,
        val corner: Float,
        val outlineRadius: Float,
        val mediaFixedHeight: Int,
        val mediaMaxHeight: Int,
    ) {
        fun applyTo(view: View, scale: Float, spacing: Float, limits: Limits) {
            if (hasLayoutParams) view.layoutParams?.let { lp ->
                lp.width = px(width, scale)
                lp.height = px(height, scale)
                if (lp is ViewGroup.MarginLayoutParams && margins != null) {
                    lp.marginStart = px(margins[0], scale)
                    lp.topMargin = px(margins[1], scale)
                    lp.marginEnd = px(margins[2], scale)
                    lp.bottomMargin = px(margins[3], scale)
                    lp.leftMargin = lp.marginStart
                    lp.rightMargin = lp.marginEnd
                }
                view.layoutParams = lp
            }
            var top = px(padding[1], spacing)
            var bottom = px(padding[3], spacing)
            // Thẻ chừa góc AdChoices: padding trên giữ đủ chỗ cho biểu tượng (SDK vẽ cỡ cố định), rồi hạ bớt phần chênh
            // với padding dưới đúng tỉ lệ đã xét ở balanceChoicesTop.
            if (view.getTag(R.id.core_ads_choices_top) == true) {
                top = maxOf(top, limits.choicesTopPx)
                val lowered = view.getTag(R.id.core_ads_choices_free) as? Float ?: 0f
                val shift = (maxOf(0, top - bottom) * lowered).toInt()
                top -= shift
                if (limits.fixedFit) bottom += shift
            }
            view.setPaddingRelative(px(padding[0], spacing), top, px(padding[2], spacing), bottom)
            view.minimumWidth = px(minWidth, scale)
            view.minimumHeight = px(minHeight, scale)
            if (view is TextView && textPx > 0f) {
                // Chữ không nhỏ hơn 9sp (chữ gốc đã nhỏ hơn thì giữ nguyên).
                val size = maxOf(textPx * scale, minOf(textPx, limits.minTextPx))
                view.setTextSize(TypedValue.COMPLEX_UNIT_PX, size)
                if (lineHeightPx > 0) {
                    TextViewCompat.setLineHeight(view, maxOf(1, (lineHeightPx * size / textPx + 0.5f).toInt()))
                }
            }
            if (corner > 0f) shape(view.background)?.let {
                it.cornerRadius = corner * scale
                view.invalidateOutline()
            }
            if (outlineRadius > 0f) (view.outlineProvider as? RoundedOutline)?.let {
                it.radius = outlineRadius * scale
                view.invalidateOutline()
            }
            if (view is AdMediaFrame) {
                if (mediaMaxHeight > 0) {
                    // Media có trần (media_height_dp): nhân theo tỉ lệ nhưng không dưới 120dp.
                    val minMedia = (AdMediaFrame.MIN_MEDIA_DP * view.resources.displayMetrics.density).toInt()
                    view.maxHeight = AdMediaFrame.scaledCap(mediaMaxHeight, scale, minMedia)
                    if (mediaFixedHeight > 0) view.fixedHeight = AdMediaFrame.scaledCap(mediaFixedHeight, scale, minMedia)
                } else if (mediaFixedHeight > 0) {
                    view.fixedHeight = px(mediaFixedHeight, scale)
                }
            }
        }

        companion object {
            fun of(view: View): Origin {
                val lp = view.layoutParams
                val margin = lp as? ViewGroup.MarginLayoutParams
                // Nền mutate một lần để đổi bo góc không đụng tới drawable dùng chung của các view khác.
                val bg = view.background?.mutate()
                val text = view as? TextView
                return Origin(
                    hasLayoutParams = lp != null,
                    width = lp?.width ?: 0,
                    height = lp?.height ?: 0,
                    margins = margin?.let { intArrayOf(it.marginStart, it.topMargin, it.marginEnd, it.bottomMargin) },
                    padding = intArrayOf(view.paddingStart, view.paddingTop, view.paddingEnd, view.paddingBottom),
                    minWidth = view.minimumWidth,
                    minHeight = view.minimumHeight,
                    textPx = text?.textSize ?: 0f,
                    // Chiều cao dòng đặt riêng (nút CTA: 20dp) thì nhân theo chữ; còn lại để chữ tự quyết.
                    lineHeightPx = if (text != null && text.lineSpacingExtra != 0f) text.lineHeight else 0,
                    corner = shape(bg)?.cornerRadius ?: 0f,
                    outlineRadius = (view.outlineProvider as? RoundedOutline)?.radius ?: 0f,
                    mediaFixedHeight = (view as? AdMediaFrame)?.fixedHeight ?: 0,
                    mediaMaxHeight = (view as? AdMediaFrame)?.maxHeight ?: 0,
                )
            }
        }
    }

    /** Shape bo góc của nền: nền GradientDrawable, hoặc lớp shape trong ripple. */
    private fun shape(drawable: Drawable?): GradientDrawable? = when (drawable) {
        is GradientDrawable -> drawable
        is RippleDrawable ->
            (0 until drawable.numberOfLayers).firstNotNullOfOrNull { drawable.getDrawable(it) as? GradientDrawable }
        else -> null
    }
}
