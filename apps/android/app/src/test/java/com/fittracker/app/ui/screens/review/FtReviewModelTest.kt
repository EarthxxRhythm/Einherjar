package com.fittracker.app.ui.screens.review

import com.fittracker.app.R
import com.fittracker.app.data.model.WorkoutSession
import com.fittracker.app.data.model.WorkoutSet
import com.fittracker.app.data.service.WeightUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 训练回顾屏纯逻辑层的契约测试（一期改造后）。
 *
 * 新聚合（结论句/计划执行/PR/肌群状态）见 [FtReviewInsightsTest]；
 * 本类保留体重曲线、努力程度与肌群部位表。旧写死 headline、StatsRow 样例、
 * 三模式假分段、静态 1RM 与完成率徽标已删除，对应断言随之移除——
 * 空态不再有样例数据路径。
 *
 * 文案文本逐字校验见 [FtReviewStringsTest]。
 */
class FtReviewModelTest {

    // ── 努力程度 ──────────────────────────────────────────────────

    @Test
    fun `effortFrom_RIR口径均值与柱高按公式`() {
        // 真实 RPE [8,7,9,8,6,9,7,8] → RIR [2,3,1,2,4,1,3,2]，均值 18/8=2.25→2.3
        val view = FtReviewModel.effortFrom(EffortMetric.RIR, listOf(8, 7, 9, 8, 6, 9, 7, 8))
        assertEquals("2.3", view?.average)
        assertEquals(EffortMetric.RIR, view?.metric)
        assertEquals(R.string.review_effort_unit, FtReviewModel.EFFORT_UNIT_RES)
        assertEquals(listOf(50, 75, 25, 50, 100, 25, 75, 50), view?.barPercents)
        assertEquals(listOf("1", "2", "3", "4", "5", "6", "7", "8"), view?.barLabels)
    }

    @Test
    fun `effortFrom_RPE直通且均值柱高按公式`() {
        val view = FtReviewModel.effortFrom(EffortMetric.RPE, listOf(8, 7, 9, 8, 6, 9, 7, 8))
        assertEquals("7.8", view?.average) // 62/8 = 7.75 → 7.8
        assertEquals(listOf(50, 25, 75, 50, 8, 75, 25, 50), view?.barPercents)
    }

    @Test
    fun `effortFrom_空序列返回null`() {
        assertNull(FtReviewModel.effortFrom(EffortMetric.RIR, emptyList()))
        assertNull(FtReviewModel.effortFrom(EffortMetric.RPE, emptyList()))
    }

    @Test
    fun `effortFrom_RIR口径下低RPE输入的柱高上界`() {
        // RPE=3 → RIR=7，量表上界 4 必须夹住，否则柱高百分比冲到 175%。
        val view = FtReviewModel.effortFrom(EffortMetric.RIR, listOf(3))
        val maxPercent = view?.barPercents?.max() ?: 0
        assertTrue("柱高百分比须 ≤ 100，实际 $maxPercent（rpe=3）", maxPercent <= 100)
    }

    @Test
    fun `努力程度_取已评价场次并跳过未评价`() {
        val unreviewed = sessionWith(1000L, rpe = 0)
        val reviewed = sessionWith(2000L, rpe = 8)
        assertEquals(listOf(8), FtReviewModel.effortLevels(listOf(unreviewed, reviewed), 8))
        assertEquals(emptyList<Int>(), FtReviewModel.effortLevels(listOf(unreviewed), 8))
    }

    // ── 体重目标 ──────────────────────────────────────────────────

    @Test
    fun `目标线纵坐标按折线量程映射`() {
        assertEquals(58.0f, FtReviewModel.goalLineY(65.0, 60.0, 70.0), 1e-3f) // 量程中点
        assertEquals(16.0f, FtReviewModel.goalLineY(70.0, 60.0, 70.0), 1e-3f) // 上界 → 顶边
        assertEquals(100.0f, FtReviewModel.goalLineY(60.0, 60.0, 70.0), 1e-3f) // 下界 → 底边
    }

