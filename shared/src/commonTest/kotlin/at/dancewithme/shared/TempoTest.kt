package at.dancewithme.shared

import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.Test

class TempoTest {

    @Test
    fun beforeTheOffsetTheNextBeatIsBeatOne() {
        val beat = Tempo.nextBeat(videoMs = 0.0, offsetMs = 1_500, bpm = 120)
        assertEquals(0L, beat.index)
        assertEquals(1_500.0, beat.timeMs, 0.001)
        assertEquals(1, beat.count)
    }

    @Test
    fun nextBeatAfterTheOffset() {
        // 120 BPM = 500 ms per beat; at 2_600 ms the next beat is 3_000 (index 3)
        val beat = Tempo.nextBeat(videoMs = 2_600.0, offsetMs = 1_500, bpm = 120)
        assertEquals(3L, beat.index)
        assertEquals(3_000.0, beat.timeMs, 0.001)
        assertEquals(4, beat.count)
    }

    @Test
    fun exactlyOnABeatReturnsThatBeat() {
        assertEquals(2L, Tempo.nextBeat(2_500.0, 1_500, 120).index)
    }

    @Test
    fun countWrapsAfterEight() {
        assertEquals(1, Beat(8, 0.0).count)
        assertEquals(8, Beat(15, 0.0).count)
    }

    @Test
    fun tapTempo() {
        // taps every 500 ms = 120 BPM, with a bit of human jitter
        assertEquals(120, Tempo.bpmFromTaps(listOf(0L, 505, 998, 1_502, 2_001, 2_497)))
        assertEquals(0, Tempo.bpmFromTaps(listOf(0L, 500, 1_000)))
    }

    @Test
    fun tapTempoStartsOverAfterAPause() {
        // old taps at 60 BPM, a pause, then 4 taps at 150 BPM (400 ms)
        val taps = listOf(0L, 1_000, 2_000, 3_000, 10_000, 10_400, 10_800, 11_200)
        assertEquals(150, Tempo.bpmFromTaps(taps))
    }

    @Test
    fun tapTempoOutsideRangeIsIgnored() {
        assertEquals(0, Tempo.bpmFromTaps(listOf(0L, 100, 200, 300, 400)))
    }

    @Test
    fun offsetSeconds() {
        assertEquals(1_250, Tempo.parseOffsetSeconds("1.25"))
        assertEquals(1_250, Tempo.parseOffsetSeconds(" 1,25 "))
        assertEquals(0, Tempo.parseOffsetSeconds("0"))
        assertNull(Tempo.parseOffsetSeconds("-1"))
        assertNull(Tempo.parseOffsetSeconds("abc"))
        assertNull(Tempo.parseOffsetSeconds("601"))
        assertEquals("1.25", Tempo.formatOffsetSeconds(1_250))
    }

    @Test
    fun bpmParse() {
        assertEquals(96, Tempo.parseBpm(" 96 "))
        assertNull(Tempo.parseBpm("20"))
        assertNull(Tempo.parseBpm("fast"))
    }

    @Test
    fun clockExtrapolatesWhilePlaying() {
        var now = 0L
        val clock = PlayerClock { now }
        clock.onReport(10.0)
        clock.onPlaying(true)
        now += 500_000_000 // 0.5 s
        assertEquals(10_500.0, clock.videoMs(), 0.001)

        clock.onRate(0.5f)
        now += 1_000_000_000 // 1 s at half speed
        assertEquals(11_000.0, clock.videoMs(), 0.001)
    }

    @Test
    fun clockSmoothsSmallErrorsButFollowsSeeks() {
        var now = 0L
        val clock = PlayerClock { now }
        clock.onPlaying(true)
        clock.onReport(5.0)

        clock.onReport(5.05) // 50 ms off: only nudged
        val nudged = clock.videoMs()
        assertTrue(nudged > 5_000.0 && nudged < 5_050.0)

        clock.onReport(60.0) // seek
        assertEquals(60_000.0, clock.videoMs(), 0.001)
    }

    @Test
    fun pausedClockStands() {
        var now = 0L
        val clock = PlayerClock { now }
        clock.onReport(3.0)
        now += 2_000_000_000
        assertEquals(3_000.0, clock.videoMs(), 0.001)
        assertFalse(clock.playing)
    }
}
