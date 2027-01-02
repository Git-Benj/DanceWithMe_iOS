package at.dancewithme.shared

import kotlinx.serialization.Serializable

/** The login saved on the phone (in the iOS Keychain). */
@Serializable
data class StoredSession(
    /** the login */
    val email: String,
    /** empty for Google logins */
    val password: String,
    val token: String,
    val userId: Long,
    val nickname: String,
    val role: String,
    val provider: String = PROVIDER_PASSWORD,
    /** null = saved by an older version: then on for teachers and admins */
    val teacherMode: Boolean? = null,
    /** false if the account only uses Google; null = saved by an older version */
    val hasPassword: Boolean? = null,
    /** null = unknown (saved by an older app version, or an older server) */
    val termsAccepted: Boolean? = null
) {
    /** The app asks for the terms of use before anything else. */
    val mustAcceptTerms: Boolean get() = termsAccepted == false

    val isGoogle: Boolean get() = provider == PROVIDER_GOOGLE

    /** Deleting the account asks for the password, if it has one. */
    val needsPasswordToDelete: Boolean get() = hasPassword ?: !isGoogle

    /** Teacher mode, switched in the Profile tab: shows the teacher tools. */
    val teacherModeOn: Boolean get() = teacherMode ?: Roles.isTeacher(role)

    /** School teachers and admins may also edit the training content. */
    val isTeacher: Boolean get() = Roles.isTeacher(role)

    fun toJson(): String = lenientJson.encodeToString(serializer(), this)

    companion object {
        const val PROVIDER_PASSWORD = "password"
        const val PROVIDER_GOOGLE = "google"

        fun fromJson(json: String?): StoredSession? =
            json?.let { runCatching { lenientJson.decodeFromString(serializer(), it) }.getOrNull() }
    }
}

/** Where the login is kept; the iOS app implements it with the Keychain. */
interface SessionStore {
    fun load(): String?
    fun save(json: String)
    fun clear()
}

/** Login state of the app. */
sealed class AuthState {
    /** Reading the saved login at app start. */
    data object Checking : AuthState()
    data class LoggedOut(val message: String? = null) : AuthState()
    data class LoggedIn(val session: StoredSession) : AuthState()
}

/** A failed server call with a text for the user (the server's "message", or "No connection to the server"). */
class ApiException(message: String, val status: Int = 0) : Exception(message)
