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

/** A dance style of the Training tab; edited on the server's admin page. */
data class DanceStyle(
    /** "CASINO": key for playlists and videos, also the TikTok hashtag */
    val code: String,
    val name: String,
    val about: String
)

object Training {

    /** shown until the server answered */
    val defaultStyles: List<DanceStyle> = listOf(
        DanceStyle("BACHATA", "Bachata", "Dominican dance with very close body contact"),
        DanceStyle("CASINO", "Casino", "Cuban salsa, danced in circles around each other"),
        DanceStyle("SON", "Son", "The Cuban root of salsa, calm and elegant"),
        DanceStyle("TIMBA", "Timba", "Modern Cuban style, fast and full of energy"),
        DanceStyle("AFRO", "Afro", "Afro-Cuban dances that move the whole body")
    )

    /** The styles of the server in the order of its admin page; the default ones without an answer. */
    fun stylesOf(content: TrainingContent?): List<DanceStyle> =
        content?.styles.orEmpty().map { style ->
            val default = defaultStyles.firstOrNull { it.code.equals(style.style, ignoreCase = true) }
            DanceStyle(
                code = style.style,
                name = style.name ?: default?.name ?: style.style.lowercase().replaceFirstChar { it.uppercase() },
                about = style.about ?: default?.about.orEmpty()
            )
        }.ifEmpty { defaultStyles }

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

internal val lenientJson = Json {
    ignoreUnknownKeys = true
    coerceInputValues = true
    explicitNulls = false
    isLenient = true
}
