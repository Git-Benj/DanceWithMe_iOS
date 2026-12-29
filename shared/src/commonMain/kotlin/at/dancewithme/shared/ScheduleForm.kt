package at.dancewithme.shared

import kotlinx.datetime.LocalTime

/** What the teacher typed for one weekly slot; [day] 1 = Monday … 7 = Sunday. */
data class SlotInput(val day: Int, val start: String, val end: String)

data class CourseInput(
    val name: String,
    val teacher: String,
    /** "2026-10-05"; null = not picked */
    val startDate: String?,
    val endDate: String?,
    val slots: List<SlotInput>,
    /** picked from the people list; null = only the typed name */
    val teacherId: Long? = null,
    /** empty fields are left out */
    val assistants: List<PersonRef> = emptyList()
)

/** Either [request] (ok) or [error] (a text for the teacher). */
data class FormResult(val request: CourseRequest?, val error: String?) {
    val ok: Boolean get() = request != null
}

object ScheduleForm {

    private val timePattern = Regex("""^(\d{1,2})[:.](\d{2})(?::(\d{2}))?$""")

    /** "19:30", "7:05", "19.30", "19:30:00" -> 19:30 */
    fun parseTime(text: String): LocalTime? {
        val match = timePattern.find(text.trim()) ?: return null
        val (h, m) = match.destructured
        return runCatching { LocalTime(h.toInt(), m.toInt()) }.getOrNull()
    }

    fun formatTime(text: String): String =
        parseTime(text)?.let { "${Dates.pad2(it.hour)}:${Dates.pad2(it.minute)}" } ?: text

    /** "Tue 19:30–20:25, Thu 18:00–19:00" */
    fun slotSummary(slots: List<WeeklySlot>): String =
        slots.joinToString(", ") { slot ->
            val day = Dates.dayNumber(slot.dayOfWeek)?.let(Dates::shortDayName) ?: slot.dayOfWeek
            "$day ${formatTime(slot.startTime)}–${formatTime(slot.endTime)}"
        }

    fun toInputs(slots: List<WeeklySlot>): List<SlotInput> =
        slots.mapNotNull { slot ->
            Dates.dayNumber(slot.dayOfWeek)?.let { SlotInput(it, formatTime(slot.startTime), formatTime(slot.endTime)) }
        }

    /** A new start time moves the end too, so the course keeps its length (at the latest until 23:59). */
    fun withStart(slot: SlotInput, start: String): SlotInput {
        val newStart = parseTime(start)?.let(::minutes) ?: return slot.copy(start = start)
        val from = parseTime(slot.start)?.let(::minutes)
        val to = parseTime(slot.end)?.let(::minutes)
        val length = if (from != null && to != null && to > from) to - from else DEFAULT_LENGTH
        val end = minOf(newStart + length, 23 * 60 + 59)
        return slot.copy(start = formatTime(start), end = "${Dates.pad2(end / 60)}:${Dates.pad2(end % 60)}")
    }

    /** "Add weekly time": the same time on the next day; the first one is Monday 19:00–20:00. */
    fun nextSlot(slots: List<SlotInput>): SlotInput =
        slots.lastOrNull()?.let { it.copy(day = it.day % 7 + 1) } ?: SlotInput(1, "19:00", "20:00")

    private const val DEFAULT_LENGTH = 60

    private fun minutes(time: LocalTime): Int = time.hour * 60 + time.minute

    /** trimmed, without empty fields and without anyone listed twice */
    fun assistantsToSend(assistants: List<PersonRef>): List<PersonRef> =
        assistants
            .map { it.copy(name = it.name.trim()) }
            .filter { it.id != null || it.name.isNotEmpty() }
            .distinctBy { it.id?.toString() ?: it.name.lowercase() }

    private fun error(message: String) = FormResult(null, message)

    /**
     * Checks the form. [sendSlots]: only when the slots changed (or for a new course),
     * because sending them makes the server regenerate all future dates.
     */
    fun validate(input: CourseInput, sendSlots: Boolean, isNew: Boolean): FormResult {
        val name = input.name.trim()
        if (name.isEmpty()) return error("Please enter the course name")
        val start = Dates.parseDate(input.startDate) ?: return error("Please pick the start date")
        val end = Dates.parseDate(input.endDate) ?: return error("Please pick the end date")
        if (end < start) return error("The end date is before the start date")
        if (isNew && input.slots.isEmpty()) return error("Add at least one weekly time")

        val slots = input.slots.map { slot ->
            val label = Dates.shortDayName(slot.day)
            val from = parseTime(slot.start) ?: return error("$label: start time must look like 19:30")
            val to = parseTime(slot.end) ?: return error("$label: end time must look like 20:30")
            if (to <= from) return error("$label: the end time must be after the start time")
            WeeklySlot(
                Dates.serverDayName(slot.day),
                "${Dates.pad2(from.hour)}:${Dates.pad2(from.minute)}",
                "${Dates.pad2(to.hour)}:${Dates.pad2(to.minute)}"
            )
        }.distinct()

        return FormResult(
            CourseRequest(
                course = name,
                startDate = start.toString(),
                endDate = end.toString(),
                teacher = input.teacher.trim().ifEmpty { null },
                slots = slots.takeIf { sendSlots || isNew },
                teacherId = input.teacherId,
                assistants = assistantsToSend(input.assistants)
            ),
            null
        )
    }
}
