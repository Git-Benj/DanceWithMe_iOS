package at.dancewithme.shared

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Instant

class EventTimesTest {

    private val vienna = "Europe/Vienna"

    private fun event(date: String, time: String? = null, endDate: String? = null) =
        Event(id = 1, event = "Salsa Night", eventDate = date, endDate = endDate, startTime = time)

    private fun epoch(iso: String) = Instant.parse(iso).epochSeconds

    @Test
    fun reminderIs24HoursBefore() {
        // 19:00 Vienna the day before
        assertEquals(epoch("2026-12-09T18:00:00Z"), EventTimes.reminderAtEpochSeconds(event("2026-12-10", "19:00:00"), vienna))
    }

    @Test
    fun withoutTimeTheDayBeforeInTheMorning() {
        // 9:00 Vienna
        assertEquals(epoch("2026-12-09T08:00:00Z"), EventTimes.reminderAtEpochSeconds(event("2026-12-10"), vienna))
    }

    @Test
    fun badDateNoReminder() {
        assertNull(EventTimes.reminderAtEpochSeconds(event("soon"), vienna))
        assertNull(EventTimes.calendarTimes(event("soon"), vienna))
    }

    @Test
    fun timedEventInCalendarForThreeHours() {
        val times = EventTimes.calendarTimes(event("2026-12-10", "21:00"), vienna)!!
        assertFalse(times.allDay)
        assertEquals(epoch("2026-12-10T20:00:00Z"), times.beginEpochSeconds)
        assertEquals(epoch("2026-12-10T23:00:00Z"), times.endEpochSeconds)
    }

    @Test
    fun festivalOverSeveralDaysIsAllDay() {
        val times = EventTimes.calendarTimes(event("2026-12-10", "21:00", endDate = "2026-12-12"), vienna)!!
        assertTrue(times.allDay)
        assertEquals(epoch("2026-12-09T23:00:00Z"), times.beginEpochSeconds)
        assertEquals(epoch("2026-12-12T23:00:00Z"), times.endEpochSeconds)
    }

    @Test
    fun festivalAppearsOnEachDay() {
        val festival = event("2026-11-20", endDate = "2026-11-22")
        assertEquals(listOf("2026-11-20", "2026-11-21", "2026-11-22"), EventTimes.days(festival))
        assertEquals(listOf(festival), EventTimes.eventsOn(listOf(festival, event("2026-11-25")), "2026-11-21"))
        // a broken end date far away: only the first day
        assertEquals(listOf("2026-11-20"), EventTimes.days(event("2026-11-20", endDate = "2027-05-01")))
    }

    @Test
    fun reminderLine() {
        val e = event("2026-12-18", "21:00:00").copy(location = "Graz")
        assertEquals("Tomorrow · Friday, December 18 · 21:00 · Graz", EventTimes.reminderLine(e, "2026-12-17"))
        assertEquals("Today · Friday, December 18 · 21:00 · Graz", EventTimes.reminderLine(e, "2026-12-18"))
        assertEquals("In 3 days · Friday, December 18 · 21:00 · Graz", EventTimes.reminderLine(e, "2026-12-15"))
        assertNull(EventTimes.reminderLine(e, "2026-12-19"))
    }

    @Test
    fun monthCalendar() {
        assertEquals(2, MonthCalendar.firstWeekday(2026, 12)) // December 1, 2026 is a Tuesday
        assertEquals(31, MonthCalendar.daysInMonth(2026, 12))
        assertEquals(28, MonthCalendar.daysInMonth(2026, 2))
        assertEquals("2026-02-05", MonthCalendar.isoDate(2026, 2, 5))
        assertEquals("February 2026", MonthCalendar.title(2026, 2))
    }
}
