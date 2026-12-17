package at.dancewithme.shared

import kotlinx.datetime.DatePeriod
import kotlinx.datetime.DateTimeUnit
import kotlinx.datetime.LocalDate
import kotlinx.datetime.LocalTime
import kotlinx.datetime.TimeZone
import kotlinx.datetime.atStartOfDayIn
import kotlinx.datetime.atTime
import kotlinx.datetime.daysUntil
import kotlinx.datetime.minus
import kotlinx.datetime.plus
import kotlinx.datetime.toInstant
import kotlin.time.Duration.Companion.hours
import kotlin.time.Instant

/** When an event starts and ends, for reminders and the phone's calendar. */
object EventTimes {

    /** events without a time: the reminder comes the day before at this time */
    val DEFAULT_REMINDER_TIME: LocalTime = LocalTime(9, 0)

    /** events with a start time but no end: this long in the calendar */
    const val DEFAULT_LENGTH_HOURS = 3

    /** Seconds since 1970 (Swift: Date(timeIntervalSince1970:)). */
    data class CalendarTimes(val beginEpochSeconds: Long, val endEpochSeconds: Long, val allDay: Boolean)

    fun startDate(event: Event): LocalDate? = Dates.parseDate(event.eventDate)

    fun startTime(event: Event): LocalTime? =
        event.startTime?.let { runCatching { LocalTime.parse(it.take(5)) }.getOrNull() }

    private fun zoneOf(zoneId: String?): TimeZone =
        zoneId?.let { runCatching { TimeZone.of(it) }.getOrNull() } ?: TimeZone.currentSystemDefault()

    /** Start of the event; null without a valid date. Without a time: the start of the day. */
    fun start(event: Event, zoneId: String? = null): Instant? {
        val date = startDate(event) ?: return null
        return date.atTime(startTime(event) ?: LocalTime(0, 0)).toInstant(zoneOf(zoneId))
    }

    /** 24 hours before the start; for events without a time the day before at 9:00. Seconds since 1970. */
    fun reminderAtEpochSeconds(event: Event, zoneId: String? = null): Long? {
        val zone = zoneOf(zoneId)
        val date = startDate(event) ?: return null
        val time = startTime(event)
        val at = if (time != null) date.atTime(time).toInstant(zone) - 24.hours
        else date.minus(1, DateTimeUnit.DAY).atTime(DEFAULT_REMINDER_TIME).toInstant(zone)
        return at.epochSeconds
    }

    /** Timed events: start + 3 hours. Without a time (or several days): whole days. */
    fun calendarTimes(event: Event, zoneId: String? = null): CalendarTimes? {
        val zone = zoneOf(zoneId)
        val date = startDate(event) ?: return null
        val lastDay = Dates.parseDate(event.endDate)?.takeIf { it > date }
        val time = startTime(event)
        if (time != null && lastDay == null) {
            val begin = date.atTime(time).toInstant(zone)
            return CalendarTimes(begin.epochSeconds, (begin + DEFAULT_LENGTH_HOURS.hours).epochSeconds, allDay = false)
        }
        return CalendarTimes(
            beginEpochSeconds = date.atStartOfDayIn(zone).epochSeconds,
            endEpochSeconds = (lastDay ?: date).plus(DatePeriod(days = 1)).atStartOfDayIn(zone).epochSeconds,
            allDay = true
        )
    }

    /**
     * Every day an event covers: multi-day festivals appear on each day (at most 15 days),
     * as "2026-11-20" texts.
     */
    fun days(event: Event): List<String> {
        val start = startDate(event) ?: return emptyList()
        val end = Dates.parseDate(event.endDate)
            ?.takeIf { it >= start && it < start.plus(DatePeriod(days = 15)) }
            ?: start
        return generateSequence(start) { it.plus(DatePeriod(days = 1)) }
            .takeWhile { it <= end }
            .map { it.toString() }
            .toList()
    }

    /** The events on one day ("2026-11-20"), multi-day events included. */
    fun eventsOn(events: List<Event>, isoDate: String): List<Event> =
        events.filter { isoDate in days(it) }

    /** "21:00 · until November 22, 2026"; empty if neither is known */
    fun timeLine(event: Event): String =
        listOfNotNull(event.startTime?.take(5), event.endDate?.let { "until ${Dates.formatDate(it)}" })
            .joinToString(" · ")

    /**
     * For the reminder list: "Tomorrow · Saturday, November 21 · 21:00 · Graz";
     * null for events that are over.
     */
    fun reminderLine(event: Event, todayIso: String = Dates.todayIso()): String? {
        val today = Dates.parseDate(todayIso) ?: return null
        val date = startDate(event) ?: return null
        if (date < today) return null
        val whenText = when (val days = today.daysUntil(date)) {
            0 -> "Today"
            1 -> "Tomorrow"
            else -> "In $days days"
        }
        val weekday = listOf("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")[date.dayOfWeek.ordinal]
        return listOfNotNull(
            "$whenText · $weekday, ${Dates.monthName(date.month.ordinal + 1)} ${date.day}",
            event.startTime?.take(5),
            event.location
        ).joinToString(" · ")
    }
}

/** The month calendar of the Schedule tab. */
object MonthCalendar {

    /** 1 = Monday … 7 = Sunday, of the first day of the month */
    fun firstWeekday(year: Int, month: Int): Int = LocalDate(year, month, 1).dayOfWeek.ordinal + 1

    fun daysInMonth(year: Int, month: Int): Int {
        val first = LocalDate(year, month, 1)
        return first.daysUntil(first.plus(DatePeriod(months = 1)))
    }

    /** "2026-11-05" */
    fun isoDate(year: Int, month: Int, day: Int): String = LocalDate(year, month, day).toString()

    /** "November 2026" */
    fun title(year: Int, month: Int): String = "${Dates.monthName(month)} $year"
}
