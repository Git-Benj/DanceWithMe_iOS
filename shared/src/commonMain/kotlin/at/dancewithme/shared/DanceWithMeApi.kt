package at.dancewithme.shared

import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.engine.HttpClientEngine
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.plugins.contentnegotiation.ContentNegotiation
import io.ktor.client.plugins.defaultRequest
import io.ktor.client.request.HttpRequestBuilder
import io.ktor.client.request.header
import io.ktor.client.request.parameter
import io.ktor.client.request.request
import io.ktor.client.request.setBody
import io.ktor.client.request.url
import io.ktor.client.statement.HttpResponse
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.HttpMethod
import io.ktor.http.HttpStatusCode
import io.ktor.http.contentType
import io.ktor.http.encodeURLPathPart
import io.ktor.http.isSuccess
import io.ktor.serialization.kotlinx.json.json
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull

/**
 * The one place for the backend address and HTTP calls (DanceWithMeReST, the same server as the Android app).
 *
 * Every request carries "Authorization: Bearer <token>". If the server answers 401 (token expired),
 * it logs in again with the saved login and repeats the request once.
 *
 * Login state: [state], and [observe] for the SwiftUI app.
 *
 * @param baseUrl e.g. "https://example.org/api/" (with the trailing slash)
 * @param deviceName shown on the server's session list, e.g. "Apple iPhone 16"
 */
