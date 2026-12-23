package com.quanganh.core_ads

import android.content.Context
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAd
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAdView

internal enum class NativeAdTemplate(val factoryId: String) {
    Tiny1("Tiny1"), Tiny2("Tiny2"),
    Small1("Small1"), Small2("Small2"), Small3("Small3"), Small4("Small4"),
    Small5("Small5"),
    Big1("Big1"), Big2("Big2"), Big3("Big3"), Big4("Big4"), Big5("Big5"),
    Big6("Big6"), Big7("Big7"), Big8("Big8"), Big9("Big9"),
    LanguageStart1("LanguageStart1"), LanguageStart2("LanguageStart2"),
    Full1("Full1"), Full2("Full2"), Full3("Full3"), Full4("Full4"), Full5("Full5"),
    Collap1Expanded("Collap1Expanded"), Collap1Collapsed("Collap1Collapsed"),
    Collap2Expanded("Collap2Expanded"), Collap2Collapsed("Collap2Collapsed"),
    Collap3Expanded("Collap3Expanded"), Collap3Collapsed("Collap3Collapsed"),
    Card1("Card1"),
    ;

    /** Cách mẫu chiếm ô Flutter (xem [TemplateFit]). */
    val fit: TemplateFit
        get() = when {
            name.startsWith("Full") -> TemplateFit.FULL
            name.startsWith("Big") || name.startsWith("LanguageStart") || name.endsWith("Expanded") -> TemplateFit.FILL
            else -> TemplateFit.FIXED
        }
}

