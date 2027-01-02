package at.dancewithme.shared

import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.client.request.HttpRequestData
import io.ktor.client.engine.mock.toByteArray
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpMethod
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue

class DanceWithMeApiTest {

    private class MemoryStore(var json: String? = null) : SessionStore {
        override fun load() = json
        override fun save(json: String) { this.json = json }
        override fun clear() { json = null }
    }

    private val jsonHeaders = headersOf(HttpHeaders.ContentType, "application/json")

    private fun loginJson(token: String) =
        """{"token":"$token","expiresAt":"x","user":{"id":7,"nickname":"Ana","email":"ana@x.at","role":"USER","teacherMode":false}}"""

    private fun api(store: SessionStore, handler: suspend (HttpRequestData) -> Pair<HttpStatusCode, String>): Pair<DanceWithMeApi, MutableList<HttpRequestData>> {
        val requests = mutableListOf<HttpRequestData>()
        val engine = MockEngine { request ->
            requests += request
            val (status, body) = handler(request)
            respond(body, status, jsonHeaders)
        }
        return DanceWithMeApi("https://example.org/api", store, "Test iPhone", engine) to requests
    }

    @Test
    fun loginSavesTheSessionAndSendsTheToken() = runTest {
        val store = MemoryStore()
        val (api, requests) = api(store) { request ->
            when (request.url.encodedPath) {
                "/api/auth/login" -> HttpStatusCode.OK to loginJson("t1")
                "/api/courses/schedule" -> HttpStatusCode.OK to
                    """[{"courseId":1,"course":"Casino","dayOfWeek":"MONDAY","startTime":"19:00:00","endTime":"20:00:00",
                        "startDate":"2026-10-01","endDate":"2027-01-31","teacher":"Benj","signedUp":true,"extra":"ignored"}]"""
                else -> HttpStatusCode.NotFound to "{}"
            }
        }
        api.login(" ana@x.at ", "secret")
        assertIs<AuthState.LoggedIn>(api.state)
        assertEquals("t1", StoredSession.fromJson(store.json)?.token)
        assertEquals("ana@x.at", StoredSession.fromJson(store.json)?.email)

        val slots = api.schedule()
        assertEquals("Casino", slots.single().course)
        assertTrue(slots.single().signedUp)
        assertEquals("Bearer t1", requests.last().headers[HttpHeaders.Authorization])
        assertEquals("true", requests.last().headers["ngrok-skip-browser-warning"])
    }

    @Test
    fun theTermsAreAskedUntilTheyAreAccepted() = runTest {
        val store = MemoryStore()
        fun user(accepted: Boolean) = """{"id":7,"nickname":"Ana","email":"ana@x.at","role":"USER","termsAccepted":$accepted}"""
        val (api, requests) = api(store) { request ->
            when (request.url.encodedPath) {
                "/api/auth/login" -> HttpStatusCode.OK to """{"token":"t1","expiresAt":"x","user":${user(false)}}"""
                "/api/auth/me/terms" -> HttpStatusCode.OK to user(true)
                else -> HttpStatusCode.NotFound to "{}"
            }
        }
        api.login("ana@x.at", "secret")
        assertTrue(api.session!!.mustAcceptTerms)
        api.acceptTerms()
        assertEquals(HttpMethod.Put, requests.last().method)
        assertFalse(api.session!!.mustAcceptTerms)
        assertEquals(true, StoredSession.fromJson(store.json)?.termsAccepted)
        // older servers do not send the field and do not ask
        assertFalse(StoredSession("a@x.at", "s", "t", 7, "Ana", "USER").mustAcceptTerms)
    }

