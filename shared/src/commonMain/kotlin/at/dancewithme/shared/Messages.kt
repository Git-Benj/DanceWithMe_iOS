package at.dancewithme.shared

import kotlinx.datetime.DatePeriod
import kotlinx.datetime.TimeZone
import kotlinx.datetime.minus
import kotlinx.datetime.toLocalDateTime
import kotlin.time.Clock
import kotlin.time.Instant

/** Texts around teacher messages. */
object Messages {

    const val MAX_LENGTH = 2000

    /** "Today 18:30", "Yesterday 09:05", "Dec 3", "Dec 3, 2025"; the raw text if it cannot be read */
    fun sentLabel(sentAt: String, nowEpochSeconds: Long? = null, zoneId: String? = null): String {
        val zone = zoneId?.let { runCatching { TimeZone.of(it) }.getOrNull() } ?: TimeZone.currentSystemDefault()
        val now = nowEpochSeconds?.let { Instant.fromEpochSeconds(it) } ?: Clock.System.now()
        val sent = runCatching { Instant.parse(sentAt) }.getOrNull()?.toLocalDateTime(zone) ?: return sentAt
        val today = now.toLocalDateTime(zone).date
        val day = sent.date
        val time = "${Dates.pad2(sent.hour)}:${Dates.pad2(sent.minute)}"
        val dayMonth = "${Dates.shortMonthName(day.month.ordinal + 1)} ${day.day}"
        return when {
            day == today -> "Today $time"
            day == today.minus(DatePeriod(days = 1)) -> "Yesterday $time"
            day.year == today.year -> dayMonth
            else -> "$dayMonth, ${day.year}"
        }
    }

    /** "Benj · Salsa 1", "Benj · to you" or "Benj · to all students" */
    fun fromLabel(message: InboxMessage): String =
        "${message.from} · ${message.course ?: if (message.direct) "to you" else "to all students"}"

    /** "Sent to 1 student" / "Sent to 12 students" */
    fun sentToast(recipients: Int): String =
        if (recipients == 1) "Sent to 1 student" else "Sent to $recipients students"

    /** the text to send, or null while it is empty or too long */
    fun sendable(text: String): String? =
        text.trim().takeIf { it.isNotEmpty() && it.length <= MAX_LENGTH }
}
