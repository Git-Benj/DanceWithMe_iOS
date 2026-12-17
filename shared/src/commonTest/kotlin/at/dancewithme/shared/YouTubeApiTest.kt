package at.dancewithme.shared

import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.test.Test

class YouTubeApiTest {

    private fun parse(json: String) =
        YouTubePlaylists.parsePage(json)

    @Test
    fun skipsDeletedAndBrokenVideos() {
        val tracks = parse(
            """{"items":[
                {"snippet":{"title":"Song A","thumbnails":{"medium":{"url":"https://i.ytimg.com/a.jpg"}}},
                 "contentDetails":{"videoId":"aaaaaaaaaaa"}},
                {"snippet":{"title":"Deleted video","thumbnails":{}},"contentDetails":{"videoId":"bbbbbbbbbbb"}},
                {"snippet":{"title":"No id"},"contentDetails":{}},
                {"snippet":{"title":" ","thumbnails":{"default":{"url":"https://i.ytimg.com/c.jpg"}}},
                 "contentDetails":{"videoId":"ccccccccccc"}}
            ],"nextPageToken":"X"}"""
        )

        assertEquals(listOf("aaaaaaaaaaa", "ccccccccccc"), tracks.map { it.videoId })
        assertEquals("YouTube video", tracks[1].title)
        assertEquals("https://i.ytimg.com/c.jpg", tracks[1].thumbnailUrl)
    }

    @Test
    fun emptyAnswers() {
        assertTrue(parse("{}").isEmpty())
        assertTrue(YouTubePlaylists.parsePage("null").isEmpty())
    }
}
