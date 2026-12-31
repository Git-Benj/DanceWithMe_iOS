package at.dancewithme.shared

import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.roundToInt
import kotlin.math.roundToLong
import kotlin.time.TimeSource

data class Beat(
    /** 0 = beat 1 at the offset */
    val index: Long,
    /** position in the video */
    val timeMs: Double
) {
    /** dancers count in eights: 1..8 */
    val count: Int get() = (index % 8).toInt() + 1
}

object Tempo {

    const val MIN_BPM = 40
    const val MAX_BPM = 250
    const val MAX_OFFSET_MS = 600_000

    fun beatLengthMs(bpm: Int): Double = 60_000.0 / bpm

    /** The first beat at or after [videoMs]. Before the offset that is beat 1. */
    fun nextBeat(videoMs: Double, offsetMs: Int, bpm: Int): Beat {
        val length = beatLengthMs(bpm)
        val index = maxOf(0L, ceil((videoMs - offsetMs) / length).toLong())
        return Beat(index, offsetMs + index * length)
    }

    /** The count (1..8) of the beat playing at [videoMs]; 0 before beat 1. */
    fun countAt(videoMs: Double, offsetMs: Int, bpm: Int): Int {
        if (videoMs < offsetMs) return 0
        val index = ((videoMs - offsetMs) / beatLengthMs(bpm)).toLong()
        return (index % 8).toInt() + 1
    }

    /**
     * Tap tempo: BPM from the times someone tapped along (milliseconds, oldest first).
     * Uses the last 8 taps after the latest pause of more than 2 seconds; needs 4 taps.
     * Returns 0 when there is no tempo yet.
     */
    fun bpmFromTaps(tapsMs: List<Long>): Int {
        var start = 0
        for (i in 1 until tapsMs.size) {
            if (tapsMs[i] - tapsMs[i - 1] > 2_000 || tapsMs[i] <= tapsMs[i - 1]) start = i
        }
        val recent = tapsMs.subList(start, tapsMs.size).takeLast(8)
        if (recent.size < 4) return 0

        val intervals = recent.zipWithNext { a, b -> (b - a).toDouble() }.sorted()
        val median = intervals[intervals.size / 2]
        val bpm = (60_000.0 / median).roundToInt()
        return if (bpm in MIN_BPM..MAX_BPM) bpm else 0
    }

    /** "1.25" or "1,25" seconds -> 1250 ms; null if not a number in 0..600 s. */
    fun parseOffsetSeconds(text: String): Int? {
        val seconds = text.trim().replace(',', '.').toDoubleOrNull() ?: return null
        if (seconds.isNaN() || seconds < 0) return null
        val ms = (seconds * 1000).roundToInt()
        return ms.takeIf { it <= MAX_OFFSET_MS }
    }

    /** 1250 -> "1.25" */
    fun formatOffsetSeconds(ms: Int): String {
        val hundredths = (ms / 10.0).roundToLong()
        return "${hundredths / 100}.${(hundredths % 100).toString().padStart(2, '0')}"
    }

    fun parseBpm(text: String): Int? = text.trim().toIntOrNull()?.takeIf { it in MIN_BPM..MAX_BPM }

    /** "120 BPM · beat 1 at 1.25 s" or a warning that no teacher checked it */
    fun tempoText(tempo: SongTempo): String =
        if (tempo.setByTeacher) "${tempo.bpm} BPM · beat 1 at ${formatOffsetSeconds(tempo.offsetMs)} s"
        else "${tempo.bpm} BPM (not checked by a teacher yet, the count may be off)"
}

/**
 * Where the video is right now. The YouTube player reports its time only every few
 * hundred milliseconds; in between the time is extrapolated from the phone clock.
 * Small jumps in the reports are smoothed, real jumps (seeking) are taken over at once.
 */
class PlayerClock(private val nowNanos: () -> Long) {

    constructor() : this(monotonicNanos())

    var playing: Boolean = false
        private set
    var rate: Float = 1f
        private set

    private var anchorVideoMs = 0.0
    private var anchorNanos = 0L
    private var hasReport = false

    fun videoMs(): Double =
        if (!playing) anchorVideoMs
        else anchorVideoMs + (nowNanos() - anchorNanos) / 1_000_000.0 * rate

    fun onReport(videoSeconds: Double) {
        val reported = videoSeconds * 1000.0
        val now = nowNanos()
        val predicted = videoMs()
        val error = reported - predicted
        anchorVideoMs = if (!hasReport || !playing || abs(error) > 150) reported else predicted + error * 0.2
        anchorNanos = now
        hasReport = true
    }

    fun onPlaying(isPlaying: Boolean) {
        anchorVideoMs = videoMs()
        anchorNanos = nowNanos()
        playing = isPlaying
    }

    fun onRate(newRate: Float) {
        anchorVideoMs = videoMs()
        anchorNanos = nowNanos()
        rate = newRate
    }

    private companion object {
        fun monotonicNanos(): () -> Long {
            val start = TimeSource.Monotonic.markNow()
            return { start.elapsedNow().inWholeNanoseconds }
        }
    }
}

/** What the dancer does on each count of the 8-count, shown on the style tiles. */
enum class StepKind { STEP, TAP, PAUSE, FREE }

object DanceSteps {

    /** counts 1..8 of the basic step of [style]; FREE when the style has no fixed basic step */
    fun basicStep(style: String): List<StepKind> {
        val s = StepKind.STEP
        val p = StepKind.PAUSE
        val t = StepKind.TAP
        return when (style.lowercase()) {
            // salsa on 1: step 1-2-3, pause 4, step 5-6-7, pause 8
            "casino", "timba", "salsa", "la salsa" -> listOf(s, s, s, p, s, s, s, p)
            // son is danced contratiempo: pause on 1 and 5
            "son" -> listOf(p, s, s, s, p, s, s, s)
            // bachata: three steps and a tap, twice
            "bachata" -> listOf(s, s, s, t, s, s, s, t)
            else -> List(8) { StepKind.FREE }
        }
    }

    /** "1 2 3 pause 5 6 7 pause" for VoiceOver */
    fun describe(steps: List<StepKind>): String =
        steps.mapIndexed { i, kind ->
            when (kind) {
                StepKind.STEP, StepKind.FREE -> "${i + 1}"
                StepKind.TAP -> "tap"
                StepKind.PAUSE -> "pause"
            }
        }.joinToString(" ")
}
