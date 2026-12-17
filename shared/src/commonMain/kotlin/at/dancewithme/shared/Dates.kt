package at.dancewithme.shared

import kotlinx.datetime.DayOfWeek
import kotlinx.datetime.LocalDate
import kotlinx.datetime.TimeZone
import kotlinx.datetime.todayIn
import kotlin.time.Clock

/** Date and time texts in English, the same as the Android app. */
object Dates {

    private val months = listOf(
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    )
    private val days = listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")

    fun today(): LocalDate = Clock.System.todayIn(TimeZone.currentSystemDefault())

    /** today as "2026-12-17" (for Swift) */
    fun todayIso(): String = today().toString()

    fun parseDate(iso: String?): LocalDate? = iso?.let { runCatching { LocalDate.parse(it.trim().take(10)) }.getOrNull() }

    fun monthName(month: Int): String = months.getOrElse(month - 1) { "" }

    fun shortMonthName(month: Int): String = monthName(month).take(3)

    /** 1 = Monday … 7 = Sunday */
    fun dayNumber(day: DayOfWeek): Int = day.ordinal + 1

    /** "MONDAY" -> 1; null if unknown */
    fun dayNumber(name: String): Int? =
        DayOfWeek.entries.firstOrNull { it.name.equals(name.trim(), ignoreCase = true) }?.let(::dayNumber)

    fun dayOfWeek(number: Int): DayOfWeek = DayOfWeek.entries[(number - 1).coerceIn(0, 6)]

    /** 1 -> "Mon" */
    fun shortDayName(number: Int): String = days.getOrElse(number - 1) { "?" }

    /** 1 -> "MONDAY", as the server expects it */
    fun serverDayName(number: Int): String = dayOfWeek(number).name

    /** "2026-10-05" -> "October 5, 2026". Falls back to the raw text. */
    fun formatDate(isoDate: String): String =
        parseDate(isoDate)?.let { "${monthName(it.month.ordinal + 1)} ${it.day}, ${it.year}" } ?: isoDate

    /** "17:30:00" -> "17:30" */
    fun formatTime(isoTime: String): String = isoTime.take(5)

    internal fun pad2(value: Int): String = value.toString().padStart(2, '0')
}
