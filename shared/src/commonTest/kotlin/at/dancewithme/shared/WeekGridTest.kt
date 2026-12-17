package at.dancewithme.shared

import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.Test

class WeekGridTest {

    private fun slot(name: String, day: String, start: String, end: String) = ScheduleSlot(
        courseId = name.hashCode().toLong(), course = name, dayOfWeek = day,
        startTime = start, endTime = end, startDate = "2026-01-01", endDate = "2026-12-31",
        teacher = null, assistant = null, signedUp = false
    )

    @Test
    fun noCoursesNoGrid() {
        assertNull(WeekGrid.layout(emptyList()))
        assertNull(WeekGrid.layout(listOf(slot("Broken", "MONDAY", "20:00", "19:00"))))
    }

    @Test
    fun gridSpansOnlyTheHoursWithCourses() {
        val layout = WeekGrid.layout(
            listOf(
                slot("Afro", "MONDAY", "17:30:00", "18:25:00"),
                slot("Chacha", "WEDNESDAY", "20:30:00", "21:25:00")
            )
        )!!
        assertEquals(17, layout.firstHour)
        assertEquals(22, layout.lastHour)
        assertEquals(5, layout.hours)
    }

    @Test
    fun courseOnTheHourEndsTheGridThere() {
        val layout = WeekGrid.layout(listOf(slot("Son", "THURSDAY", "18:00", "19:00")))!!
        assertEquals(18, layout.firstHour)
        assertEquals(19, layout.lastHour)
    }

    @Test
    fun blocksKeepTheirExactMinutes() {
        val block = WeekGrid.layout(listOf(slot("Casino", "TUESDAY", "17:30", "18:30")))!!.blocks.single()
        assertEquals(17 * 60 + 30, block.startMinute)
        assertEquals(18 * 60 + 30, block.endMinute)
        assertEquals(2, block.day)
    }

    @Test
    fun weekendOnlyWhenUsed() {
        assertEquals(5, WeekGrid.layout(listOf(slot("A", "MONDAY", "18:00", "19:00")))!!.days.size)
        val withSaturday = WeekGrid.layout(listOf(slot("A", "SATURDAY", "18:00", "19:00")))!!.days
        assertEquals(6, withSaturday.size)
        assertEquals(6, withSaturday.last())
    }

    @Test
    fun overlappingCoursesShareTheDay() {
        val blocks = WeekGrid.layout(
            listOf(
                slot("Casino", "MONDAY", "19:00", "20:00"),
                slot("Bachata", "MONDAY", "19:30", "20:30"),
                slot("Timba", "MONDAY", "20:00", "21:00"),
                slot("Son", "MONDAY", "21:00", "22:00")
            )
        )!!.blocks.associateBy { it.slot.course }

        assertEquals(0, blocks.getValue("Casino").lane)
        assertEquals(1, blocks.getValue("Bachata").lane)
        assertEquals(0, blocks.getValue("Timba").lane, "Casino is over, its lane is free again")
        assertEquals(2, blocks.getValue("Casino").lanes)
        assertEquals(2, blocks.getValue("Timba").lanes)
        // starts when the others have ended: the full width again
        assertEquals(0, blocks.getValue("Son").lane)
        assertEquals(1, blocks.getValue("Son").lanes)
    }

    @Test
    fun minutesOfReadsServerTimes() {
        assertEquals(1050, WeekGrid.minutesOf("17:30:00"))
        assertEquals(1050, WeekGrid.minutesOf("17:30"))
        assertNull(WeekGrid.minutesOf("evening"))
    }
}
