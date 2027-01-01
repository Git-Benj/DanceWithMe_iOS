package at.dancewithme.shared

import io.ktor.http.Url

/**
 * Course invite links: https://<server>/join/<code> (QR codes, messages, e-mails)
 * and dancewithme://join/<code> (the "Open in 2 Tiempo" button of the join web page).
 * Codes are 8 characters without look-alikes (no 0/O, 1/I/L), the same rules as the server.
 */
object JoinLinks {

    private const val ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
    const val CODE_LENGTH = 8

    /** " ab12-cd34 " -> "AB12CD34"; null if it cannot be a code */
    fun normalizeCode(input: String?): String? {
        val code = input.orEmpty().uppercase().filter { it.isLetterOrDigit() }
        return code.takeIf { it.length == CODE_LENGTH && it.all { c -> c in ALPHABET } }
    }

    /** "https://example.org/api/" + "ABCD2345" -> "https://example.org/join/ABCD2345" */
    fun inviteUrl(serverApiUrl: String, code: String): String {
        val url = Url(serverApiUrl.trim())
        val port = if (url.specifiedPort == 0 || url.specifiedPort == url.protocol.defaultPort) "" else ":${url.specifiedPort}"
        return "${url.protocol.name}://${url.host}$port/join/$code"
    }

    /**
     * The code in an invite link, or in what someone typed or scanned:
     * a full link (https or dancewithme://) or just the code. null if there is none.
     */
    fun codeFrom(text: String?): String? {
        val value = text?.trim().orEmpty()
        if (value.isEmpty()) return null
        if ("://" !in value) return normalizeCode(value)

        val url = runCatching { Url(value) }.getOrNull() ?: return null
        val segments = buildList {
            // dancewithme://join/CODE: "join" is the host
            if (url.protocol.name.equals("dancewithme", ignoreCase = true)) add(url.host)
            addAll(url.encodedPath.split('/').filter { it.isNotEmpty() })
        }
        val joinIndex = segments.indexOfFirst { it.equals("join", ignoreCase = true) }
        if (joinIndex < 0) return null
        return normalizeCode(segments.getOrNull(joinIndex + 1))
    }

    /**
     * The code in text the camera read (poster, screen, handwriting): an invite link, or a word that
     * looks like a code. Only capitals count, as codes are always shown that way, and only with a
     * digit, else words like "STUDENTS" would match. The few codes without one: QR, link or typing.
     */
    fun codeFromScan(text: String): String? {
        Regex("join/([A-Za-z0-9]{$CODE_LENGTH})(?![A-Za-z0-9])").find(text)
            ?.let { normalizeCode(it.groupValues[1]) }
            ?.let { return it }

        val lines = text.lines().map { it.trim() }.filter { it.isNotEmpty() }
        val words = lines.flatMap { line -> line.split(Regex("[^A-Za-z0-9]+")) }
        // "A B C D 2 3 4 5": wide letter spacing can be read as spaces
        val joined = lines.map { line -> line.filterNot { it.isWhitespace() || it == '-' } }

        return (words + joined).firstOrNull { word ->
            word.length == CODE_LENGTH && word.all { it in ALPHABET } && word.any { it.isDigit() }
        }
    }

    /** Text for e-mails and messages. */
    fun inviteText(teacherName: String, url: String, code: String): String =
        "You're invited to the dance courses of $teacherName on 2 Tiempo.\n\n" +
            "Tap the link to add the courses to your schedule:\n$url\n\n" +
            "Or open the app, go to Schedule, tap \"Join teacher\" and enter: $code"
}