/** Composes the same ad assets into the Android Figma variants. */
internal class NativeAdLayouts(private val context: Context) {
    private fun dp(value: Int) = NativeAdDesign.dp(context, value)
    private fun match(height: Int = ViewGroup.LayoutParams.WRAP_CONTENT) =
        LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, height)
    private fun gap(value: Int = NativeAdDesign.itemGap) = View(context).apply {
        layoutParams = match(dp(value))
    }

    fun build(template: NativeAdTemplate, ad: NativeAd, placementKey: String? = null, style: NativeAdStyle? = null): NativeAdView {
        val root = NativeAdView(context)
        render(root, template, ad, placementKey, style)
        return root
    }

    fun render(root: NativeAdView, template: NativeAdTemplate, ad: NativeAd, placementKey: String? = null, style: NativeAdStyle? = null) {
        root.removeAllViews()
        val dark = template == NativeAdTemplate.Full2 || template == NativeAdTemplate.Full4
        val elements = NativeAdElements(context, ad, dark)
        val content = when (template) {
            NativeAdTemplate.Tiny1 -> tiny(elements, circle = false)
            NativeAdTemplate.Tiny2 -> tiny(elements, circle = true)
            NativeAdTemplate.Collap1Collapsed -> collap1Collapsed(elements)
            NativeAdTemplate.Collap2Collapsed -> collap2Collapsed(elements)
            NativeAdTemplate.Collap3Collapsed -> collap3Collapsed(elements)
            NativeAdTemplate.Small1 -> small(elements, 1)
            NativeAdTemplate.Small2 -> small(elements, 2)
            NativeAdTemplate.Small3 -> small(elements, 3)
            NativeAdTemplate.Small4 -> small(elements, 4)
            NativeAdTemplate.Small5 -> small(elements, 5)
            NativeAdTemplate.Big1 -> big(elements, 1)
            NativeAdTemplate.Big2 -> big(elements, 2)
            NativeAdTemplate.Big3 -> big(elements, 3)
            NativeAdTemplate.Big4 -> big(elements, 4)
            NativeAdTemplate.Collap1Expanded -> collap1Expanded(elements)
            NativeAdTemplate.Big5 -> big(elements, 5)
            NativeAdTemplate.Big6 -> big(elements, 6)
            NativeAdTemplate.Big7 -> big(elements, 7)
            NativeAdTemplate.Big8 -> big(elements, 8)
            NativeAdTemplate.Big9 -> big(elements, 9)
            NativeAdTemplate.LanguageStart1 -> languageStart(elements, 1)
            NativeAdTemplate.LanguageStart2 -> languageStart(elements, 2)
            NativeAdTemplate.Full1 -> full(elements, 1)
            NativeAdTemplate.Full2 -> full(elements, 2)
            NativeAdTemplate.Full3 -> full(elements, 3)
            NativeAdTemplate.Full4 -> full(elements, 4)
            NativeAdTemplate.Full5 -> full(elements, 5)
            NativeAdTemplate.Collap2Expanded -> collapsible(elements, 2)
            NativeAdTemplate.Collap3Expanded -> collapsible(elements, 3)
            NativeAdTemplate.Card1 -> card(elements)
        }
        val fit = template.fit
        // Thẻ luôn kín ô: mẫu cao cố định mà ô cao hơn nội dung (ô do app đặt, hoặc mẫu vừa nhỏ thêm cho vừa ô) thì
        // nội dung nằm giữa, viền thẻ vẫn trùng ô.
        if (fit == TemplateFit.FIXED) content.gravity = Gravity.CENTER_VERTICAL
        root.addView(content, ViewGroup.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT,
        ))
        // AdChoices ở góc trên trái (xem AdChoicesCorner); dải Tiny1 đã có ô riêng cạnh CTA (tiny()). Ô phải gán cho
        // NativeAdView trước khi gắn ad (bind).
        val spot = AdChoicesCorner.spot(template)
        if (spot != AdChoicesSpot.INLINE) AdChoicesCorner.addToCorner(root, elements.adChoices())
        elements.bind(root)
        style?.apply(context, root, template)
        // Sau style: card_padding_dp đã vào padding của thẻ, chừa góc không bị style ghi đè.
        if (spot == AdChoicesSpot.CORNER_RESERVE) {
            AdChoicesCorner.reserve(content, fixedHeight = fit == TemplateFit.FIXED)
        }
        AdChoicesCorner.follow(root, content, elements.adChoices(), spot)
        // Cuối cùng: cả mẫu (kể cả cỡ của style) co giãn theo ô.
        TemplateScaler.attach(root, fit)
    }

    /** Media trong [AdMediaFrame]: 16:9 theo chiều rộng, hoặc cao [fixedHeight] dp. */
    private fun media(elements: NativeAdElements, fixedHeight: Int = 0): AdMediaFrame =
        AdMediaFrame(context).apply {
            if (fixedHeight > 0) this.fixedHeight = dp(fixedHeight)
            addView(elements.media(), FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ))
        }

    private fun flexibleMediaParams() = match(0).apply { weight = 1f }

    private fun languageStart(
        elements: NativeAdElements,
        variant: Int,
    ) = NativeAdDesign.card(context).apply {
        val button = elements.cta() as TextView
        if (variant == 2) {
            button.background = NativeAdDesign.background(context, NativeAdDesign.languageStartUnselectedCta, NativeAdDesign.buttonRadius)
            addView(button, match(dp(NativeAdDesign.buttonHeight)))
            addView(gap())
        }
        addView(media(elements), flexibleMediaParams())
        addView(gap())
        addView(elements.infoRow(
            iconSize = NativeAdDesign.iconSmall,
            badgeInTitle = false,
            meta = MetaStyle.BADGE_STARS_FREE,
        ), match())
        if (variant == 1) {
            addView(gap())
            addView(FrameLayout(context).apply {
                addView(button, FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    dp(NativeAdDesign.buttonHeight),
                    Gravity.END or Gravity.CENTER_VERTICAL,
                ))
            }, match(dp(NativeAdDesign.buttonHeight)))
        }
    }

    private fun big(elements: NativeAdElements, variant: Int) =
        NativeAdDesign.card(context).apply {
            when (variant) {
                1, 2, 4, 9 -> addView(media(elements), flexibleMediaParams())
                3 -> {
                    addView(elements.infoRow(meta = MetaStyle.NONE), match())
                    addView(gap())
                    addView(media(elements), flexibleMediaParams())
                }
                5, 6, 8 -> {
                    addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
                    addView(gap())
                    addView(media(elements), flexibleMediaParams())
                }
                7 -> {
                    addView(elements.textColumn(showBody = false), match())
                    addView(gap())
                    addView(media(elements), flexibleMediaParams())
                }
            }
            addView(gap())
            when (variant) {
                1 -> {
                    addView(elements.infoRow(meta = MetaStyle.STARS), match())
                    addView(gap())
                    addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
                }
                2 -> addView(infoWithButton(elements), match())
                3, 7 -> addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
                4 -> {
                    addView(elements.infoRow(
                        badgeInTitle = false, meta = MetaStyle.BADGE,
                    ), match())
                    addView(gap())
                    addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
                }
                5, 6 -> addView(elements.infoRow(
                    badgeInTitle = false, meta = MetaStyle.BADGE_STARS_FREE,
                    bodyBeforeMeta = variant == 6,
                ), match())
                8 -> addView(elements.textColumn(showBody = false), match())
                9 -> addView(titleAndButton(elements), match(dp(NativeAdDesign.buttonHeight)))
            }
        }

    private fun small(elements: NativeAdElements, variant: Int) =
        NativeAdDesign.card(context).apply {
            when (variant) {
                1 -> {
                    addView(elements.infoRow(meta = MetaStyle.STARS), match())
                    addView(gap())
                    addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
                }
                2 -> {
                    addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
                    addView(gap())
                    addView(elements.infoRow(
                        badgeInTitle = false, meta = MetaStyle.BADGE,
                    ), match())
                }
                3 -> addView(LinearLayout(context).apply {
                    orientation = LinearLayout.HORIZONTAL
                    addView(elements.icon(NativeAdDesign.iconLarge), LinearLayout.LayoutParams(
                        dp(NativeAdDesign.iconLarge), dp(NativeAdDesign.iconLarge),
                    ).apply { marginEnd = dp(NativeAdDesign.itemGap) })
                    addView(LinearLayout(context).apply {
                        orientation = LinearLayout.VERTICAL
                        addView(elements.textColumn(bodyLines = 2), match())
                        addView(gap())
                        addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
                    }, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
                }, match())
                4 -> {
                    addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
                    addView(gap())
                    addView(elements.infoRow(), match())
                }
                // Small5: phần tử như Small3 nhưng icon bên phải, CTA cao 40 ôm theo chữ.
                // Nội dung cao 13 + (54 + 8 + 40) + 13 = 128; ô Flutter 130 (bằng Small4).
                5 -> addView(LinearLayout(context).apply {
                    orientation = LinearLayout.HORIZONTAL
                    addView(LinearLayout(context).apply {
                        orientation = LinearLayout.VERTICAL
                        addView(elements.textColumn(bodyLines = 2), match())
                        addView(gap())
                        addView(elements.cta(), LinearLayout.LayoutParams(
                            ViewGroup.LayoutParams.WRAP_CONTENT,
                            dp(NativeAdDesign.smallButtonHeight),
                        ))
                    }, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
                    addView(elements.icon(NativeAdDesign.iconLarge), LinearLayout.LayoutParams(
                        dp(NativeAdDesign.iconLarge), dp(NativeAdDesign.iconLarge),
                    ).apply { marginStart = dp(NativeAdDesign.itemGap) })
                }, match())
            }
        }

    private fun tiny(elements: NativeAdElements, circle: Boolean) =
        NativeAdDesign.card(context).apply {
            if (circle) {
                // Match the Flutter 74 dp slot after each dp value is rounded to pixels.
                val verticalSpace = dp(NativeAdDesign.tiny2Height) - dp(NativeAdDesign.buttonHeight)
                val topInset = verticalSpace / 2
                setPadding(paddingLeft, topInset, paddingRight, verticalSpace - topInset)
            }
            addView(CtaWidthRow(context).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                addView(elements.icon(NativeAdDesign.iconSmall), LinearLayout.LayoutParams(
                    dp(NativeAdDesign.iconSmall), dp(NativeAdDesign.iconSmall),
                ).apply { marginEnd = dp(NativeAdDesign.itemGap) })
                addView(elements.textColumn(
                    meta = MetaStyle.NONE, bodyLines = if (circle) 1 else 2,
                ), LinearLayout.LayoutParams(
                    0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f,
                ))
                // Dải Tiny1 (cả dải thu gọn của Collap1 / Collap3): ô AdChoices cạnh nút CTA, sát mép trên như base;
                // Tiny2 dùng góc thẻ (AdChoicesCorner).
                if (!circle) addView(elements.adChoices(), LinearLayout.LayoutParams(
                    dp(AdChoicesCorner.SIZE_DP), dp(AdChoicesCorner.SIZE_DP),
                ).apply {
                    gravity = Gravity.TOP
                    marginStart = dp(NativeAdDesign.itemGap)
                })
                val button = elements.cta(circle)
                constrainedCta = button as? TextView
                addView(button, LinearLayout.LayoutParams(
                    if (circle) dp(48) else ViewGroup.LayoutParams.WRAP_CONTENT,
                    dp(NativeAdDesign.buttonHeight),
                ).apply { marginStart = dp(if (circle) NativeAdDesign.itemGap else 4) })
            }, match(dp(if (circle) 48 else 54)))
        }

    private fun collapsible(elements: NativeAdElements, variant: Int) =
        NativeAdDesign.card(context).apply {
            // The Flutter AdsCollapsibleNative widget owns the collapse interaction.
            if (variant == 3) {
                addView(elements.textColumn(showBody = false).apply {
                    setPadding(0, 0, dp(40), 0)
                }, match(dp(28)))
            } else {
                addView(View(context), match(dp(28)))
            }
            addView(gap())
            if (variant == 2) {
                addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
                addView(gap())
            }
            addView(media(elements), flexibleMediaParams())
            addView(gap())
            if (variant == 2) addView(elements.infoRow(
                badgeInTitle = false, meta = MetaStyle.BADGE_STARS_FREE,
            ), match())
            else addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
        }

    // Collap1 theo Figma: media / icon | tiêu đề, [Ad] sao FREE, mô tả / CTA rộng hết.
    private fun collap1Expanded(elements: NativeAdElements) =
        NativeAdDesign.card(context).apply {
            addView(media(elements), flexibleMediaParams())
            addView(gap())
            addView(elements.infoRow(
                badgeInTitle = false,
                meta = MetaStyle.BADGE_STARS_FREE,
            ), match())
            addView(gap())
            addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
        }

    private fun collap1Collapsed(elements: NativeAdElements) = tiny(elements, circle = false)
    private fun collap2Collapsed(elements: NativeAdElements) = tiny(elements, circle = true)
    private fun collap3Collapsed(elements: NativeAdElements) = tiny(elements, circle = false)

    private fun full(elements: NativeAdElements, variant: Int) =
        NativeAdDesign.card(
            context,
            dark = variant == 2 || variant == 4,
            padded = false,
            fullScreen = true,
        ).apply {
            addView(closeStrip(variant), match(dp(NativeAdDesign.fullCloseStrip)))
            val mediaArea = FrameLayout(context)
            // Media cao 412 / 232dp căn giữa vùng media, nhưng không cao hơn vùng đó (máy ngang, màn thấp): không tràn
            // ra ngoài NativeAdView (xem AdMediaFrame).
            val media = media(elements, fixedHeight = when (variant) {
                1, 5 -> 412
                2 -> 0
                else -> 232
            })
            if (variant == 2 || variant == 4) {
                // FIT_CENTER leaves unused space inside MediaView around the ad image.
                // Keep that space the same color as the dark full-screen panel.
                media.getChildAt(0).background = NativeAdDesign.background(
                    context, NativeAdDesign.darkBackground, NativeAdDesign.mediaRadius,
                )
            }
            mediaArea.addView(media, FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                if (variant == 2) ViewGroup.LayoutParams.MATCH_PARENT else ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            ))
            addView(mediaArea, LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f,
            ))
            addView(LinearLayout(context).apply {
                orientation = LinearLayout.VERTICAL
                val padding = dp(16)
                setPadding(padding, padding, padding, padding)
                val info = elements.infoRow(
                    meta = if (variant == 1 || variant == 5) MetaStyle.STARS
                           else MetaStyle.NONE,
                    badgeInTitle = variant == 1 || variant == 5,
                ).apply { minimumHeight = dp(if (variant == 1 || variant == 5) 56 else 48) }
                addView(info, match())
                addView(gap(12))
                addView(elements.cta(), match(dp(NativeAdDesign.buttonHeight)))
            }, match(dp(if (variant == 1 || variant == 5) 148 else 140)))
        }

    /**
     * Dải trên cùng mẫu Full (base 1.1.1 `ad_close_strip`): chỗ của nút X / Next / đếm ngược mà widget Flutter vẽ đè ở
     * góc trên phải, để nút không nằm trên phần tử quảng cáo nào; media bắt đầu dưới dải. Full2–4 đặt nhãn Ad trong
     * dải, giữa theo chiều dọc (AdChoices ở góc trên trái của dải). [TemplateScaler] không co giãn dải này.
     */
    private fun closeStrip(variant: Int) = FrameLayout(context).apply {
        id = R.id.core_ads_close_strip
        val padding = dp(NativeAdDesign.cardPadding)
        setPadding(padding, 0, padding, 0)
        if (variant in 2..4) addView(
            NativeAdDesign.badge(context), FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                dp(NativeAdDesign.badgeHeight),
                Gravity.START or Gravity.CENTER_VERTICAL,
                // Full2 của base lùi nhãn 20dp sau padding (cách mép 32dp).
            ).apply { marginStart = dp(if (variant == 2) 20 else 0) },
        )
    }

    private fun card(elements: NativeAdElements) =
        NativeAdDesign.card(context).apply {
            addView(media(elements), match(dp(NativeAdDesign.cardMediaHeight)))
            addView(gap())
            addView(titleAndButton(elements), match(dp(NativeAdDesign.buttonHeight)))
        }

    /**
     * Big2: icon | [Ad] tiêu đề / sao / mô tả 2 dòng, CTA thấp ([NativeAdDesign.smallButtonHeight]) bên phải cùng
     * hàng, giữa theo chiều dọc. Hàng cao 20 + 2 + 14 + 2 + 32 = 70.
     */
    private fun infoWithButton(elements: NativeAdElements) =
        CtaWidthRow(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            addView(elements.infoRow(meta = MetaStyle.STARS, bodyLines = 2), LinearLayout.LayoutParams(
                0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f,
            ))
            val button = elements.cta()
            constrainedCta = button as? TextView
            addView(button, LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, dp(NativeAdDesign.smallButtonHeight),
            ).apply { marginStart = dp(NativeAdDesign.itemGap) })
        }

    private fun titleAndButton(elements: NativeAdElements) =
        CtaWidthRow(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            addView(elements.textColumn(showBody = false), LinearLayout.LayoutParams(
                0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f,
            ))
            val button = elements.cta()
            constrainedCta = button as? TextView
            addView(button, LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, dp(NativeAdDesign.buttonHeight),
            ).apply { marginStart = dp(NativeAdDesign.itemGap) })
        }
}

private class CtaWidthRow(context: Context) : LinearLayout(context) {
    var constrainedCta: TextView? = null

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        if (MeasureSpec.getMode(widthMeasureSpec) != MeasureSpec.UNSPECIFIED) {
            constrainedCta?.maxWidth = MeasureSpec.getSize(widthMeasureSpec) / 3
        }
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
    }
}