    @Test
    fun reportsAndBlocks() = runTest {
        val (api, requests) = api(MemoryStore()) { request ->
            when (request.url.encodedPath) {
                "/api/auth/login" -> HttpStatusCode.OK to loginJson("t1")
                "/api/reports" -> HttpStatusCode.Created to ""
                "/api/blocks/2" -> HttpStatusCode.NoContent to ""
                "/api/blocks" -> HttpStatusCode.OK to """[{"id":2,"nickname":"Benj"}]"""
                else -> HttpStatusCode.NotFound to "{}"
            }
        }
        api.login("ana@x.at", "secret")
        api.report(userId = 2, messageId = 50, reason = ReportReason.HATE, details = "  bad  ")
        val body = requests.last().body.toByteArray().decodeToString()
        listOf("\"messageId\":50", "\"reason\":\"HATE\"", "\"details\":\"bad\"").forEach { assertTrue(it in body, body) }
        api.block(2)
        assertEquals(HttpMethod.Put, requests.last().method)
        assertEquals(listOf(BlockedPerson(2, "Benj")), api.blockedPeople())
        api.unblock(2)
        assertEquals(HttpMethod.Delete, requests.last().method)
        assertNull(Moderation.request(2, null, ReportReason.SPAM, "   ").details)
    }

    @Test
    fun songsComeFromTheServerWithoutDuplicates() = runTest {
        val store = MemoryStore(StoredSession("ana@x.at", "secret", "t1", 7, "Ana", "USER").toJson())
        val (api, requests) = api(store) { request ->
            when (request.url.encodedPath) {
                "/api/auth/me" -> HttpStatusCode.OK to """{"id":7,"nickname":"Ana","email":"ana@x.at","role":"USER","teacherMode":false}"""
                "/api/training/playlists/PL1/songs" -> HttpStatusCode.OK to
                    """[{"videoId":"aaaaaaaaaaa","title":"Song A"},{"videoId":"bbbbbbbbbbb","title":"Song B"}]"""
                "/api/training/playlists/PL2/songs" -> HttpStatusCode.OK to """[{"videoId":"aaaaaaaaaaa","title":"Song A"}]"""
                else -> HttpStatusCode.NotFound to "{}"
            }
        }
        api.autoLogin()
        val songs = api.songs(listOf("PL1", "PL2"))
        assertEquals(listOf("Song A", "Song B"), songs.map { it.title })
        assertEquals("https://i.ytimg.com/vi/aaaaaaaaaaa/mqdefault.jpg", songs.first().thumbnailUrl)
        assertTrue(requests.all { it.url.host == "example.org" })
        assertEquals("Bearer t1", requests.last().headers[HttpHeaders.Authorization])
    }

    @Test
    fun expiredTokenIsRenewedOnce() = runTest {
        val store = MemoryStore(
            StoredSession("ana@x.at", "secret", "old", 7, "Ana", "USER").toJson()
        )
        val (api, requests) = api(store) { request ->
            val auth = request.headers[HttpHeaders.Authorization]
            when {
                request.url.encodedPath == "/api/auth/me" -> HttpStatusCode.OK to
                    """{"id":7,"nickname":"Ana","email":"ana@x.at","role":"USER"}"""
                request.url.encodedPath == "/api/auth/login" -> HttpStatusCode.OK to loginJson("new")
                auth == "Bearer old" -> HttpStatusCode.Unauthorized to """{"message":"expired"}"""
                else -> HttpStatusCode.OK to """{"unread":2,"messages":[{"id":1,"from":"Benj","text":"Hi","sentAt":"2026-12-17T10:00:00Z"}]}"""
            }
        }
        api.autoLogin()
        val inbox = api.inbox()
        assertEquals(2L, inbox.unread)
        assertEquals("Benj", inbox.messageList.single().from)
        assertEquals("Bearer new", requests.last().headers[HttpHeaders.Authorization])
        assertEquals("new", api.token)
    }

    @Test
    fun googleLoginThatExpiredLogsOut() = runTest {
        val store = MemoryStore(
            StoredSession("ana@x.at", "", "old", 7, "Ana", "USER", StoredSession.PROVIDER_GOOGLE).toJson()
        )
        val (api, _) = api(store) { HttpStatusCode.Unauthorized to "{}" }
        api.autoLogin()
        val state = assertIs<AuthState.LoggedOut>(api.state)
        assertEquals("Please sign in with Google again.", state.message)
        assertNull(store.json)
    }

