package com.quanganh.core_ads

/** Giá app trong native ad (`NativeAd.price`). Bản Swift (`AdPrice` trong `NativeAdDesign.swift`) giữ cùng quy tắc. */
internal object AdPrice {
    /**
     * App trong ad có miễn phí không, đọc từ chữ giá SDK trả về. SDK dịch chữ này theo ngôn ngữ máy ("FREE",
     * "MIỄN PHÍ", "Gratis") hoặc ghi số ("$0.00", "4,99 €"), nên coi là miễn phí khi có giá mà không có chữ số nào
     * khác 0. Không có giá (ad không phải app) hoặc có số khác 0 thì không.
     */
    fun isFree(price: String?): Boolean {
        val text = price?.trim().orEmpty()
        if (text.isEmpty()) return false
        return text.none { it.isDigit() && Character.getNumericValue(it) != 0 }
    }
}
