package com.fittracker.app.ui.screens.workout

import com.fittracker.app.data.model.ExerciseRef
import com.fittracker.app.data.model.TrainingDay
import com.fittracker.app.data.model.UserPlan
import com.fittracker.app.data.service.TrainingPlanRepository
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * 训练预览「预览日」解析契约测试（2026-12-27 修复：休息日预览与计划组对不上）。
 *
 * 被测：[TrainingPlanRepository.resolvePreviewDay] + [previewSummaryForPlan] /
 * [emptyWorkoutPreview]。口径：
 * - 有当前计划时预览动作必须来自该计划：今日命中取今日，今日休息取下一个排期
 *   训练日（含跨周），绝不回落写死清单；
 * - 所有训练日无动作 → 空态摘要（`hasWorkout=false`、空列表）；
 * - 无星期信息计划沿用启用日循环 / 首个有动作日。
 *
 * 星期口径同生产：0=周日…6=周六。`@Config(sdk = [34])` 同邻居测试
 * （targetSdk 37 超出 Robolectric 4.16 支持范围）。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class WorkoutPreviewDayTest {

    // --- 夹具 ---------------------------------------------------------------

    private fun day(label: String, dayOfWeek: List<Int>?, vararg exerciseNames: String): TrainingDay =
        TrainingDay(
            dayLabel = label,
            exercises = exerciseNames.map { name ->
                ExerciseRef(name = name, targetMuscle = "胸", sets = 3, reps = "8")
            },
            dayOfWeek = dayOfWeek,
        )

    private fun plan(
        id: String = "plan-a",
        name: String = "计划A",
        days: List<TrainingDay>,
        enabledAt: Long = 1_759_000_000_000L,
    ): UserPlan = UserPlan(
        id = id,
        name = name,
        coverColor = "#50ECA7",
        targetAudience = "新手",
        weeklyFrequency = "每周3次",
        description = "",
        days = days,
        enabledAt = enabledAt,
    )

    /** 周一 / 周三 / 周五排期（预置计划形态），周日休息。 */
    private fun monWedFriPlan(): UserPlan = plan(
        days = listOf(
            day("周一 · 上肢", listOf(1), "A-周一动作1", "A-周一动作2"),
            day("周三 · 下肢", listOf(3), "A-周三动作"),
            day("周五 · 全身", listOf(5), "A-周五动作"),
        ),
    )

    // --- 休息日顺延 -----------------------------------------------------------

    @Test
    fun `周日休息时预览取下周一的计划日动作`() {
        val plan = monWedFriPlan()

        val resolution = TrainingPlanRepository.resolvePreviewDay(plan, todayOfWeek = 0)
        assertEquals(0, resolution!!.dayIndex)
        assertEquals(1, resolution!!.dayOffset)

        val summary = previewSummaryForPlan(plan, todayOfWeek = 0)
        assertTrue(summary.hasWorkout)
        assertEquals("计划A", summary.title)
        assertEquals("周一 · 上肢", summary.dayId)
        assertEquals(listOf("A-周一动作1", "A-周一动作2"), summary.exercises.map { it.name })
    }

    @Test
    fun `跨周顺延到下个排期日`() {
        // 只有周一排期，周六看预览 → 顺延 2 天到下周一。
        val plan = plan(days = listOf(day("周一 · 上肢", listOf(1), "A-周一动作")))

        val resolution = TrainingPlanRepository.resolvePreviewDay(plan, todayOfWeek = 6)
        assertEquals(0, resolution!!.dayIndex)
        assertEquals(2, resolution!!.dayOffset)
    }

    @Test
    fun `今日命中训练日时预览取今日`() {
        val plan = monWedFriPlan()

        val resolution = TrainingPlanRepository.resolvePreviewDay(plan, todayOfWeek = 3)
        assertEquals(1, resolution!!.dayIndex)
        assertEquals(0, resolution!!.dayOffset)

        val summary = previewSummaryForPlan(plan, todayOfWeek = 3)
        assertEquals("周三 · 下肢", summary.dayId)
        assertEquals(listOf("A-周三动作"), summary.exercises.map { it.name })
    }

    @Test
    fun `只有 dayLabel 星期信息时同样顺延`() {
        val plan = plan(
            days = listOf(
                day("周一 · 上肢", null, "A-周一动作"),
                day("周四 · 下肢", null, "A-周四动作"),
            ),
        )

        val resolution = TrainingPlanRepository.resolvePreviewDay(plan, todayOfWeek = 0)
        assertEquals(0, resolution!!.dayIndex)
        assertEquals(1, resolution!!.dayOffset)
    }

    @Test
    fun `今日排期日无动作时顺延到下一个有动作的排期日`() {
        val plan = plan(
            days = listOf(
                day("周一 · 上肢", listOf(1)),
                day("周三 · 下肢", listOf(3), "A-周三动作"),
            ),
        )

        val resolution = TrainingPlanRepository.resolvePreviewDay(plan, todayOfWeek = 1)
        assertEquals(1, resolution!!.dayIndex)
        assertEquals(2, resolution!!.dayOffset)
    }

    // --- 计划隔离 -------------------------------------------------------------

    @Test
    fun `传 A 计划不串 B 计划的动作与标题`() {
        val planA = plan(
            id = "plan-a",
            name = "计划A",
            days = listOf(day("周一 · 上肢", listOf(1), "A动作")),
        )
        val planB = plan(
            id = "plan-b",
            name = "计划B",
            days = listOf(day("周一 · 推", listOf(1), "B动作1", "B动作2")),
        )

        val summaryA = previewSummaryForPlan(planA, todayOfWeek = 0)
        val summaryB = previewSummaryForPlan(planB, todayOfWeek = 0)

        assertEquals("计划A", summaryA.title)
        assertEquals(listOf("A动作"), summaryA.exercises.map { it.name })
        assertTrue(summaryA.exercises.all { it.plannedExerciseId.startsWith("plan-a#") })

        assertEquals("计划B", summaryB.title)
        assertEquals(listOf("B动作1", "B动作2"), summaryB.exercises.map { it.name })
        assertTrue(summaryB.exercises.all { it.plannedExerciseId.startsWith("plan-b#") })
    }

    // --- 空计划 ---------------------------------------------------------------

    @Test
    fun `所有训练日无动作时为空态摘要`() {
        val plan = plan(
            days = listOf(
                day("周一 · 上肢", listOf(1)),
                day("周三 · 下肢", listOf(3)),
            ),
        )

        assertNull(TrainingPlanRepository.resolvePreviewDay(plan, todayOfWeek = 0))

        val summary = previewSummaryForPlan(plan, todayOfWeek = 0)
        assertFalse(summary.hasWorkout)
        assertEquals("plan-a", summary.planId)
        assertEquals("计划A", summary.title)
        assertEquals("", summary.dayId)
        assertTrue(summary.exercises.isEmpty())
    }

    @Test
    fun `计划没有任何训练日时为空态摘要`() {
        val plan = plan(days = emptyList())

        assertNull(TrainingPlanRepository.resolvePreviewDay(plan, todayOfWeek = 0))
        assertFalse(previewSummaryForPlan(plan, todayOfWeek = 0).hasWorkout)
    }

    @Test
    fun `无计划空态摘要不带假动作`() {
        val summary = emptyWorkoutPreview()

        assertFalse(summary.hasWorkout)
        assertEquals("", summary.planId)
        assertEquals("", summary.dayId)
        assertEquals("", summary.title)
        assertTrue(summary.exercises.isEmpty())
    }

    // --- 无星期信息 -------------------------------------------------------------

    @Test
    fun `无星期信息且无启用时间时取首个有动作日`() {
        val plan = plan(
            days = listOf(
                day("第1天", null),
                day("第2天", null, "A-第2天动作"),
            ),
            enabledAt = 0L,
        )

        val resolution = TrainingPlanRepository.resolvePreviewDay(plan, todayOfWeek = 0)
        assertEquals(1, resolution!!.dayIndex)
        assertEquals(0, resolution!!.dayOffset)
    }

    @Test
    fun `无星期信息的单日计划循环命中唯一训练日`() {
        // 首练计划启用后的形态：单训练日、无星期信息、enabledAt > 0。
        val plan = plan(days = listOf(day("新手首练", null, "俯卧撑")))

        val resolution = TrainingPlanRepository.resolvePreviewDay(plan, todayOfWeek = 0)
        assertEquals(0, resolution!!.dayIndex)
        assertEquals(0, resolution!!.dayOffset)
    }
}
