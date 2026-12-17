package at.dancewithme.shared

import kotlin.test.assertEquals
import kotlin.test.Test

class CourseStudentsTest {

    private val students = listOf(
        CourseStudent(1, "Ana", paid = true),
        CourseStudent(2, "Ben"),
        CourseStudent(3, "Cleo", paid = true)
    )

    @Test
    fun summaryCountsPaid() {
        assertEquals("3 signed up · 2 paid", CourseStudents.summary(students))
        assertEquals("Nobody has signed up yet", CourseStudents.summary(emptyList()))
    }

    @Test
    fun tickingChangesOnlyThatStudent() {
        val after = CourseStudents.withPaid(students, userId = 2, paid = true)
        assertEquals(listOf(true, true, true), after.map { it.paid })
        assertEquals(students.map { it.nickname }, after.map { it.nickname })
        assertEquals(false, CourseStudents.withPaid(students, 1, false).first().paid)
    }
}
