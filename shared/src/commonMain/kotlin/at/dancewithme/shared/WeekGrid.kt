package at.dancewithme.shared

/**
 * Lays out the weekly schedule on an hour grid: the grid only spans the hours that have
 * courses, and each course covers exactly its time (17:30–18:30 covers half of two hours).
 * Courses that overlap on the same day sit side by side in lanes.
 */
object WeekGrid {

    /** One course on the grid; [startMinute] and [endMinute] count from midnight. */
    data class Block(
        val slot: ScheduleSlot,
        /** 1 = Monday … 7 = Sunday */
        val day: Int,
        val startMinute: Int,
        val endMinute: Int,
        /** column inside the day, 0-based */
        val lane: Int,
        /** how many columns the day needs at this time */
        val lanes: Int
    )

    data class Layout(
        /** first hour line, e.g. 17 */
        val firstHour: Int,
        /** last hour line (end of the grid), e.g. 22 */
        val lastHour: Int,
        /** 1 = Monday … 7 = Sunday */
        val days: List<Int>,
        val blocks: List<Block>
    ) {
        val hours: Int get() = lastHour - firstHour

        fun blocksOn(day: Int): List<Block> = blocks.filter { it.day == day }
    }

    private val weekdays = listOf(1, 2, 3, 4, 5)

    /** null when there is nothing to show. */
    fun layout(slots: List<ScheduleSlot>): Layout? {
        val placed = slots.mapNotNull { slot ->
            val day = Dates.dayNumber(slot.dayOfWeek)
            val start = minutesOf(slot.startTime)
            val end = minutesOf(slot.endTime)
            if (day == null || start == null || end == null || end <= start) null
            else Placed(slot, day, start, end)
        }
        if (placed.isEmpty()) return null

        val firstHour = placed.minOf { it.start } / 60
        val lastHour = (placed.maxOf { it.end } + 59) / 60

        // Monday to Friday always, the weekend only when there are courses
        val days = (weekdays + placed.map { it.day }).distinct().sorted()

        val blocks = placed.groupBy { it.day }.flatMap { (day, ofDay) -> lanes(day, ofDay) }

        return Layout(firstHour, lastHour, days, blocks)
    }

    /** "17:30:00" or "17:30" -> 1050 */
    fun minutesOf(time: String): Int? {
        val parts = time.trim().split(':')
        val hour = parts.getOrNull(0)?.toIntOrNull() ?: return null
        val minute = parts.getOrNull(1)?.toIntOrNull() ?: return null
        if (hour !in 0..24 || minute !in 0..59) return null
        return hour * 60 + minute
    }

    /** 17 -> "17:00" */
    fun hourLabel(hour: Int): String = "${Dates.pad2(hour)}:00"

    private class Placed(val slot: ScheduleSlot, val day: Int, val start: Int, val end: Int)

    /** Overlapping courses of one day get side-by-side lanes; groups that touch share the lane count. */
    private fun lanes(day: Int, items: List<Placed>): List<Block> {
        val result = mutableListOf<Block>()
        val sorted = items.sortedWith(compareBy({ it.start }, { it.end }, { it.slot.course }))

        var group = mutableListOf<Pair<Placed, Int>>()
        var laneEnds = mutableListOf<Int>()
        var groupEnd = -1

        fun closeGroup() {
            group.forEach { (item, lane) ->
                result += Block(item.slot, day, item.start, item.end, lane, laneEnds.size)
            }
            group = mutableListOf()
            laneEnds = mutableListOf()
        }

        for (item in sorted) {
            if (group.isNotEmpty() && item.start >= groupEnd) closeGroup()
            val free = laneEnds.indexOfFirst { it <= item.start }
            val lane = if (free >= 0) free else laneEnds.size.also { laneEnds += 0 }
            laneEnds[lane] = item.end
            group += item to lane
            groupEnd = if (group.size == 1) item.end else maxOf(groupEnd, item.end)
        }
        closeGroup()
        return result
    }
}