    @Test
    fun deletingTheAccountSendsThePasswordAndForgetsTheLogin() = runTest {
        val store = MemoryStore()
        val (api, requests) = api(store) { request ->
            if (request.url.encodedPath == "/api/auth/login") HttpStatusCode.OK to loginJson("t1")
            else HttpStatusCode.NoContent to ""
        }
        api.login("ana@x.at", "secret")
        api.deleteAccount("secret")

        val sent = requests.last()
        assertEquals(HttpMethod.Delete, sent.method)
        assertEquals("https://example.org/api/auth/me", sent.url.toString())
        assertEquals("Bearer t1", sent.headers[HttpHeaders.Authorization])
        assertEquals("""{"password":"secret"}""", sent.body.toByteArray().decodeToString())
        assertEquals(AuthState.LoggedOut(), api.state)
        assertNull(api.session)
        assertNull(store.json)
    }

    @Test
    fun wrongPasswordKeepsTheAccountAndTheLogin() = runTest {
        val store = MemoryStore()
        val (api, _) = api(store) { request ->
            if (request.url.encodedPath == "/api/auth/login") HttpStatusCode.OK to loginJson("t1")
            else HttpStatusCode.Forbidden to """{"status":403,"message":"Wrong password"}"""
        }
        api.login("ana@x.at", "secret")
        val error = assertFailsWith<ApiException> { api.deleteAccount("nope") }
        assertEquals("Wrong password", error.message)
        assertIs<AuthState.LoggedIn>(api.state)
        assertEquals("t1", StoredSession.fromJson(store.json)?.token)
    }

    @Test
    fun onlyAccountsWithAPasswordAreAskedForIt() = runTest {
        val (api, requests) = api(MemoryStore()) { request ->
            if (request.url.encodedPath == "/api/auth/google") HttpStatusCode.OK to
                """{"token":"g1","expiresAt":"x","user":{"id":7,"nickname":"Ana","email":"ana@x.at","google":true,"hasPassword":false}}"""
            else HttpStatusCode.NoContent to ""
        }
        api.loginWithGoogle("id-token")
        assertFalse(api.session!!.needsPasswordToDelete)
        api.deleteAccount(null)
        assertEquals("{}", requests.last().body.toByteArray().decodeToString())

        val google = StoredSession("a@b.at", "", "t", 1, "A", "USER", StoredSession.PROVIDER_GOOGLE)
        // logged in with Google, but the account also has a password
        assertTrue(google.copy(hasPassword = true).needsPasswordToDelete)
        // logins saved by older versions: by the kind of login
        assertFalse(google.needsPasswordToDelete)
        assertTrue(google.copy(provider = StoredSession.PROVIDER_PASSWORD).needsPasswordToDelete)
    }

    @Test
    fun serverMessageBecomesTheError() = runTest {
        val (api, _) = api(MemoryStore()) { HttpStatusCode.BadRequest to """{"message":"E-mail already taken"}""" }
        val error = assertFailsWith<ApiException> { api.register("Ana", "ana@x.at", "secret") }
        assertEquals("E-mail already taken", error.message)
        assertEquals(400, error.status)
        assertIs<AuthState.Checking>(api.state)
    }

    @Test
    fun noSavedLoginMeansLoggedOut() = runTest {
        val (api, _) = api(MemoryStore()) { HttpStatusCode.OK to "{}" }
        val states = mutableListOf<AuthState>()
        api.observe { states += it }
        api.autoLogin()
        assertEquals(listOf(AuthState.Checking, AuthState.LoggedOut()), states)
    }

    @Test
    fun errorMessageFallsBackToTheStatus() {
        assertEquals("Server returned HTTP 500", DanceWithMeApi.errorMessage(500, "<html>"))
        assertEquals("Nope", DanceWithMeApi.errorMessage(403, """{"status":403,"message":"Nope"}"""))
    }
}
