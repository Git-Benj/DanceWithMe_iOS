package at.dancewithme.shared

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.time.Instant

class MessagesTest {

    private val vienna = "Europe/Vienna"
    private val now = Instant.parse("2026-12-17T20:00:00Z").epochSeconds // 21:00 in Vienna

    @Test
    fun sentLabelIsRelativeToToday() {
        assertEquals("Today 18:30", Messages.sentLabel("2026-12-17T17:30:00Z", now, vienna))
        assertEquals("Yesterday 09:05", Messages.sentLabel("2026-12-16T08:05:00Z", now, vienna))
        assertEquals("Dec 3", Messages.sentLabel("2026-12-03T10:00:00Z", now, vienna))
        assertEquals("Nov 30, 2025", Messages.sentLabel("2025-11-30T10:00:00Z", now, vienna))
        assertEquals("not a date", Messages.sentLabel("not a date", now, vienna))
    }

    @Test
    fun fromLabelNamesCourseOrAll() {
        val message = InboxMessage(id = 1, from = "Benj", course = "Salsa 1", text = "Hi", sentAt = "")
        assertEquals("Benj · Salsa 1", Messages.fromLabel(message))
        assertEquals("Benj · to all students", Messages.fromLabel(message.copy(course = null)))
        assertEquals("Benj · to you", Messages.fromLabel(message.copy(course = null, direct = true)))
    }

    @Test
    fun sendableTextAndToast() {
        assertEquals("See you", Messages.sendable("  See you \n"))
        assertNull(Messages.sendable("   "))
        assertNull(Messages.sendable("x".repeat(Messages.MAX_LENGTH + 1)))
        assertEquals("Sent to 1 student", Messages.sentToast(1))
        assertEquals("Sent to 3 students", Messages.sentToast(3))
    }
}
