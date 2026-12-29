package at.dancewithme.shared

import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.Test
import kotlinx.datetime.LocalTime

class ScheduleFormTest {

    private fun input(
        slots: List<SlotInput> = listOf(SlotInput(2, "19:30", "20:25")),
        start: String? = "2026-10-05",
        end: String? = "2027-01-31"
    ) = CourseInput("  Casino 1 ", " Maria ", start, end, slots)

    @Test
    fun parsesTimes() {
        assertEquals(LocalTime(19, 30), ScheduleForm.parseTime("19:30"))
        assertEquals(LocalTime(7, 5), ScheduleForm.parseTime("7:05"))
        assertEquals(LocalTime(19, 30), ScheduleForm.parseTime("19.30"))
        assertEquals(LocalTime(19, 30), ScheduleForm.parseTime("19:30:00"))
        assertNull(ScheduleForm.parseTime("25:00"))
        assertNull(ScheduleForm.parseTime("1930"))
        assertEquals("19:30", ScheduleForm.formatTime("19:30:00"))
    }

    @Test
    fun validNewCourse() {
        val result = ScheduleForm.validate(input(), sendSlots = false, isNew = true)
        with(result.request!!) {
            assertEquals("Casino 1", course)
            assertEquals("2026-10-05", startDate)
            assertEquals("Maria", teacher)
            assertEquals(emptyList<PersonRef>(), assistants)
            assertEquals(listOf(WeeklySlot("TUESDAY", "19:30", "20:25")), slots)
        }
    }

    @Test
    fun editKeepsDatesUnlessSlotsChanged() {
        val unchanged = ScheduleForm.validate(input(), sendSlots = false, isNew = false)
        assertNull(unchanged.request!!.slots)

        val changed = ScheduleForm.validate(input(), sendSlots = true, isNew = false)
        assertEquals(1, changed.request!!.slots?.size)
    }

    @Test
    fun errors() {
        fun error(result: FormResult) = result.error!!

        assertTrue(error(ScheduleForm.validate(input().copy(name = " "), false, true)).contains("name"))
        assertTrue(error(ScheduleForm.validate(input(start = null), false, true)).contains("start date"))
        assertTrue(error(ScheduleForm.validate(input(end = "2026-01-01"), false, true)).contains("before"))
        assertTrue(error(ScheduleForm.validate(input(slots = emptyList()), false, true)).contains("weekly"))
        assertTrue(
            error(ScheduleForm.validate(input(slots = listOf(SlotInput(1, "20:00", "19:00"))), true, false))
                .startsWith("Mon")
        )
        assertTrue(
            error(ScheduleForm.validate(input(slots = listOf(SlotInput(1, "x", "19:00"))), true, false))
                .contains("start time")
        )
    }

    @Test
    fun summaryAndInputsFromServer() {
        val slots = listOf(WeeklySlot("TUESDAY", "19:30:00", "20:25:00"), WeeklySlot("THURSDAY", "18:00", "19:00"))
        assertEquals("Tue 19:30–20:25, Thu 18:00–19:00", ScheduleForm.slotSummary(slots))
        assertEquals(SlotInput(2, "19:30", "20:25"), ScheduleForm.toInputs(slots).first())
    }

    @Test
    fun pickedTeacherAndAssistantsAreSent() {
        val input = CourseInput(
            "Casino 1", "Ana", "2026-01-01", "2026-03-01",
            listOf(SlotInput(2, "19:30", "20:30")), teacherId = 4,
            assistants = listOf(PersonRef(9, "Ben"), PersonRef(null, " Cleo "), PersonRef(null, ""), PersonRef(9, "Ben"))
        )
        val result = ScheduleForm.validate(input, sendSlots = false, isNew = false)
        assertEquals(4L, result.request!!.teacherId)
        assertEquals(listOf(PersonRef(9, "Ben"), PersonRef(null, "Cleo")), result.request!!.assistants)
        assertEquals("Ana", result.request!!.teacher)
    }

    @Test
    fun olderServerSendsOneAssistant() {
        val course = AdminCourse(1, "Casino", "2026-01-01", "2026-03-01", assistant = "Ben", assistantId = 9)
        assertEquals(listOf(PersonRef(9, "Ben")), course.assistantList)
        assertEquals(emptyList<PersonRef>(), AdminCourse(2, "Son", "2026-01-01", "2026-03-01").assistantList)
    }

    @Test
    fun newStartKeepsTheLength() {
        val slot = SlotInput(2, "19:30", "20:25")
        assertEquals(SlotInput(2, "18:00", "18:55"), ScheduleForm.withStart(slot, "18:00"))
        assertEquals("23:59", ScheduleForm.withStart(slot, "23:30").end)
        // no usable end yet: one hour
        assertEquals("19:00", ScheduleForm.withStart(slot.copy(start = "", end = ""), "18:00").end)
    }

    @Test
    fun nextWeeklyTimeIsTheSameTimeOnTheNextDay() {
        assertEquals(SlotInput(1, "19:00", "20:00"), ScheduleForm.nextSlot(emptyList()))
        val tuesday = SlotInput(2, "19:30", "20:25")
        assertEquals(tuesday.copy(day = 3), ScheduleForm.nextSlot(listOf(tuesday)))
        assertEquals(1, ScheduleForm.nextSlot(listOf(tuesday.copy(day = 7))).day)
    }
}