class DanceWithMeApi(
    baseUrl: String,
    private val store: SessionStore,
    private val deviceName: String,
    engine: HttpClientEngine?
) {

    constructor(baseUrl: String, store: SessionStore, deviceName: String) : this(baseUrl, store, deviceName, null)

    val baseUrl: String = if (baseUrl.endsWith("/")) baseUrl else "$baseUrl/"

    private val client: HttpClient = (if (engine != null) HttpClient(engine) else HttpClient()).config {
        expectSuccess = false
        install(ContentNegotiation) { json(lenientJson) }
        install(HttpTimeout) {
            connectTimeoutMillis = 10_000
            requestTimeoutMillis = 30_000
        }
        defaultRequest {
            // Free ngrok tunnels can show a browser warning page instead of the API answer;
            // this header tells ngrok to skip it. Harmless for any other server.
            header("ngrok-skip-browser-warning", "true")
        }
    }

    // ---------------------------------------------------------------- login state

    var session: StoredSession? = null
        private set

    var state: AuthState = AuthState.Checking
        private set(value) {
            field = value
            listeners.forEach { it(value) }
        }

    private val listeners = mutableListOf<(AuthState) -> Unit>()
    private val renewLock = Mutex()

    /** Called with the current state right away and on every change. */
    fun observe(listener: (AuthState) -> Unit) {
        listeners += listener
        listener(state)
    }

    /** The login token, for the few calls the app makes itself (photos). */
    val token: String? get() = session?.token

    /** At app start: logs in automatically with the saved login. */
    @Throws(Exception::class)
    suspend fun autoLogin() {
        val saved = StoredSession.fromJson(store.load())
        if (saved == null) {
            state = AuthState.LoggedOut()
            return
        }
        session = saved
        try {
            val response = client.request {
                method = HttpMethod.Get
                url(baseUrl + "auth/me")
                header("Authorization", "Bearer ${saved.token}")
            }
            when {
                response.status.isSuccess() -> {
                    val me: AuthUser = response.body()
                    val updated = saved.copy(
                        userId = me.id,
                        nickname = me.nickname,
                        role = me.role,
                        teacherMode = me.teacherMode,
                        hasPassword = me.hasPassword,
                        termsAccepted = me.termsAccepted,
                        email = me.email ?: saved.email
                    )
                    loggedIn(updated)
                }
                response.status == HttpStatusCode.Unauthorized -> renewExpiredLogin(saved)
                else -> loggedIn(saved) // server problem: keep the user logged in
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            loggedIn(saved) // offline: keep the user logged in, screens show their own errors
        }
    }

    /** The token was not used for a long time and expired: log in again with what we saved. */
    private suspend fun renewExpiredLogin(saved: StoredSession) {
        if (saved.isGoogle) {
            clearLocal("Please sign in with Google again.")
            return
        }
        try {
            login(saved.email, saved.password)
        } catch (e: ApiException) {
            clearLocal(if (e.status == 401) "Your password has changed. Please log in again." else e.message)
        }
    }

    @Throws(Exception::class)
    suspend fun authConfig(): AuthConfig = plain(HttpMethod.Get, "auth/config")

    @Throws(Exception::class)
    suspend fun login(email: String, password: String): LoginResponse {
        val response: LoginResponse = plain(HttpMethod.Post, "auth/login", LoginRequest(email.trim(), password, deviceName))
        startSession(response, StoredSession.PROVIDER_PASSWORD, password, typedLogin = email.trim())
        return response
    }

    @Throws(Exception::class)
    suspend fun register(nickname: String, email: String, password: String): LoginResponse {
        val response: LoginResponse = plain(
            HttpMethod.Post, "auth/register",
            RegisterRequest(nickname.trim(), email.trim(), password, deviceName)
        )
        startSession(response, StoredSession.PROVIDER_PASSWORD, password)
        return response
    }

    /** Sign in or register with a Google ID token (from the Google Sign-In SDK). */
    @Throws(Exception::class)
    suspend fun loginWithGoogle(idToken: String): LoginResponse {
        val response: LoginResponse = plain(HttpMethod.Post, "auth/google", GoogleLoginRequest(idToken, deviceName))
        startSession(response, StoredSession.PROVIDER_GOOGLE, "")
        return response
    }

    private fun startSession(response: LoginResponse, provider: String, password: String, typedLogin: String? = null) {
        loggedIn(
            StoredSession(
                email = response.user.email ?: typedLogin.orEmpty(),
                password = password,
                token = response.token,
                userId = response.user.id,
                nickname = response.user.nickname,
                role = response.user.role,
                provider = provider,
                teacherMode = response.user.teacherMode,
                hasPassword = response.user.hasPassword,
                termsAccepted = response.user.termsAccepted
            )
        )
    }

    /** Ends the login at the server (best effort) and deletes everything saved on the phone. */
    @Throws(Exception::class)
    suspend fun logout() {
        session?.let { current ->
            withTimeoutOrNull(3000) {
                runCatching {
                    client.request {
                        method = HttpMethod.Post
                        url(baseUrl + "auth/logout")
                        header("Authorization", "Bearer ${current.token}")
                    }
                }
            }
        }
        clearLocal(null)
    }

    /**
     * Deletes the account at the server and the login saved on the phone.
     * If the server refuses (e.g. wrong password), the user stays logged in.
     *
     * [password] is required if the account has one ([StoredSession.needsPasswordToDelete]).
     */
    @Throws(Exception::class)
    suspend fun deleteAccount(password: String?) {
        call<Unit>(HttpMethod.Delete, "auth/me", DeleteAccountRequest(password))
        clearLocal(null)
    }

    /** Switch between student and teacher (Profile tab). The server remembers it for all devices. */
    @Throws(Exception::class)
    suspend fun setTeacherMode(enabled: Boolean) {
        val me: AuthUser = call(HttpMethod.Put, "auth/me/teacher-mode", TeacherModeRequest(enabled))
        session?.let { loggedIn(it.copy(role = me.role, teacherMode = me.teacherMode)) }
    }

    /** The user accepted the terms of use. The server remembers it for all devices. */
    @Throws(Exception::class)
    suspend fun acceptTerms() {
        val me: AuthUser = call(HttpMethod.Put, "auth/me/terms")
        session?.let { loggedIn(it.copy(termsAccepted = me.termsAccepted)) }
    }

    private fun loggedIn(newSession: StoredSession) {
        session = newSession
        store.save(newSession.toJson())
        state = AuthState.LoggedIn(newSession)
    }

    private fun clearLocal(message: String?) {
        session = null
        store.clear()
        state = AuthState.LoggedOut(message)
    }

    /**
     * Got 401 with [failedToken]: logs in again with the saved password.
     * Returns the new token, or null (then the user sees the login screen).
     * Google logins cannot be renewed without the screen, but tokens are extended on every
     * use, so this only happens after months without using the app.
     */
    private suspend fun renew(failedToken: String?): String? = renewLock.withLock {
        val current = session ?: return@withLock null
        // another request already got a new token
        if (failedToken != null && current.token != failedToken) return@withLock current.token
        if (current.isGoogle) {
            clearLocal("Please sign in with Google again.")
            return@withLock null
        }
        try {
            login(current.email, current.password).token
        } catch (e: ApiException) {
            if (e.status == 401) clearLocal("Your password has changed. Please log in again.")
            null
        }
    }

    // ---------------------------------------------------------------- HTTP

    /** Login calls: no token, no renewal. */
    private suspend inline fun <reified T> plain(method: HttpMethod, path: String, body: Any? = null): T {
        val response = send(method, path, body, token = null)
        return read(response)
    }

    /** Everything else: with the token, logs in again once on 401. */
    private suspend inline fun <reified T> call(
        method: HttpMethod,
        path: String,
        body: Any? = null,
        noinline params: HttpRequestBuilder.() -> Unit = {}
    ): T {
        val used = session?.token
        var response = send(method, path, body, used, params)
        if (response.status == HttpStatusCode.Unauthorized) {
            val renewed = renew(used) ?: throw ApiException("Please log in again.", 401)
            response = send(method, path, body, renewed, params)
        }
        return read(response)
    }

    private suspend fun send(
        method: HttpMethod,
        path: String,
        body: Any?,
        token: String?,
        params: HttpRequestBuilder.() -> Unit = {}
    ): HttpResponse =
        try {
            client.request {
                this.method = method
                url(baseUrl + path)
                params()
                if (token != null) header("Authorization", "Bearer $token")
                if (body != null) {
                    contentType(ContentType.Application.Json)
                    setBody(body)
                }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            throw ApiException("No connection to the server")
        }

    private suspend inline fun <reified T> read(response: HttpResponse): T {
        if (!response.status.isSuccess()) {
            throw ApiException(errorMessage(response.status.value, runCatching { response.bodyAsText() }.getOrNull()), response.status.value)
        }
        if (T::class == Unit::class) return Unit as T
        if (T::class == String::class) return response.bodyAsText() as T
        return try {
            response.body()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            throw ApiException("The server sent something unexpected", response.status.value)
        }
    }

    // ---------------------------------------------------------------- courses

    /** Weekly timetable; "signedUp" refers to the logged-in user. */
    @Throws(Exception::class)
    suspend fun schedule(): List<ScheduleSlot> = call(HttpMethod.Get, "courses/schedule")

    /** Courses the logged-in user signed up for. */
    @Throws(Exception::class)
    suspend fun myCourses(): List<Course> = call(HttpMethod.Get, "users/${userId()}/courses")

    @Throws(Exception::class)
    suspend fun signUp(courseId: Long) {
        call<String>(HttpMethod.Post, "users/${userId()}/courses/$courseId")
    }

    @Throws(Exception::class)
    suspend fun signOff(courseId: Long) {
        call<Unit>(HttpMethod.Delete, "users/${userId()}/courses/$courseId")
    }

    /** Teachers of the course: who signed up and who has paid. */
    @Throws(Exception::class)
    suspend fun students(courseId: Long): List<CourseStudent> = call(HttpMethod.Get, "courses/$courseId/students")

    @Throws(Exception::class)
    suspend fun setPaid(courseId: Long, userId: Long, paid: Boolean): CourseStudent =
        call(HttpMethod.Put, "courses/$courseId/students/$userId/paid", PaidRequest(paid))

    /** Whose invite code it is. */
    @Throws(Exception::class)
    suspend fun previewJoin(code: String): JoinTeacher = call(HttpMethod.Get, "teachers/join/$code")

    /** Join a teacher with their invite code: their courses then show up in the schedule. */
    @Throws(Exception::class)
    suspend fun join(code: String): JoinTeacher = call(HttpMethod.Post, "teachers/join/$code")

    // ---------------------------------------------------------------- events, users, messages

    @Throws(Exception::class)
    suspend fun events(): List<Event> = call(HttpMethod.Get, "events")

    @Throws(Exception::class)
    suspend fun user(id: Long): User = call(HttpMethod.Get, "users/$id")

    @Throws(Exception::class)
    suspend fun deletePhoto() {
        call<Unit>(HttpMethod.Delete, "users/${userId()}/foto")
    }

    /** Teacher mode: people to pick as teacher / assistant. */
    @Throws(Exception::class)
    suspend fun people(query: String?): List<Person> =
        call(HttpMethod.Get, "admin/people") { query?.takeIf { it.isNotBlank() }?.let { parameter("q", it) } }

    /** Photo of someone who teaches a course (owner, teacher or assistant) or a student. */
    fun personPhotoUrl(userId: Long): String = "${baseUrl}people/$userId/foto"

    /** The logged-in user's own photo; [version] makes the image cache load it again after a change. */
    fun ownPhotoUrl(version: Int): String = "${baseUrl}users/${session?.userId ?: -1}/foto?v=$version"

    /** PUT target for a new profile photo (multipart, part name "file"). */
    fun ownPhotoUploadUrl(): String = "${baseUrl}users/${session?.userId ?: -1}/foto"

    /** userId = one student; else courseId = one course; neither = all own students */
    @Throws(Exception::class)
    suspend fun sendMessage(courseId: Long?, userId: Long?, text: String): SendMessageResponse =
        call(HttpMethod.Post, "messages", SendMessageRequest(courseId, text, userId))

    /** own inbox, newest first */
    @Throws(Exception::class)
    suspend fun inbox(): Inbox = call(HttpMethod.Get, "messages")

    @Throws(Exception::class)
    suspend fun markMessagesRead() {
        call<Unit>(HttpMethod.Post, "messages/read")
    }

    // ---------------------------------------------------------------- reporting and blocking

    /** [messageId] = a message of the own inbox; without it the person is reported */
    @Throws(Exception::class)
    suspend fun report(userId: Long, messageId: Long?, reason: ReportReason, details: String) {
        call<Unit>(HttpMethod.Post, "reports", Moderation.request(userId, messageId, reason, details))
    }

    /** the people the user blocked */
    @Throws(Exception::class)
    suspend fun blockedPeople(): List<BlockedPerson> = call(HttpMethod.Get, "blocks")

    /** Ends all contact with a person; the server also deletes course sign-ups between the two. */
    @Throws(Exception::class)
    suspend fun block(userId: Long) {
        call<Unit>(HttpMethod.Put, "blocks/$userId")
    }

    @Throws(Exception::class)
    suspend fun unblock(userId: Long) {
        call<Unit>(HttpMethod.Delete, "blocks/$userId")
    }

    // ---------------------------------------------------------------- teacher

    @Throws(Exception::class)
    suspend fun adminCourses(): List<AdminCourse> = call(HttpMethod.Get, "admin/courses")

    @Throws(Exception::class)
    suspend fun createCourse(request: CourseRequest): AdminCourse = call(HttpMethod.Post, "admin/courses", request)

    @Throws(Exception::class)
    suspend fun updateCourse(id: Long, request: CourseRequest): AdminCourse = call(HttpMethod.Put, "admin/courses/$id", request)

    @Throws(Exception::class)
    suspend fun deleteCourse(id: Long) {
        call<Unit>(HttpMethod.Delete, "admin/courses/$id")
    }

    /** The teacher's own invite code; the server creates it on first use. */
    @Throws(Exception::class)
    suspend fun myInvite(): TeacherInvite = call(HttpMethod.Post, "admin/my-invite")

    /** New invite code: links and QR codes shared before stop working, students stay. */
    @Throws(Exception::class)
    suspend fun renewMyInvite(): TeacherInvite = call(HttpMethod.Post, "admin/my-invite/renew")

    /** The teacher's own courses with all sign-ups, merged into one student list. */
    @Throws(Exception::class)
    suspend fun myStudents(): List<MyCourses.Student> {
        val courses = adminCourses().filter { it.canManage }
        return MyCourses.students(courses.map { MyCourses.CourseSignUps(it, students(it.id)) })
    }

    // ---------------------------------------------------------------- training

    @Throws(Exception::class)
    suspend fun trainingContent(): TrainingContent = call(HttpMethod.Get, "training/content")

    @Throws(Exception::class)
    suspend fun addPlaylist(style: String, playlist: String, title: String?): TrainingPlaylist =
        call(HttpMethod.Post, "teacher/training/playlists", PlaylistRequest(style, playlist, title))

    @Throws(Exception::class)
    suspend fun deletePlaylist(id: Long) {
        call<Unit>(HttpMethod.Delete, "teacher/training/playlists/$id")
    }

    @Throws(Exception::class)
    suspend fun addTikTok(style: String, url: String, title: String?): TrainingTikTok =
        call(HttpMethod.Post, "teacher/training/tiktoks", TikTokRequest(style, url, title))

    @Throws(Exception::class)
    suspend fun deleteTikTok(id: Long) {
        call<Unit>(HttpMethod.Delete, "teacher/training/tiktoks/$id")
    }

    @Throws(Exception::class)
    suspend fun saveTrack(videoId: String, bpm: Int, offsetMs: Int): TrackSetting =
        call(HttpMethod.Put, "teacher/training/tracks/${videoId.encodeURLPathPart()}", TrackRequest(bpm, offsetMs))

    @Throws(Exception::class)
    suspend fun deleteTrack(videoId: String) {
        call<Unit>(HttpMethod.Delete, "teacher/training/tracks/${videoId.encodeURLPathPart()}")
    }

    /** TikTok videos the server found for the dance styles. */
    @Throws(Exception::class)
    suspend fun trainingVideos(): List<TrainingVideo> {
        val body = try {
            call<String>(HttpMethod.Get, "training/videos")
        } catch (e: ApiException) {
            // 503 = the server has no working TikTok token (older servers send no text)
            if (e.status == 503 && e.message.orEmpty().startsWith("Server returned HTTP")) {
                throw ApiException("TikTok is not connected on the server. An admin has to connect it (admin page, TikTok tab).", 503)
            }
            throw e
        }
        return Training.parseVideos(body)
    }

    /** Songs of YouTube playlists; the server reads them, so the app needs no YouTube key. */
    @Throws(Exception::class)
    suspend fun songs(playlistIds: List<String>): List<YouTubeTrack> =
        playlistIds
            .flatMap { call<List<PlaylistSong>>(HttpMethod.Get, "training/playlists/$it/songs") }
            .distinctBy { it.videoId }
            .map { YouTubeTrack(it.videoId, it.title, "https://i.ytimg.com/vi/${it.videoId}/mqdefault.jpg") }

    private fun userId(): Long = session?.userId ?: throw ApiException("Not logged in", 401)

    companion object {
        /** Turns a failed HTTP response into a readable message. */
        fun errorMessage(code: Int, body: String?): String = ApiErrors.message(code, body)
    }
}

/** Texts for failed server calls (also for the few calls the iOS app makes itself). */
object ApiErrors {
    private val messagePattern = Regex("\"message\"\\s*:\\s*\"([^\"]+)\"")

    /** The server's "message", else "Server returned HTTP 500". */
    fun message(code: Int, body: String?): String =
        body?.let { messagePattern.find(it)?.groupValues?.get(1) }?.takeIf { it.isNotBlank() }
            ?: "Server returned HTTP $code"
}
