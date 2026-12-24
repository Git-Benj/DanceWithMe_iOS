package at.dancewithme.shared

import kotlin.test.assertEquals
import kotlin.test.Test
import at.dancewithme.shared.StepKind.*

class DanceStepsTest {

    @Test
    fun casinoPausesOn4And8() {
        assertEquals(listOf(STEP, STEP, STEP, PAUSE, STEP, STEP, STEP, PAUSE), DanceSteps.basicStep("Casino"))
        assertEquals(DanceSteps.basicStep("Casino"), DanceSteps.basicStep("timba"))
    }

    @Test
    fun sonPausesOn1And5() {
        assertEquals(listOf(PAUSE, STEP, STEP, STEP, PAUSE, STEP, STEP, STEP), DanceSteps.basicStep("Son"))
    }

    @Test
    fun bachataTapsOn4And8() {
        assertEquals("1 2 3 tap 5 6 7 tap", DanceSteps.describe(DanceSteps.basicStep("Bachata")))
    }

    @Test
    fun otherStylesHaveNoFixedStep() {
        assertEquals(List(8) { FREE }, DanceSteps.basicStep("Afro"))
        assertEquals("1 2 3 4 5 6 7 8", DanceSteps.describe(DanceSteps.basicStep("Afro")))
    }
}
