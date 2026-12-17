package at.dancewithme.shared

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** Tempo of one song: from a teacher, else from music_bpm.json, else 120 BPM. */
data class SongTempo(
    val bpm: Int,
    /** where beat 1 starts in the video */
    val offsetMs: Int,
    val setByTeacher: Boolean
)

/** A dance style of the Training tab. */
data class DanceStyle(val name: String, val about: String)

object Training {

    val styles: List<DanceStyle> = listOf(
        DanceStyle("Bachata", "Footwork, body movement and musicality"),
        DanceStyle("Casino", "Cuban salsa combinations and partnerwork"),
        DanceStyle("Son", "Classic Cuban timing and elegance"),
        DanceStyle("Timba", "Energy, rhythm changes and modern sabor"),
        DanceStyle("Afro", "Body isolation, roots and movement quality")
    )

    /** Tempo of a song: the teacher's setting, else the bundled list, else 120 BPM. */
    fun tempoFor(videoId: String, content: TrainingContent?): SongTempo =
        content?.track(videoId)
            ?.let { SongTempo(it.bpm, it.offsetMs, setByTeacher = true) }
            ?: SongTempo(MusicBpmConfig.bpm(videoId), offsetMs = 0, setByTeacher = false)

    /** YouTube playlists of a style; the default playlist from music_bpm.json if a teacher set none. */
    fun playlistIdsFor(style: String, content: TrainingContent?): List<String> =
        content?.forStyle(style)?.playlistList?.map { it.playlistId }?.takeIf { it.isNotEmpty() }
            ?: listOfNotNull(MusicBpmConfig.playlistId)

    /** TikTok videos of one style. */
    fun videosOf(style: String, videos: List<TrainingVideo>): List<TrainingVideo> =
        videos.filter { it.category.equals(style, ignoreCase = true) }

    private val numericId = Regex("[0-9]+")

    /**
     * Reads the server answer of GET training/videos. Skips entries without a numeric
     * TikTok id or without a category; a cover is only kept if it is an https link.
     */
    fun parseVideos(body: String?): List<TrainingVideo> {
        if (body.isNullOrBlank()) return emptyList()
        val array = runCatching { Json.parseToJsonElement(body) }.getOrNull() as? JsonArray ?: return emptyList()
        return array.mapNotNull { element ->
            val item = element as? JsonObject ?: return@mapNotNull null
            fun text(name: String): String =
                (item[name] as? JsonPrimitive)?.takeIf { it.isString || it.content != "null" }?.content?.trim().orEmpty()
            val id = text("id")
            val category = text("category")
            if (!id.matches(numericId) || category.isBlank()) null
            else TrainingVideo(
                id = id,
                title = text("title").ifBlank { "TikTok video" },
                caption = text("description"),
                category = category,
                coverUrl = text("coverUrl").takeIf { it.startsWith("https://") }
            )
        }
    }
}

/** music_bpm.json, bundled with the app: the default playlist and BPM per song. */
object MusicBpmConfig {

    @Serializable
    private data class Config(val playlistId: String? = null, val defaultBpm: Int = 120, val tracks: List<TrackBpm> = emptyList())

    @Serializable
    private data class TrackBpm(val videoId: String, val bpm: Int)

    private var config: Config? = null

    /** Called once at app start with the file's text. */
    fun load(json: String) {
        config = runCatching { lenientJson.decodeFromString(Config.serializer(), json) }.getOrNull()
    }

    val playlistId: String? get() = config?.playlistId

    fun bpm(videoId: String): Int =
        config?.tracks?.firstOrNull { it.videoId == videoId }?.bpm ?: config?.defaultBpm ?: 120
}

/** Songs of YouTube playlists (YouTube Data API v3). */
object YouTubePlaylists {

    /** at most 4 pages of 50 = 200 songs per playlist */
    const val MAX_PAGES = 4

    @Serializable
    internal data class Page(val items: List<Item>? = null, val nextPageToken: String? = null)

    @Serializable
    internal data class Item(val snippet: Snippet? = null, val contentDetails: ContentDetails? = null)

    @Serializable
    internal data class Snippet(val title: String? = null, val thumbnails: Thumbnails? = null)

    @Serializable
    internal data class Thumbnails(val medium: Thumbnail? = null, val default: Thumbnail? = null)

    @Serializable
    internal data class Thumbnail(val url: String? = null)

    @Serializable
    internal data class ContentDetails(val videoId: String? = null)

    /** Skips deleted / private videos (no thumbnail) and broken entries. */
    internal fun parseItems(page: Page?): List<YouTubeTrack> =
        page?.items.orEmpty().mapNotNull { item ->
            val videoId = item.contentDetails?.videoId?.trim()?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val thumbnail = item.snippet?.thumbnails?.let { it.medium ?: it.default }?.url ?: return@mapNotNull null
            YouTubeTrack(
                videoId = videoId,
                title = item.snippet.title?.ifBlank { null } ?: "YouTube video",
                thumbnailUrl = thumbnail
            )
        }

    /** for tests: one page of the YouTube answer */
    fun parsePage(json: String): List<YouTubeTrack> =
        parseItems(runCatching { lenientJson.decodeFromString(Page.serializer(), json) }.getOrNull())
}

internal val lenientJson = Json {
    ignoreUnknownKeys = true
    coerceInputValues = true
    explicitNulls = false
    isLenient = true
}
