package at.dancewithme.shared

import kotlin.test.Test
import kotlin.test.assertEquals

class DanceStyleTest {

    private fun parse(json: String) = lenientJson.decodeFromString(TrainingContent.serializer(), json)

    @Test
    fun stylesComeFromTheServerInItsOrder() {
        val content = parse(
            """{"styles":[
                {"style":"LASALSA","name":"LA Salsa","description":"Danced in a line","playlists":[],"tiktoks":[]},
                {"style":"CASINO","name":"Casino & Rueda","description":"","playlists":[],"tiktoks":[]}],"tracks":[]}"""
        )
        assertEquals(
            listOf(DanceStyle("LASALSA", "LA Salsa", "Danced in a line"), DanceStyle("CASINO", "Casino & Rueda", "")),
            Training.stylesOf(content)
        )
    }

    @Test
    fun olderServerSendsNoNames() {
        val styles = Training.stylesOf(parse("""{"styles":[{"style":"CASINO"},{"style":"SAMBA"}]}"""))
        assertEquals(Training.defaultStyles.first { it.code == "CASINO" }, styles[0])
        assertEquals(DanceStyle("SAMBA", "Samba", ""), styles[1])
    }

    @Test
    fun defaultsWithoutAnAnswer() {
        assertEquals(Training.defaultStyles, Training.stylesOf(null))
        assertEquals(Training.defaultStyles, Training.stylesOf(parse("{}")))
    }
}
