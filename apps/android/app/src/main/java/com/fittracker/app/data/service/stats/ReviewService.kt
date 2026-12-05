package com.fittracker.app.data.service.stats

import com.fittracker.app.data.model.WorkoutSet
import com.fittracker.app.data.model.estimateOneRepMax
import kotlin.math.abs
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

    /** 次数缺失时的展示占位。`0` 是数据，`—` 是缺失——两者不可互换（与空态规则同源）。 */
    const val TOTAL_REPS_MISSING_TEXT = "—"

    /**
     * 总次数 = **非热身组** `reps` 求和（回顾页 A 卡「次数」的唯一聚合点）。
     *
     * 口径与 [calculateVolume] 逐条一致：同一份 `sets`、同一条「`isWarmup` 排除」判据，
     * 保证「容量」与「次数」永远描述同一批组（热身组在两边都不计）。
     * 入参 `sets` 通常已是已完成组，故不再重复判定 `isComplete`。
     *
     * **`reps` 是整数**：`WorkoutSet.reps` 类型即 `Int`（上游 `parsePositiveNumber(...).toInt()`
     * 写入）。鸿蒙侧同字段是 `number`、由 `Math.floor` 取整后相加，两端同 fixture 必须同值。
     *
     * 返回 `0` 有两种含义——「确实 0 次」与「没有数据」——展示必须走 [formatTotalReps]，
     * 由它把「没有数据」渲染为 `—`。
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
     * 次数的展示文本：**无任何组记录时返回 `—`（缺失），不是 `0`（数据）**。
     *
     * 「算不出来」的判据只有一条：`sets` 为空。开发期之外没有真实存量会话会走到这里
     * （本产品零真实用户），所以不为了它去给 `WorkoutSession` 加字段——那会同时动
     * contracts、快照同步与迁移，是拿最高风险换最低价值。将来真有存量再立迁移。
     */
    fun formatTotalReps(sets: List<WorkoutSet>): String {
        if (sets.isEmpty()) {
            return TOTAL_REPS_MISSING_TEXT
        }
        return calculateTotalReps(sets).toString()
    }

    /**
     * 训练容量的展示文本（**绝对量**，一律用吨）：把 **kg·次** 折成「吨」，
     * 保留 3 位小数并去掉尾零。
     *
     * 3 位小数 = 1 kg·次 的精度，换算不丢数；口径写在 [calculateVolume] 上，
     * 调用方无需再自己 `/1000`（散落的 1000 正是这次量纲事故的成因）。
     * 差值不要用它——见 [formatVolumeDelta]。
     */
    fun formatVolumeTons(kgReps: Double): String {
        if (!kgReps.isFinite()) {
            return "0 吨"
        }
        val tons = round(kgReps / VOLUME_KG_REPS_PER_TON * 1000.0) / 1000.0
        // 整数值不带 `.0`：1200 kg·次 → `1.2 吨`、2000 kg·次 → `2 吨`。
        return "${numberText(tons)} 吨"
    }

    /**
     * 训练容量的**差值**文本，带量纲边界：**≥ 1 吨用吨，< 1 吨用 kg·次**。
     *
     * 为什么不是一种单位到底：`本周 12.4 吨` 好读，但 `增加 0.1 吨` 难读——
     * 干一天练的就是几百 kg·次，差值落在 0.x 吨时读者要先在脑子里乘 1000。
     * 边界只在这里定义一次（`VOLUME_KG_REPS_PER_TON`），调用方不得自行判。
     * 入参取绝对值；「增加 / 减少」的符号由调用方拼。
     *
     * **展示串写「千克次」而不是 `kg·次`**：读屏会把间隔号念成「千克点次」，那是噪声。
     * （注释里仍用 `kg·次`，那是量纲记号，不是要念给人听的串。）
     */
    fun formatVolumeDelta(kgReps: Double): String {
        val magnitude = abs(if (kgReps.isFinite()) kgReps else 0.0)
        if (magnitude >= VOLUME_KG_REPS_PER_TON) {
            return formatVolumeTons(magnitude)
        }
        // < 1 吨：整数去尾零（620 → `620 千克次`），非整数保留到两位（0.5 → `0.5 千克次`）。
        return "${numberText(round(magnitude * 100.0) / 100.0)} 千克次"
    }

    /** JS `Number.prototype.toString` 口径：整数去掉尾随 `.0`。 */
    private fun numberText(value: Double): String =
        if (value.isFinite() && value == floor(value) && abs(value) < 1e15) {
            value.toLong().toString()
        } else {
            value.toString()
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
