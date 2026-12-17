package at.dancewithme.shared

import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.test.Test

class TeacherModeTest {

    private fun session(role: String, teacherMode: Boolean?) = StoredSession(
        email = "a@b.at", password = "", token = "t", userId = 1, nickname = "A",
        role = role, teacherMode = teacherMode
    )

    @Test
    fun switchedModeWins() {
        assertTrue(session("USER", true).teacherModeOn)
        assertFalse(session("TEACHER", false).teacherModeOn)
        assertFalse(session("ADMIN", false).teacherModeOn)
    }

    @Test
    fun oldSavedLoginsFollowTheRole() {
        assertTrue(session("TEACHER", null).teacherModeOn)
        assertTrue(session("ADMIN", null).teacherModeOn)
        assertFalse(session("USER", null).teacherModeOn)
        
    }

    @Test
    fun onlySchoolTeachersEditTraining() {
        assertTrue(Roles.isTeacher("TEACHER"))
        assertTrue(Roles.isTeacher("admin"))
        assertFalse(Roles.isTeacher("USER"))
    }
}
