package com.quanganh.core_ads

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AdPriceTest {

    @Test
    fun freeTextInAnyLanguageIsFree() {
        assertTrue(AdPrice.isFree("FREE"))
        assertTrue(AdPrice.isFree("Free"))
        assertTrue(AdPrice.isFree("MIỄN PHÍ"))
        assertTrue(AdPrice.isFree("Gratis"))
        assertTrue(AdPrice.isFree("無料"))
    }

    @Test
    fun zeroPriceIsFree() {
        assertTrue(AdPrice.isFree("0"))
        assertTrue(AdPrice.isFree("$0.00"))
        assertTrue(AdPrice.isFree("0 ₫"))
    }

    @Test
    fun paidPriceIsNotFree() {
        assertFalse(AdPrice.isFree("$4.99"))
        assertFalse(AdPrice.isFree("0,99 €"))
        assertFalse(AdPrice.isFree("25.000 ₫"))
        assertFalse(AdPrice.isFree("٤٫٩٩")) // chữ số Ả Rập
    }

    @Test
    fun noPriceIsNotFree() {
        // Ad không phải app: SDK không trả giá.
        assertFalse(AdPrice.isFree(null))
        assertFalse(AdPrice.isFree(""))
        assertFalse(AdPrice.isFree("   "))
    }
}
