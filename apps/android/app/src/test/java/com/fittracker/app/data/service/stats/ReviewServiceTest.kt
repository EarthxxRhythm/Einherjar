package com.fittracker.app.data.service.stats

import com.fittracker.app.data.model.WorkoutSet
import com.fittracker.app.data.service.ReviewInsightsService
import com.fittracker.app.data.service.WeekStart
import java.util.Calendar
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 回顾页数据前置（S1）——`totalReps` 聚合、容量量纲（kg·次 → 吨）、周趋势窗口 7 周。
 *
 * **对等夹具**：鸿蒙 `ReviewService.test.ets` 用同一组数字断言同一份期望值——
 * ```
 * sets = [(80 × 4, 正常), (60 × 5, 热身), (100 × 3, 正常)]
 * → totalVolume = 320 + 300 = 620（kg·次）、totalReps = 4 + 3 = 7
 * ```
 * 改动这里的 fixture 必须同步改另一端，否则「两端同口径」只是一句承诺。
 */
class ReviewServiceTest {

    private fun set(id: String, weight: Double, reps: Int, isWarmup: Boolean = false): WorkoutSet =
        WorkoutSet(
            setId = id,
            exerciseId = "ex_barbell_bench_press",
            weight = weight,
            reps = reps,
            rpe = 8.0,
            isWarmup = isWarmup,
        )

    /** 与鸿蒙 `createParityFixture()` 逐值相同的夹具。 */
    private fun parityFixture(): List<WorkoutSet> = listOf(
        set("parity_set_1", 80.0, 4),
        set("parity_set_2", 60.0, 5, isWarmup = true),
        set("parity_set_3", 100.0, 3),
    )

    @Test
    fun `totalReps 与非热身组口径一致`() {
        val sets = parityFixture()

        // 与 calculateVolume 同口径：热身组整组排除，其余逐组求和。
        assertEquals(620.0, ReviewService.calculateVolume(sets), 0.0)
        assertEquals(7, ReviewService.calculateTotalReps(sets))
    }

    @Test
    fun `totalReps 空组与全热身组均为零`() {
        assertEquals(0, ReviewService.calculateTotalReps(emptyList()))

        val warmupsOnly = listOf(
            set("warmup_only_1", 40.0, 10, isWarmup = true),
            set("warmup_only_2", 60.0, 8, isWarmup = true),
        )
        assertEquals(0, ReviewService.calculateTotalReps(warmupsOnly))
        assertEquals(0.0, ReviewService.calculateVolume(warmupsOnly), 0.0)
    }

    @Test
    fun `容量量纲 一千克次等于一吨且保留千克次精度`() {
        // 量纲是 kg·次：2500 → 2.5 吨；357 → 0.357 吨（3 位小数＝1 kg·次精度）。
        assertEquals("2.5 吨", ReviewService.formatVolumeTons(2500.0))
        assertEquals("0.357 吨", ReviewService.formatVolumeTons(357.0))
        assertEquals("2 吨", ReviewService.formatVolumeTons(2000.0))
        assertEquals("0 吨", ReviewService.formatVolumeTons(0.0))
    }

    @Test
    fun `totalReps 无组记录显示破折号而不是零`() {
        // `0` 是数据、`—` 是缺失——两者不可互换。
        assertEquals("—", ReviewService.formatTotalReps(emptyList()))

        // 有组就一定是数字：全热身组是「0 次」这个**数据**，不是缺失。
        val warmupsOnly = listOf(set("warmup_only_1", 40.0, 10, isWarmup = true))
        assertEquals("0", ReviewService.formatTotalReps(warmupsOnly))
        assertEquals("7", ReviewService.formatTotalReps(parityFixture()))
    }

    @Test
    fun `容量差值按一吨边界切量纲`() {
        // 差值：≥1 吨用吨，<1 吨用「千克次」（展示串不带间隔号，读屏不会念成「千克点次」）。
        assertEquals("0 千克次", ReviewService.formatVolumeDelta(0.0))
        assertEquals("620 千克次", ReviewService.formatVolumeDelta(620.0))
        assertEquals("999 千克次", ReviewService.formatVolumeDelta(999.0))
        assertEquals("1 吨", ReviewService.formatVolumeDelta(1000.0))
        assertEquals("1.6 吨", ReviewService.formatVolumeDelta(1600.0))
        // 入参取绝对值，符号由调用方拼
        assertEquals("1.6 吨", ReviewService.formatVolumeDelta(-1600.0))
    }

    @Test
    fun `周趋势窗口为 7 周`() {
        // 回顾页 A 卡画 7 周（源 `ReviewInsightsService.ets` weeklyTrendLimit 由 6 改 7）。
        val now = Calendar.getInstance().apply {
            set(2026, 5, 12, 12, 0, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis

        val items = ReviewInsightsService.createWeeklyTrendItems(emptyList(), now, WeekStart.MONDAY)

        assertEquals(7, items.size)
        assertEquals("本周", items.first().weekLabel)
        assertEquals("6 周前", items.last().weekLabel)
        // 空数据下每周都是空态，不因窗口变宽而出现脏数据。
        assertTrue(items.all { it.sessionCount == 0 && it.totalVolume == 0.0 })
    }
}
