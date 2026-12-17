package at.dancewithme.shared

import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue
import kotlin.test.Test

class MyCoursesTest {

    private val today = "2026-12-17"

    private val salsa = AdminCourse(
        id = 1, course = "Salsa 1", startDate = "2026-10-01", endDate = "2027-01-31",
        teacher = "Benj",
        slots = listOf(
            WeeklySlot("MONDAY", "19:00:00", "20:00:00"),
            WeeklySlot("THURSDAY", "18:30:00", "19:30:00")
        )
    )
    private val bachata = AdminCourse(
        id = 2, course = "Bachata", startDate = "2026-10-01", endDate = "2027-01-31",
        slots = listOf(WeeklySlot("MONDAY", "19:30:00", "20:30:00"))
    )
    private val ended = AdminCourse(
        id = 3, course = "Summer", startDate = "2026-06-01", endDate = "2026-08-31",
        slots = listOf(WeeklySlot("FRIDAY", "18:00:00", "19:00:00"))
    )
    private val noTimes = AdminCourse(id = 4, course = "Workshop", startDate = "2027-02-01", endDate = "2027-02-01")

    @Test
    fun weeklySlotsHaveOneEntryPerWeeklyTimeOfRunningCourses() {
        val slots = MyCourses.weeklySlots(listOf(salsa, bachata, ended, noTimes), today)
        assertEquals(listOf("Salsa 1", "Salsa 1", "Bachata"), slots.map { it.course })
        assertEquals(listOf("MONDAY", "THURSDAY", "MONDAY"), slots.map { it.dayOfWeek })
        assertTrue(slots.all { it.teaching && !it.signedUp })
    }

    @Test
    fun weeklySlotsFitTheScheduleWeekGrid() {
        val layout = WeekGrid.layout(MyCourses.weeklySlots(listOf(salsa, bachata), today))
        assertNotNull(layout)
        layout!!
        assertEquals(18, layout.firstHour)
        assertEquals(21, layout.lastHour)
        // Salsa and Bachata overlap on Monday: side by side
        assertEquals(listOf(2, 2), layout.blocks.filter { it.slot.dayOfWeek == "MONDAY" }.map { it.lanes })
    }

    @Test
    fun coursesWithoutTimesOrEndedAreListedSeparately() {
        assertEquals(listOf(3L, 4L), MyCourses.notOnGrid(listOf(salsa, bachata, ended, noTimes), today).map { it.id })
        // a course ending today still runs today
        assertEquals(false, MyCourses.hasEnded(salsa.copy(endDate = "2026-12-17"), today))
    }

    @Test
    fun studentsAreMergedAcrossCourses() {
        val students = MyCourses.students(
            listOf(
                MyCourses.CourseSignUps(salsa, listOf(CourseStudent(10, "ben", paid = true), CourseStudent(11, "Ana"))),
                MyCourses.CourseSignUps(bachata, listOf(CourseStudent(10, "ben", hasPhoto = true, email = "ben@x.at"), CourseStudent(12, "Cleo", paid = true))),
                MyCourses.CourseSignUps(noTimes, emptyList())
            )
        )
        assertEquals(listOf("Ana", "ben", "Cleo"), students.map { it.nickname })
        val ben = students[1]
        assertEquals(listOf("Salsa 1", "Bachata"), ben.courses.map { it.course })
        assertEquals(listOf(true, false), ben.courses.map { it.paid })
        assertTrue(ben.hasPhoto)
        assertEquals("ben@x.at", ben.email)
        assertEquals(null, students[0].email)
        assertEquals("3 students · 2 not paid yet", MyCourses.summary(students))
    }

    @Test
    fun summaryForFewOrNoStudents() {
        assertEquals("No students yet", MyCourses.summary(emptyList()))
        val one = MyCourses.Student(1, "Ana", false, listOf(MyCourses.Enrolment(1, "Salsa 1", true)))
        assertEquals("1 student · all paid", MyCourses.summary(listOf(one)))
    }

    @Test
    fun studentOfOneCourse() {
        val student = MyCourses.ofCourse(1, "Salsa 1", CourseStudent(10, "Ana", hasPhoto = true, paid = true, email = " "))
        assertEquals(listOf(MyCourses.Enrolment(1, "Salsa 1", true)), student.courses)
        assertEquals(null, student.email)
        assertTrue(student.hasPhoto)
    }

    @Test
    fun tickingPaidChangesOnlyThatSignUp() {
        val students = listOf(
            MyCourses.Student(1, "Ana", false, listOf(MyCourses.Enrolment(1, "Salsa 1", false), MyCourses.Enrolment(2, "Bachata", false))),
            MyCourses.Student(2, "Ben", false, listOf(MyCourses.Enrolment(1, "Salsa 1", false)))
        )
        val after = MyCourses.withPaid(students, userId = 1, courseId = 2, paid = true)
        assertEquals(listOf(false, true), after[0].courses.map { it.paid })
        assertEquals(students[1], after[1])
    }
}