    @Test
    fun `目标线未设置或越界或量程退化时不画线`() {
        assertEquals(-1f, FtReviewModel.goalLineY(0.0, 60.0, 70.0), 1e-3f)
        assertEquals(-1f, FtReviewModel.goalLineY(80.0, 60.0, 70.0), 1e-3f)
        assertEquals(-1f, FtReviewModel.goalLineY(50.0, 60.0, 70.0), 1e-3f)
        assertEquals(-1f, FtReviewModel.goalLineY(65.0, 65.0, 65.0), 1e-3f)
    }

    @Test
    fun `目标数值文案与边界夹取`() {
        assertEquals("68", FtReviewModel.goalValueText(68.0))
        assertEquals("68.5", FtReviewModel.goalValueText(68.5))
        assertEquals(30.0, FtReviewModel.clampGoal(10.0), 1e-6)
        assertEquals(200.0, FtReviewModel.clampGoal(999.0), 1e-6)
        assertEquals(68.0, FtReviewModel.clampGoal(68.0), 1e-6)
    }

    // ── 体重曲线 ──────────────────────────────────────────────────

    @Test
    fun `体重曲线点集按 min max 归一`() {
        val points = FtReviewModel.weightPoints(listOf(70f, 72f, 71f))
        assertEquals(3, points.size)
        assertEquals(12f, points[0].first, 1e-3f)
        assertEquals(171f, points[1].first, 1e-3f)
        assertEquals(330f, points[2].first, 1e-3f)
        assertEquals(100f, points[0].second, 1e-3f)
        assertEquals(16f, points[1].second, 1e-3f)
        assertEquals(58f, points[2].second, 1e-3f)
        assertEquals(342f, FtReviewModel.WEIGHT_VIEW_W, 1e-3f)
        assertEquals(132f, FtReviewModel.WEIGHT_VIEW_H, 1e-3f)
    }

    @Test
    fun `体重曲线全等值取中线且空集为空`() {
        val points = FtReviewModel.weightPoints(listOf(70f, 70f, 70f))
        assertTrue(points.all { it.second == 58f })
        assertTrue(FtReviewModel.weightPoints(emptyList()).isEmpty())
    }

    @Test
    fun `体重数值文案格式`() {
        assertEquals(R.string.review_weight_foot_current, FtReviewModel.WEIGHT_FOOT_LEFT_RES)
        assertEquals("69.2 kg", FtReviewModel.weightCurrentText(69.2, WeightUnit.KG))
        assertEquals("152.6 lbs", FtReviewModel.weightCurrentText(69.2, WeightUnit.LBS))
        assertEquals("-0.8", FtReviewModel.weightDeltaValue(-0.8, WeightUnit.KG))
        assertEquals("1.6", FtReviewModel.weightDeltaValue(1.6, WeightUnit.KG))
        assertEquals("1.8", FtReviewModel.weightDeltaValue(0.8, WeightUnit.LBS))
    }

    @Test
    fun `PR数值文案按单位换算`() {
        assertEquals("62.5", FtReviewModel.prValueText(62.5, WeightUnit.KG))
        assertEquals("95", FtReviewModel.prValueText(95.0, WeightUnit.KG))
    }

    // ── 肌群部位表 ────────────────────────────────────────────────

