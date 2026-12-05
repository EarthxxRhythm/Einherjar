package com.fittracker.app.data.service.stats

import com.fittracker.app.data.model.WorkoutSet
import com.fittracker.app.data.model.estimateOneRepMax
import kotlin.math.floor
import kotlin.math.round
import kotlin.math.roundToInt

/**
 * 训练回顾计算——逐函数移植自鸿蒙 `shared/services/ReviewService.ets`。
 *
 * 纯函数、无状态单例；供 `ReviewDashboardService`（回顾面板）与
 * `WorkoutSummaryService`（训练摘要）复用，是完成率/训练量统一口径的唯一来源。
 */
object ReviewService {

    /** 训练容量（volume）的量纲换算基准：1000 kg·次 = 1 吨。展示层不得自行写 1000。 */
    const val VOLUME_KG_REPS_PER_TON = 1000.0

    /**
     * 训练容量 = **非热身组** `weight * reps` 求和（源 `ReviewService.ets:9` `calculateVolume`）。
     *
     * **量纲是 kg·次，不是 kg**——它把「重量」和「次数」乘在一起，语义是「搬起了多少总量」。
     * 因此不能直接标 `kg` 展示：本周 2500 只有除以 1000 才是 2.5 吨（走 [formatVolumeTons]）。
     * 入参 `sets` 通常已是「已完成组」（`ActiveWorkoutService.createWorkoutSets` 只收
     * `isComplete` 的组），所以这里只排除热身组；[calculateTotalReps] 用同一套判据。
     *
     * 热身组（`isWarmup`）整组排除。
     */
    fun calculateVolume(sets: List<WorkoutSet>): Double {
        var volume = 0.0
        for (set in sets) {
            if (!set.isWarmup) {
                volume += set.weight * set.reps
            }
        }
        return volume
    }

    /**
     * 总次数 = **非热身组** `reps` 求和（回顾页 A 卡「次数」的唯一聚合点）。
     *
     * 口径与 [calculateVolume] 逐条一致：同一份 `sets`、同一条「`isWarmup` 排除」判据，
     * 保证「容量」与「次数」永远描述同一批组（热身组在两边都不计）。
     * 入参 `sets` 通常已是已完成组，故不再重复判定 `isComplete`。
     */
    fun calculateTotalReps(sets: List<WorkoutSet>): Int {
        var totalReps = 0
        for (set in sets) {
            if (!set.isWarmup) {
                totalReps += set.reps
            }
        }
        return totalReps
    }

    /**
     * 训练容量的展示文本：把 **kg·次** 折成「吨」，保留 3 位小数并去掉尾零。
     *
     * 3 位小数 = 1 kg·次 的精度，换算不丢数；口径写在 [calculateVolume] 上，
     * 调用方无需要再自己 `/1000`（散落的 1000 正是这次量纲事故的成因）。
     */
    fun formatVolumeTons(kgReps: Double): String {
        if (!kgReps.isFinite()) {
            return "0 吨"
        }
        val tons = round(kgReps / VOLUME_KG_REPS_PER_TON * 1000.0) / 1000.0
        // 整数值不带 `.0`：1200 kg·次 → `1.2 吨`、2000 kg·次 → `2 吨`。
        val tonsText = if (tons == floor(tons)) tons.toLong().toString() else tons.toString()
        return "$tonsText 吨"
    }

    /**
     * 最佳估算 1RM——非热身组取最大值，保持 `estimateOneRepMax` 的**两位小数**口径
     * （源 `ReviewService.ets:20` `calculateBestEstimatedOneRepMax`）。
     *
     * 公式不在此重写，复用 `TrainingModels.kt` 的唯一实现点 `estimateOneRepMax`。
     * 消费点如需整数显示由调用方决定（对比 `PersonalRecordService` 的取整口径）。
     */
    fun calculateBestEstimatedOneRepMax(sets: List<WorkoutSet>): Double {
        var bestEstimatedOneRepMax = 0.0
        for (set in sets) {
            if (!set.isWarmup) {
                val estimatedOneRepMax = estimateOneRepMax(set.weight, set.reps)
                if (estimatedOneRepMax > bestEstimatedOneRepMax) {
                    bestEstimatedOneRepMax = estimatedOneRepMax
                }
            }
        }
        return bestEstimatedOneRepMax
    }

    /**
     * 完成率 = `round(completed * 100 / planned)`，取整到 0..100；`planned <= 0` 时归零
     * （源 `ReviewService.ets:34` `calculateCompletionRate`）。
     *
     * 注意必须用浮点除法（`* 100.0`）；JS `Math.round` 与 Kotlin `roundToInt`
     * 对正数同为「四舍五入、.5 向 +∞」。
     */
    fun calculateCompletionRate(completedExercises: Int, plannedExercises: Int): Int {
        if (plannedExercises <= 0) {
            return 0
        }
        return ((completedExercises * 100.0) / plannedExercises).roundToInt()
    }
}
