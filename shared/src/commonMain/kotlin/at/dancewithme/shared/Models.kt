package at.dancewithme.shared

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// What the DanceWithMeReST server sends and expects (same JSON as the Android app).
// Lists the server may leave out are nullable; use the *List helpers.

// ---- login ----

@Serializable
data class LoginRequest(val email: String, val password: String, val device: String)

@Serializable
data class RegisterRequest(val nickname: String, val email: String, val password: String, val device: String)

@Serializable
data class GoogleLoginRequest(val idToken: String, val device: String)

@Serializable
data class AuthUser(
    val id: Long,
    val nickname: String,
    /** the login; null only for old accounts the admin has not given an e-mail yet */
    val email: String? = null,
    val role: String = "USER",
    val google: Boolean = false,
    /** false for accounts that only use Google; null from older servers */
    val hasPassword: Boolean? = null,
    /** teacher tools shown (switched in the Profile tab) */
    val teacherMode: Boolean = false,
    /** terms of use accepted; null from older servers, which do not ask */
    val termsAccepted: Boolean? = null
)

@Serializable
data class TeacherModeRequest(val enabled: Boolean)

/** [password] = null for accounts that only use Google */
@Serializable
data class DeleteAccountRequest(val password: String?)

@Serializable
data class LoginResponse(
    val token: String,
    val expiresAt: String = "",
    val user: AuthUser,
    val newAccount: Boolean = false
) {
    /** for Swift, where names starting with "new" mean something else */
    val isFirstLogin: Boolean get() = newAccount
}

/** What the server allows on the login screen. */
@Serializable
data class AuthConfig(val registrationEnabled: Boolean = true, val googleEnabled: Boolean = false)

// ---- people ----

/** Teacher or assistant of a course: an app user ([id]) or just a name. */
@Serializable
data class PersonRef(val id: Long? = null, val name: String = "")

/** Someone to pick as teacher or assistant (nickname and photo, no e-mail). */
@Serializable
data class Person(val id: Long, val nickname: String, val hasPhoto: Boolean = false)

@Serializable
data class User(val id: Long, val nickname: String, val email: String? = null, val role: String? = null)

// ---- courses ----

@Serializable
data class Course(
    val id: Long,
    val course: String,
    val startDate: String,
    val endDate: String,
    val teacher: String? = null,
    val assistant: String? = null
)

/** One weekly timetable slot, as returned by GET /api/courses/schedule. */
@Serializable
data class ScheduleSlot(
    val courseId: Long,
    val course: String,
    val dayOfWeek: String,   // MONDAY … SUNDAY
    val startTime: String,   // 17:30:00
    val endTime: String,
    val startDate: String,   // 2026-10-05
    val endDate: String,
    val teacher: String? = null,
    val assistant: String? = null,
    val signedUp: Boolean = false,
    /** app users behind teacher / assistant (for their photos); null = name only */
    val teacherId: Long? = null,
    /** first assistant only (older servers); use [assistantList] */
    val assistantId: Long? = null,
    /** the logged-in user teaches it: tapping it shows the sign-ups */
    val teaching: Boolean = false,
    val assistants: List<PersonRef>? = null
) {
    /** all assistants; empty = none */
    val assistantList: List<PersonRef>
        get() = assistants ?: listOfNotNull(assistant?.let { PersonRef(assistantId, it) })
}

/** One sign-up as the course's teachers see it. */
@Serializable
data class CourseStudent(
    val userId: Long,
    val nickname: String,
    val hasPhoto: Boolean = false,
    val paid: Boolean = false,
    /** contact; null for old accounts without e-mail */
    val email: String? = null
)

@Serializable
data class PaidRequest(val paid: Boolean)

/** The teacher behind an invite code, as the server returns it. */
@Serializable
data class JoinTeacher(
    val teacherId: Long,
    val teacher: String,
    /** the teacher's courses that have not ended yet */
    val courseCount: Long = 0,
    val joined: Boolean = false,
    /** the code is the logged-in user's own */
    val own: Boolean = false
)

// ---- events ----

@Serializable
data class Event(
    val id: Long,
    val event: String,
    val eventDate: String,          // 2026-11-20
    val endDate: String? = null,    // last day of multi-day events
    val startTime: String? = null,  // 21:00:00
    val location: String? = null,
    val url: String? = null,
    /** "description" on the server; renamed because Swift objects already have a description */
    @SerialName("description") val details: String? = null,
    val source: String? = null      // web site it was found on, null = entered by the school
)

// ---- messages ----

/** userId = one student; else courseId = one course; neither = all own students */
@Serializable
data class SendMessageRequest(val courseId: Long?, val text: String, val userId: Long? = null)