    @Test
    fun `肌肉中文名资源与部位一一对应`() {
        assertEquals(R.string.review_muscle_trapezius, FtReviewModel.muscleLabelRes("trapezius"))
        assertEquals(R.string.review_muscle_deltoids, FtReviewModel.muscleLabelRes("deltoids"))
        assertEquals(R.string.review_muscle_chest, FtReviewModel.muscleLabelRes("chest"))
        assertEquals(R.string.review_muscle_upper_back, FtReviewModel.muscleLabelRes("upper-back"))
        assertEquals(R.string.review_muscle_serratus, FtReviewModel.muscleLabelRes("serratus"))
        assertEquals(R.string.review_muscle_biceps, FtReviewModel.muscleLabelRes("biceps"))
        assertEquals(R.string.review_muscle_triceps, FtReviewModel.muscleLabelRes("triceps"))
        assertEquals(R.string.review_muscle_forearm, FtReviewModel.muscleLabelRes("forearm"))
        assertEquals(R.string.review_muscle_abs, FtReviewModel.muscleLabelRes("abs"))
        assertEquals(R.string.review_muscle_obliques, FtReviewModel.muscleLabelRes("obliques"))
        assertEquals(R.string.review_muscle_lower_back, FtReviewModel.muscleLabelRes("lower-back"))
        assertEquals(R.string.review_muscle_gluteal, FtReviewModel.muscleLabelRes("gluteal"))
        assertEquals(R.string.review_muscle_quadriceps, FtReviewModel.muscleLabelRes("quadriceps"))
        assertEquals(R.string.review_muscle_hamstring, FtReviewModel.muscleLabelRes("hamstring"))
        assertEquals(R.string.review_muscle_adductors, FtReviewModel.muscleLabelRes("adductors"))
        assertEquals(R.string.review_muscle_hip_flexors, FtReviewModel.muscleLabelRes("hip-flexors"))
        assertEquals(R.string.review_muscle_calves, FtReviewModel.muscleLabelRes("calves"))
        assertEquals(R.string.review_muscle_tibialis, FtReviewModel.muscleLabelRes("tibialis"))
        assertNull(FtReviewModel.muscleLabelRes("not-a-muscle"))
        assertEquals(18, FtReviewModel.MUSCLE_IDS.size)
        assertEquals(18, FtReviewModel.MUSCLE_LABEL_RES_LIST.size)
    }

    @Test
    fun `粗肌群表与名资源一一对应`() {
        assertEquals(
            listOf(
                "muscle_chest", "muscle_back", "muscle_shoulders",
                "muscle_arms", "muscle_legs", "muscle_core",
            ),
            FtReviewModel.COARSE_MUSCLE_IDS,
        )
        // 胸/肩复用同字部位资源，背/手臂/腿/核心用粗肌群专键。
        assertEquals(R.string.review_muscle_chest, FtReviewModel.coarseMuscleLabelRes("muscle_chest"))
        assertEquals(R.string.review_muscle_group_back, FtReviewModel.coarseMuscleLabelRes("muscle_back"))
        assertEquals(R.string.review_muscle_deltoids, FtReviewModel.coarseMuscleLabelRes("muscle_shoulders"))
        assertEquals(R.string.review_muscle_group_arms, FtReviewModel.coarseMuscleLabelRes("muscle_arms"))
        assertEquals(R.string.review_muscle_group_legs, FtReviewModel.coarseMuscleLabelRes("muscle_legs"))
        assertEquals(R.string.review_muscle_group_core, FtReviewModel.coarseMuscleLabelRes("muscle_core"))
        assertNull(FtReviewModel.coarseMuscleLabelRes("chest"))
    }

    @Test
    fun `粗肌群到身体图部位映射`() {
        assertEquals(listOf("chest", "serratus"), FtReviewModel.bodyPartsForMuscle("muscle_chest"))
        assertEquals(
            listOf("quadriceps", "hamstring", "gluteal", "adductors", "calves"),
            FtReviewModel.bodyPartsForMuscle("muscle_legs"),
        )
        assertEquals(emptyList<String>(), FtReviewModel.bodyPartsForMuscle("muscle_unknown"))
    }

    @Test
    fun `EMPTY_VALUE_为仓内约定占位`() {
        assertEquals("--", FtReviewModel.EMPTY_VALUE)
    }

    private fun sessionWith(startedAt: Long, rpe: Int): WorkoutSession = WorkoutSession(
        sessionId = "session_$startedAt",
        planId = "plan_1",
        dayId = "day_1",
        startedAt = startedAt,
        endedAt = startedAt + 1800000L,
        durationSeconds = 1800,
        totalSets = 1,
        totalVolume = 640.0,
        fatigueScore = 3.0,
        sessionRpe = rpe,
        notes = "completed_sets=1;target_sets=1",
        sets = listOf(
            WorkoutSet(
                setId = "set_0",
                exerciseId = "ex_a",
                weight = 80.0,
                reps = 8,
                rpe = rpe.toDouble(),
                isWarmup = false,
            ),
        ),
    )
}
