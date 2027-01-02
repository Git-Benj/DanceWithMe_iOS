package at.dancewithme.shared

import kotlinx.serialization.Serializable

/** Why something is reported; [name] goes to the server, [label] is shown. */
enum class ReportReason(val label: String) {
    HARASSMENT("Harassment or threats"),
    HATE("Hate speech"),
    SEXUAL("Sexual content"),
    SPAM("Spam or advertising"),
    IMPERSONATION("Pretends to be someone else"),
    OTHER("Something else")
}

/** [messageId] = a message of the own inbox; without it the person [userId] is reported. */
@Serializable
data class ReportRequest(
    val userId: Long?,
    val messageId: Long?,
    val reason: String,
    val details: String?
)

@Serializable
data class BlockedPerson(val id: Long, val nickname: String = "")

/** Reporting and blocking people; admins check the reports on the server's admin page. */
object Moderation {

    const val MAX_DETAILS = 1000

    val reasons: List<ReportReason> = ReportReason.entries.toList()

    fun request(userId: Long?, messageId: Long?, reason: ReportReason, details: String) = ReportRequest(
        userId = userId,
        messageId = messageId,
        reason = reason.name,
        details = details.trim().take(MAX_DETAILS).takeIf { it.isNotEmpty() }
    )
}
