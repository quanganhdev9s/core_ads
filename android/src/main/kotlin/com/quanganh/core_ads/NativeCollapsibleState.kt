package com.quanganh.core_ads

import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAd
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAdView
import java.lang.ref.WeakReference

/**
 * Rebinds another layout to the same loaded NativeAd without requesting a new ad: thu gọn / mở native collapsible, và
 * chuyển ad của `native_check` sang placement dùng lại nó.
 */
internal object NativeCollapsibleState {
    private data class Desired(val collapsed: Boolean, val collapsedFactoryId: String?)

    private class Binding(
        view: NativeAdView,
        ad: NativeAd,
        val expandedTemplate: NativeAdTemplate,
        val layouts: NativeAdLayouts,
        val style: NativeAdStyle?,
    ) {
        val view = WeakReference(view)
        val ad = ad
        var currentTemplate = expandedTemplate
    }

    private val desiredByPlacement = mutableMapOf<String, Desired>()
    private val bindingsByPlacement = mutableMapOf<String, Binding>()

    fun bind(
        placementKey: String,
        view: NativeAdView,
        ad: NativeAd,
        template: NativeAdTemplate,
        layouts: NativeAdLayouts,
        style: NativeAdStyle?,
    ) {
        val binding = Binding(view, ad, template, layouts, style)
        bindingsByPlacement[placementKey] = binding
        desiredByPlacement[placementKey]?.let { apply(placementKey, binding, it) }
    }

    fun setCollapsed(placementKey: String, collapsed: Boolean, collapsedFactoryId: String?) {
        val desired = Desired(collapsed, collapsedFactoryId)
        desiredByPlacement[placementKey] = desired
        applyToBinding(placementKey, desired)
    }

    /**
     * Widget rời màn nhưng ad còn trong cache: đưa view về layout mở rộng và giữ
     * binding, vì google_mobile_ads gắn lại đúng view này ở lần mount sau mà không
     * gọi factory (bind) lần nữa.
     */
    fun reset(placementKey: String) {
        desiredByPlacement.remove(placementKey)
        applyToBinding(placementKey, Desired(collapsed = false, collapsedFactoryId = null))
    }

    /** Ad bị huỷ cùng view: bỏ binding; ad mới sẽ bind lại. */
    fun clear(placementKey: String) {
        desiredByPlacement.remove(placementKey)
        bindingsByPlacement.remove(placementKey)
    }

    fun clearAll() {
        desiredByPlacement.clear()
        bindingsByPlacement.clear()
    }

    /** View native đang gắn với [placementKey]; null khi không có (ad không vẽ bằng factory của package). */
    fun view(placementKey: String): NativeAdView? {
        val binding = bindingsByPlacement[placementKey] ?: return null
        return binding.view.get() ?: run {
            bindingsByPlacement.remove(placementKey)
            null
        }
    }

    /** Headline của native đang gắn với [placementKey] (dùng cho `native_check`). */
    fun headline(placementKey: String): String? {
        val binding = bindingsByPlacement[placementKey] ?: return null
        if (binding.view.get() == null) {
            bindingsByPlacement.remove(placementKey)
            return null
        }
        return binding.ad.headline
    }

    /**
     * Chuyển native đã tải của [fromKey] sang [toKey]: vẽ lại cùng ad trên cùng view bằng template [factoryId] / style
     * của placement nhận (google_mobile_ads giữ đúng view factory đã trả, nên không thay được view). Từ đây view
     * thuộc [toKey], kể cả khi placement nhận là native collapsible.
     */
    fun transfer(fromKey: String, toKey: String, factoryId: String, style: NativeAdStyle?): Boolean {
        val binding = bindingsByPlacement[fromKey] ?: return false
        val view = binding.view.get() ?: run {
            bindingsByPlacement.remove(fromKey)
            return false
        }
        val template = NativeAdTemplate.entries.firstOrNull { it.factoryId == factoryId } ?: return false
        binding.layouts.render(view, template, binding.ad, toKey, style)
        bindingsByPlacement.remove(fromKey)
        desiredByPlacement.remove(fromKey)
        bind(toKey, view, binding.ad, template, binding.layouts, style)
        return true
    }

    private fun applyToBinding(placementKey: String, desired: Desired) {
        val binding = bindingsByPlacement[placementKey] ?: return
        if (binding.view.get() == null) bindingsByPlacement.remove(placementKey)
        else apply(placementKey, binding, desired)
    }

    private fun apply(placementKey: String, binding: Binding, desired: Desired) {
        val template = if (desired.collapsed) {
            NativeAdTemplate.entries.firstOrNull { it.factoryId == desired.collapsedFactoryId }
                ?: NativeAdTemplate.Small1
        } else binding.expandedTemplate
        if (template == binding.currentTemplate) return
        val view = binding.view.get() ?: return
        binding.layouts.render(view, template, binding.ad, placementKey, binding.style)
        binding.currentTemplate = template
    }
}
