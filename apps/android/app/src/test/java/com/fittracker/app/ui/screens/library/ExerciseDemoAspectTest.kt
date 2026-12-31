package com.fittracker.app.ui.screens.library

import org.junit.Assert.assertEquals
import org.junit.Test

/** 演示框画幅分档：站立 3:4 / 坐姿 1:1 / 躺卧 16:9，未登记默认站立。 */
class ExerciseDemoAspectTest {
    @Test
    fun standingIsPortrait() {
        assertEquals(3f / 4f, ExerciseDemoAspect.aspectFor("ex_barbell_squat"), 0.001f)
        assertEquals(3f / 4f, ExerciseDemoAspect.aspectFor("ex_pull_up"), 0.001f)
    }

    @Test
    fun sittingIsSquare() {
        assertEquals(1f, ExerciseDemoAspect.aspectFor("ex_lat_pulldown"), 0.001f)
        assertEquals(1f, ExerciseDemoAspect.aspectFor("ex_machine_leg_press"), 0.001f)
    }

    @Test
    fun lyingIsLandscape() {
        assertEquals(16f / 9f, ExerciseDemoAspect.aspectFor("ex_barbell_bench_press"), 0.001f)
        assertEquals(16f / 9f, ExerciseDemoAspect.aspectFor("ex_bodyweight_glute_bridge"), 0.001f)
    }

    @Test
    fun unknownDefaultsToStanding() {
        assertEquals(3f / 4f, ExerciseDemoAspect.aspectFor("ex_not_registered"), 0.001f)
    }
}
