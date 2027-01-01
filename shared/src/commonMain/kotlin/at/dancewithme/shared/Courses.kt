package at.dancewithme.shared

/**
 * Which colour a course gets in the schedule: the same dance style always gets the same colour
 * (all Casino courses alike), any other name a fixed colour picked from the name.
 * Returns an index into the palette of the app (10 colours).
 */
object CourseColors {

    const val PALETTE_SIZE = 10

    /** first match wins: "rueda de casino" is Rueda, not Casino */
    private val styles = listOf(
        "rueda" to 9,
        "la salsa" to 5,
        "casino" to 0,
        "salsa" to 0,
        "bachata" to 1,
        "timba" to 2,
        "son" to 3,
        "chachacha" to 4,
        "cha cha" to 4,
        "afro" to 6,
        "kizomba" to 7,
        "zouk" to 8,
        "reggaeton" to 5
    )

    fun colorIndex(courseName: String): Int {
        val name = courseName.trim().lowercase()
        styles.firstOrNull { (word, _) -> Regex("\\b${Regex.escape(word)}\\b").containsMatchIn(name) }
            ?.let { return it.second }
        return name.hashCode().mod(PALETTE_SIZE)
    }

    /** "Bachata Dominicana" -> "BD", "Son" -> "SO"; for small round badges */
    fun initials(courseName: String): String {
        val words = courseName.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
        return when {
            words.isEmpty() -> "?"
            words.size == 1 -> words[0].take(2)
            else -> "${words[0].first()}${words[1].first()}"
        }.uppercase()
    }
}

object CourseStudents {

    /** "3 signed up · 2 paid" */
    fun summary(students: List<CourseStudent>): String =
        if (students.isEmpty()) "Nobody has signed up yet"
        else "${students.size} signed up · ${students.count { it.paid }} paid"

    /** The list after ticking one student; the others stay as they are. */
    fun withPaid(students: List<CourseStudent>, userId: Long, paid: Boolean): List<CourseStudent> =
        students.map { if (it.userId == userId) it.copy(paid = paid) else it }
}

/** The teacher's own courses as a weekly timetable, and their students across all courses. */
object MyCourses {

    /** A course has ended when its end date is before [todayIso]; unreadable dates count as running. */
    fun hasEnded(course: AdminCourse, todayIso: String = Dates.todayIso()): Boolean {
        val today = Dates.parseDate(todayIso) ?: return false
        return Dates.parseDate(course.endDate)?.let { it < today } ?: false
    }

    /**
     * One timetable slot per weekly time of every course that has not ended,
     * in the same shape as the Schedule tab, so both use the same week grid.
     */
    fun weeklySlots(courses: List<AdminCourse>, todayIso: String = Dates.todayIso()): List<ScheduleSlot> =
        courses
            .filterNot { hasEnded(it, todayIso) }
            .flatMap { course ->
                course.slotList.map { slot ->
                    ScheduleSlot(
                        courseId = course.id,
                        course = course.course,
                        dayOfWeek = slot.dayOfWeek,
                        startTime = slot.startTime,
                        endTime = slot.endTime,
                        startDate = course.startDate,
                        endDate = course.endDate,
                        teacher = course.teacher,
                        assistant = course.assistant,
                        signedUp = false,
                        teacherId = course.teacherId,
                        assistantId = course.assistantId,
                        teaching = true,
                        assistants = course.assistantList
                    )
                }
            }

    /** Courses the week grid cannot show: no weekly times, or already ended. */
    fun notOnGrid(courses: List<AdminCourse>, todayIso: String = Dates.todayIso()): List<AdminCourse> =
        courses.filter { it.slotList.isEmpty() || hasEnded(it, todayIso) }

    /** One sign-up of a student, seen from the teacher's list. */
    data class Enrolment(val courseId: Long, val course: String, val paid: Boolean)

    /** A student with every course of the teacher they signed up for. */
    data class Student(
        val userId: Long,
        val nickname: String,
        val hasPhoto: Boolean,
        val courses: List<Enrolment>,
        val email: String? = null
    ) {
        val unpaid: Int get() = courses.count { !it.paid }
    }

    /** A course with its sign-ups, for [students]. */
    data class CourseSignUps(val course: AdminCourse, val students: List<CourseStudent>)

    /**
     * Merges the sign-ups of all courses into one list: each student once, sorted by name,
     * with their courses in the order of [perCourse].
     */
    fun students(perCourse: List<CourseSignUps>): List<Student> =
        perCourse
            .flatMap { entry -> entry.students.map { entry.course to it } }
            .groupBy { (_, student) -> student.userId }
            .map { (userId, entries) ->
                val first = entries.first().second
                Student(
                    userId = userId,
                    nickname = first.nickname,
                    hasPhoto = entries.any { it.second.hasPhoto },
                    email = entries.firstNotNullOfOrNull { it.second.email?.takeIf(String::isNotBlank) },
                    courses = entries
                        .distinctBy { it.first.id }
                        .map { (course, student) -> Enrolment(course.id, course.course, student.paid) }
                )
            }
            .sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.nickname })

    /** A student of one course, for the student popup opened from that course. */
    fun ofCourse(courseId: Long, courseName: String, student: CourseStudent): Student =
        Student(
            userId = student.userId,
            nickname = student.nickname,
            hasPhoto = student.hasPhoto,
            courses = listOf(Enrolment(courseId, courseName, student.paid)),
            email = student.email?.takeIf(String::isNotBlank)
        )

    /** The list after ticking one sign-up; everything else stays as it is. */
    fun withPaid(students: List<Student>, userId: Long, courseId: Long, paid: Boolean): List<Student> =
        students.map { student ->
            if (student.userId != userId) student
            else student.copy(courses = student.courses.map { if (it.courseId == courseId) it.copy(paid = paid) else it })
        }

    /** "12 students · 3 not paid yet" */
    fun summary(students: List<Student>): String {
        if (students.isEmpty()) return "No students yet"
        val unpaid = students.sumOf { it.unpaid }
        val count = if (students.size == 1) "1 student" else "${students.size} students"
        return if (unpaid == 0) "$count · all paid" else "$count · $unpaid not paid yet"
    }
}

/** Teacher and admin roles (set on the admin page) and the teacher mode switch. */
object Roles {

    /** School teachers and admins: may also edit the training content. */
    fun isTeacher(role: String?): Boolean =
        role.equals("TEACHER", ignoreCase = true) || role.equals("ADMIN", ignoreCase = true)
}
