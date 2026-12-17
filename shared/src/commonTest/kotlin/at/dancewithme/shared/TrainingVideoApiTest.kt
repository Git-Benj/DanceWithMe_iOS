package at.dancewithme.shared

import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.Test

class TrainingVideoApiTest {

    @Test
    fun keepsCoverUrlFromServer() {
        val videos = Training.parseVideos(
            """[{"id":"7301","title":"Basic step","description":"#bachata basics",
                "category":"BACHATA","coverUrl":"https://p16.tiktokcdn.com/cover.jpg","shareUrl":null}]"""
        )

        assertEquals(1, videos.size)
        assertEquals("7301", videos[0].id)
        assertEquals("BACHATA", videos[0].category)
        assertEquals("https://p16.tiktokcdn.com/cover.jpg", videos[0].coverUrl)
    }

    @Test
    fun missingOrUnsafeCoverBecomesNull() {
        val videos = Training.parseVideos(
            """[{"id":"1","category":"SON"},
                {"id":"2","category":"SON","coverUrl":null},
                {"id":"3","category":"SON","coverUrl":"http://insecure.example/c.jpg"},
                {"id":"4","category":"SON","coverUrl":"javascript:alert(1)"}]"""
        )

        assertEquals(listOf("1", "2", "3", "4"), videos.map { it.id })
        videos.forEach { assertNull(it.coverUrl) }
    }

    @Test
    fun skipsEntriesWithoutNumericIdOrCategory() {
        val videos = Training.parseVideos(
            """[{"id":"abc","category":"SON"},
                {"id":"12","category":""},
                {"category":"SON"},
                "not an object",
                {"id":"99","category":"AFRO"}]"""
        )

        assertEquals(listOf("99"), videos.map { it.id })
    }

    @Test
    fun blankTitleGetsDefault() {
        val video = Training.parseVideos("""[{"id":"5","title":"  ","category":"TIMBA"}]""").single()

        assertEquals("TikTok video", video.title)
        assertEquals("", video.caption)
    }

    @Test
    fun emptyOrNonArrayBodyGivesNoVideos() {
        assertTrue(Training.parseVideos(null).isEmpty())
        assertTrue(Training.parseVideos("").isEmpty())
        assertTrue(Training.parseVideos("""{"message":"oops"}""").isEmpty())
    }
}
