package at.dancewithme.shared

import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.Test

class JoinLinksTest {

    @Test
    fun inviteUrlUsesServerOriginNotApiPath() {
        assertEquals(
            "https://dance.example.org/join/ABCD2345",
            JoinLinks.inviteUrl("https://dance.example.org/api/", "ABCD2345")
        )
        assertEquals(
            "http://10.0.2.2:8081/join/ABCD2345",
            JoinLinks.inviteUrl("http://10.0.2.2:8081/api/", "ABCD2345")
        )
    }

    @Test
    fun codeFromLinksOfBothKinds() {
        assertEquals("ABCD2345", JoinLinks.codeFrom("https://dance.example.org/join/ABCD2345"))
        assertEquals("ABCD2345", JoinLinks.codeFrom("https://dance.example.org/join/abcd2345?utm=x"))
        assertEquals("ABCD2345", JoinLinks.codeFrom("dancewithme://join/ABCD2345"))
        assertEquals("ABCD2345", JoinLinks.codeFrom("  abcd-2345 "))
    }

    @Test
    fun noCodeInOtherLinksOrText() {
        assertNull(JoinLinks.codeFrom(null))
        assertNull(JoinLinks.codeFrom(""))
        assertNull(JoinLinks.codeFrom("dancewithme://callback?code=ABCD2345"))
        assertNull(JoinLinks.codeFrom("https://dance.example.org/admin/index.html"))
        assertNull(JoinLinks.codeFrom("https://dance.example.org/join/"))
        assertNull(JoinLinks.codeFrom("ABCD234"))
        assertNull(JoinLinks.codeFrom("ABCD2340"))
    }

    @Test
    fun scanFindsTheWrittenCode() {
        assertEquals("ABCD2345", JoinLinks.codeFromScan("Invite students\nABCD2345\nShare link"))
        assertEquals("ABCD2345", JoinLinks.codeFromScan("Your code: ABCD2345."))
        assertEquals("ABCD2345", JoinLinks.codeFromScan("A B C D 2 3 4 5"))
        assertEquals("ABCD2345", JoinLinks.codeFromScan("ABCD-2345"))
        assertEquals("ABCD2345", JoinLinks.codeFromScan("https://dance.example.org/join/ABCD2345"))
    }

    @Test
    fun scanIgnoresOtherText() {
        assertNull(JoinLinks.codeFromScan(""))
        assertNull(JoinLinks.codeFromScan("Dear STUDENTS, welcome"))
        assertNull(JoinLinks.codeFromScan("Dear\nSTUDENTS\nABCD2340"))
        assertNull(JoinLinks.codeFromScan("students\nschedule"))
        assertNull(JoinLinks.codeFromScan("ABCD23456"))
        // 0, O, 1, I and L are never in a code: misread
        assertNull(JoinLinks.codeFromScan("ABCD2340"))
    }

    @Test
    fun inviteTextContainsLinkAndCode() {
        val text = JoinLinks.inviteText("Ana", "https://x.org/join/ABCD2345", "ABCD2345")
        assertTrue("courses of Ana on 2 Tiempo" in text)
        assertTrue("Join teacher" in text)
        assertTrue("https://x.org/join/ABCD2345" in text)
        assertTrue("enter: ABCD2345" in text)
    }
}
