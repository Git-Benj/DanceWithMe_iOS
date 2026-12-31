package at.dancewithme.shared

import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue
import kotlin.test.Test

class CourseColorsTest {

    @Test
    fun sameStyleSameColour() {
        assertEquals(CourseColors.colorIndex("Casino"), CourseColors.colorIndex("Casino Level 2"))
        assertEquals(CourseColors.colorIndex("Casino"), CourseColors.colorIndex("salsa cubana"))
        assertEquals(CourseColors.colorIndex("Chachacha Cubano"), CourseColors.colorIndex("Cha cha beginners"))
    }

    @Test
    fun ruedaIsNotCasino() {
        assertNotEquals(CourseColors.colorIndex("Casino"), CourseColors.colorIndex("Rueda de Casino"))
    }

    @Test
    fun laSalsaIsNotCasino() {
        assertNotEquals(CourseColors.colorIndex("Casino"), CourseColors.colorIndex("LA Salsa"))
    }

    @Test
    fun sonOnlyAsAWord() {
        assertEquals(CourseColors.colorIndex("Son"), CourseColors.colorIndex("Son Montuno"))
        // "Sonia's class" is not Son: falls back to the name colour, which is stable
        assertEquals(CourseColors.colorIndex("Sonia's class"), CourseColors.colorIndex(" sonia's CLASS "))
    }

    @Test
    fun otherNamesGetAStablePaletteColour() {
        listOf("Lindy Hop", "West Coast Swing", "Tango Argentino", "").forEach {
            val index = CourseColors.colorIndex(it)
            assertTrue(index in 0 until CourseColors.PALETTE_SIZE, it)
            assertEquals(index, CourseColors.colorIndex(it))
        }
    }

    @Test
    fun initials() {
        assertEquals("BD", CourseColors.initials("Bachata Dominicana"))
        assertEquals("SO", CourseColors.initials("Son"))
        assertEquals("?", CourseColors.initials("  "))
    }
}