@Serializable
data class SendMessageResponse(val recipients: Int = 0)

@Serializable
data class Inbox(val unread: Long = 0, val messages: List<InboxMessage>? = null) {
    val messageList: List<InboxMessage> get() = messages.orEmpty()
}

/** A message from a teacher, as the student sees it. */
@Serializable
data class InboxMessage(
    val id: Long,
    val from: String,
    val fromId: Long? = null,
    /** null = sent to all of the teacher's students */
    val course: String? = null,
    val text: String,
    /** ISO instant, e.g. 2026-12-17T21:40:00Z */
    val sentAt: String,
    val read: Boolean = false,
    /** sent to this student only */
    val direct: Boolean = false
)

// ---- teacher: own courses ----

/** A weekly slot as the server sends and expects it ("TUESDAY", "19:30"). */
@Serializable
data class WeeklySlot(val dayOfWeek: String, val startTime: String, val endTime: String)

/** A course as GET /api/admin/courses returns it. */
@Serializable
data class AdminCourse(
    val id: Long,
    val course: String,
    val startDate: String,
    val endDate: String,
    val teacher: String? = null,
    val assistant: String? = null,
    val slots: List<WeeklySlot>? = null,
    val dateCount: Int = 0,
    val studentCount: Long = 0,
    /** app users behind teacher / assistant; null = name only */
    val teacherId: Long? = null,
    val assistantId: Long? = null,
    /** the logged-in user may change this course */
    val canManage: Boolean = false,
    val assistants: List<PersonRef>? = null
) {
    val slotList: List<WeeklySlot> get() = slots.orEmpty()

    /** all assistants; older servers only send one */
    val assistantList: List<PersonRef>
        get() = assistants ?: listOfNotNull(assistant?.let { PersonRef(assistantId, it) })
}

/** Create / update. slots = null keeps the existing single dates. */
@Serializable
data class CourseRequest(
    val course: String,
    val startDate: String,
    val endDate: String,
    val teacher: String?,
    val slots: List<WeeklySlot>?,
    /** app user as teacher: the server then uses their nickname */
    val teacherId: Long? = null,
    /** all assistants; empty = none */
    val assistants: List<PersonRef> = emptyList()
)

/** Students who join with [code] see all of the teacher's courses. */
@Serializable
data class TeacherInvite(
    val code: String,
    /** the teacher's nickname */
    val teacher: String,
    val studentCount: Long = 0
)

// ---- training ----

@Serializable
data class TrainingPlaylist(val id: Long, val playlistId: String, val title: String? = null)

@Serializable
data class TrainingTikTok(val id: Long, val videoId: String, val url: String, val title: String? = null)

@Serializable
data class StyleContent(
    val style: String,
    val playlists: List<TrainingPlaylist>? = null,
    val tiktoks: List<TrainingTikTok>? = null,
    val name: String? = null,
    @SerialName("description") val about: String? = null
) {
    val playlistList: List<TrainingPlaylist> get() = playlists.orEmpty()
    val tiktokList: List<TrainingTikTok> get() = tiktoks.orEmpty()
}

@Serializable
data class TrackSetting(val videoId: String, val bpm: Int, val offsetMs: Int)

@Serializable
data class TrainingContent(
    val styles: List<StyleContent>? = null,
    val tracks: List<TrackSetting>? = null
) {
    fun forStyle(style: String): StyleContent? =
        styles.orEmpty().firstOrNull { it.style.equals(style, ignoreCase = true) }

    fun track(videoId: String): TrackSetting? =
        tracks.orEmpty().firstOrNull { it.videoId == videoId }
}

@Serializable
data class PlaylistRequest(val style: String, val playlist: String, val title: String? = null)

@Serializable
data class TikTokRequest(val style: String, val url: String, val title: String? = null)

@Serializable
data class TrackRequest(val bpm: Int, val offsetMs: Int)

/** A TikTok video of GET /api/training/videos. */
data class TrainingVideo(
    val id: String,
    val title: String,
    /** the TikTok description (with hashtags) */
    val caption: String,
    val category: String,
    /** cover image from TikTok (an https link that expires after some hours) */
    val coverUrl: String? = null
) {
    val embedUrl: String get() = "https://www.tiktok.com/embed/v2/$id"
}

/** A song as GET training/playlists/{playlistId}/songs returns it. */
@Serializable
internal data class PlaylistSong(val videoId: String, val title: String)

/** A song of a YouTube playlist. */
data class YouTubeTrack(val videoId: String, val title: String, val thumbnailUrl: String)
