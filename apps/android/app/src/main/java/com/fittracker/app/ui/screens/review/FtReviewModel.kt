package com.fittracker.app.ui.screens.review

import androidx.annotation.StringRes
import com.fittracker.app.R
import com.fittracker.app.data.model.WorkoutSession
import com.fittracker.app.data.service.WeightUnit
import com.fittracker.app.data.service.WeightUtils
import java.util.Locale

/** 努力程度的两种记法（原型 `data-effort`）。 */
enum class EffortMetric(val token: String) {
    RIR("rir"),
    RPE("rpe"),
    ;

    /** 原型 `effortCurrent.toUpperCase()`——原文是 `RIR` / `RPE`。 */
    val display: String get() = token.uppercase(Locale.US)
}

/**
 * 努力程度视图的渲染结果（原型 `renderEffort()`）。
 *
 * [average] 是运行期数值文本；单位文案带记法名（`RIR` / `RPE`），由 UI 层用
 * `review_effort_unit` 模板 + [metric] 插值（见 [FtReviewModel.EFFORT_UNIT_RES]）。
 */
data class EffortView(
    val average: String,
    val metric: EffortMetric,
    val barPercents: List<Int>,
    val barLabels: List<String>,
)

/**
 * 训练回顾屏的纯逻辑层——无 Compose 依赖，可单测。
 *
 * 一期改造后职责收窄：周期结论 / 计划执行 / PR 时间线 / 肌群状态
 * 等新聚合在 [FtReviewInsights]；本对象保留体重曲线、努力程度与肌群
 * 部位表（18 部位 id、名称资源、粗肌群 → 部位映射）。
 *
 * 旧概览写死 headline、StatsRow 样例、三模式假分段、静态 1RM 四行与
 * 完成率徽标已删除，不再保留样例数据路径——空态一律显示真实空态。
 *
 * **文案外置**：用户可见文案走字符串资源（`values/strings_review.xml`），
 * 本对象只持有 `@StringRes Int` 与纯逻辑函数，由 UI 层解析。
 */
object FtReviewModel {

    /** 未录入占位（仓内既有约定：值渲染 `--`）。 */
    const val EMPTY_VALUE = "--"

    // ── 体重与目标 ────────────────────────────────────────────────

    const val WEIGHT_VIEW_W = 342f
    const val WEIGHT_VIEW_H = 132f

    /** 面积图的基线（原型 `polygon` 收到 y=120 再闭合）。 */
    const val WEIGHT_AREA_BASE_Y = 120f

    /** 网格线 y（原型四条 `<line>`）。 */
    val WEIGHT_GRID_YS = listOf(16f, 44f, 72f, 100f)

    @StringRes
    val WEIGHT_FOOT_LEFT_RES = R.string.review_weight_foot_current

    /** 目标体重合法区间（kg）——与鸿蒙 `SettingsService` 的越界校验同口径。 */
    const val GOAL_MIN = 30.0
    const val GOAL_MAX = 200.0

    fun clampGoal(value: Double): Double = value.coerceIn(GOAL_MIN, GOAL_MAX)

    /**
     * 目标线 y 坐标；返回 `-1f` = 不画。
     *
     * 三种不画线情形：未设置目标（`goal <= 0`）、折线量程退化（`hiKg <= loKg`，即 0 或 1 个点）、
     * 目标落在量程外——贴着边界的线会被读成「已达成 / 已达上限」，是新的假信息。
     */
    fun goalLineY(goal: Double, loKg: Double, hiKg: Double): Float {
        if (goal <= 0.0 || hiKg <= loKg) return -1f
        if (goal > hiKg || goal < loKg) return -1f
        val ratio: Float = ((hiKg - goal) / (hiKg - loKg)).toFloat()
        return WEIGHT_PLOT_TOP + ratio * (WEIGHT_PLOT_BOTTOM - WEIGHT_PLOT_TOP)
    }

    /**
     * 目标按钮的数值文案：整数不带小数，非整数保留一位。
     * 整条按钮文案是模板 `review_weight_goal_label`（`目标 %1$s kg`），由 UI 层插值。
     */
    fun goalValueText(goal: Double): String {
        if (goal % 1.0 == 0.0) return goal.toLong().toString()
        return String.format(Locale.US, "%.1f", goal)
    }

    /** 体重曲线绘图区（342×132 viewBox 内的落点范围）。 */
    const val WEIGHT_PLOT_X0 = 12f
    const val WEIGHT_PLOT_X1 = 330f
    const val WEIGHT_PLOT_TOP = 16f
    const val WEIGHT_PLOT_BOTTOM = 100f

    /**
     * 千克值序列 → 曲线点集：x 在 [WEIGHT_PLOT_X0]..[WEIGHT_PLOT_X1] 均分，y 按 min/max 归一到
     * [WEIGHT_PLOT_TOP]..[WEIGHT_PLOT_BOTTOM]；值全等时取中线。
     */
    fun weightPoints(values: List<Float>): List<Pair<Float, Float>> {
        if (values.isEmpty()) return emptyList()
        val lo = values.min()
        val hi = values.max()
        val span = hi - lo
        val step = if (values.size > 1) (WEIGHT_PLOT_X1 - WEIGHT_PLOT_X0) / (values.size - 1) else 0f
        val midY = (WEIGHT_PLOT_TOP + WEIGHT_PLOT_BOTTOM) / 2f
        return values.mapIndexed { index, value ->
            val x = WEIGHT_PLOT_X0 + step * index
            val y = if (span == 0f) {
                midY
            } else {
                WEIGHT_PLOT_BOTTOM - ((value - lo) / span) * (WEIGHT_PLOT_BOTTOM - WEIGHT_PLOT_TOP)
            }
            x to y
        }
    }

    /** 体重卡主数值：`%.1f kg`（千克基准，按当前单位换算后展示）。 */
    fun weightCurrentText(kg: Double, unit: WeightUnit): String =
        String.format(Locale.US, "%.1f %s", WeightUtils.kgToDisplay(kg, unit), WeightUtils.unitLabel(unit))

    /**
     * 「较上月」差值数值：`%.1f`（无单位，单位由调用方拼装后插值
     * `review_weight_delta_month` 模板；模型层不持有 `Context`）。
     */
    fun weightDeltaValue(deltaKg: Double, unit: WeightUnit): String =
        String.format(Locale.US, "%.1f", WeightUtils.kgToDisplay(deltaKg, unit))

    /** PR 事件数值：kg 基准 → 当前单位下的展示文本（整数或 1 位小数）。 */
    fun prValueText(kg: Double, unit: WeightUnit): String {
        val value: Double = WeightUtils.kgToDisplay(kg, unit)
        return if (Math.round(value * 10) % 10 == 0L) Math.round(value).toString()
        else String.format(Locale.US, "%.1f", value)
    }

    // ── 努力程度 ──────────────────────────────────────────────────

    /** 每根柱的下限高度百分比（原型 `Math.max(8, h)`）。 */
    const val EFFORT_MIN_BAR_PERCENT = 8

    /** 努力程度柱区一列的总高（原型 `.effort-bars { height: 96px }`）。 */
    const val EFFORT_BAR_COLUMN_HEIGHT = 96

    /** 柱与序号之间的间距（原型 `.effort-bar { gap: 6px }`）。 */
    const val EFFORT_BAR_GAP = 6

    /**
     * 序号行占位（原型 `.lbl { line-height: 1 }` @9px 的实测行高）。
     * 取 12 与鸿蒙端 `EFFORT_BAR_LABEL_HEIGHT` 同口径，保证两端柱高逐像素一致。
     */
    const val EFFORT_BAR_LABEL_HEIGHT = 12

    /**
     * 柱子实际可用的轨道高 = 列高 − 间距 − 序号 = 78。
     *
     * 柱高必须按**轨道**换算，不能按列高的百分比——否则满量程柱加上间距与序号
     * 会把列撑破，flex 收缩反过来挤压柱子与序号。
     */
    const val EFFORT_BAR_TRACK_HEIGHT = EFFORT_BAR_COLUMN_HEIGHT - EFFORT_BAR_GAP - EFFORT_BAR_LABEL_HEIGHT

    /** 单根柱的高度：把轨道百分比 [percent] 落到固定值，使柱与间距、序号互不挤压。 */
    fun effortBarHeight(percent: Int): Float = percent * EFFORT_BAR_TRACK_HEIGHT / 100f

    /** 单位文案模板：`%1$s` 记法名（`RIR` / `RPE`）——UI 层插值。 */
    @StringRes
    val EFFORT_UNIT_RES = R.string.review_effort_unit

    /**
     * 把原始量表值映射为柱高百分比：先夹到量表范围 [min, max]，再按量程归一，最后夹下限。
     *
     * 「夹到量表范围」不可省——RIR 口径上界是 4，而真实 RPE 反推的 RIR 最高可达 9
     * （rpe=1 → RIR=9）；不夹会让百分比冲到 225%，柱子溢出轨道。
     */
    private fun barPercentsOf(values: List<Int>, min: Int, max: Int): List<Int> =
        values.map { raw ->
            val clamped = raw.coerceIn(min, max)
            maxOf(EFFORT_MIN_BAR_PERCENT, ((clamped - min) * 100.0 / (max - min)).toInt())
        }

    /**
     * 由**真实**整体 RPE 序列构造努力程度视图。
     *
     * [rpeValues] 为近 N 次已评价训练的整体 RPE（1–10）。空列表 → 返回 null
     * （调用方渲染空态，不回落样例）。RIR 口径 = `10 − RPE`。
     */
    fun effortFrom(metric: EffortMetric, rpeValues: List<Int>): EffortView? {
        if (rpeValues.isEmpty()) return null
        val vals = if (metric == EffortMetric.RIR) rpeValues.map { 10 - it } else rpeValues
        val min = if (metric == EffortMetric.RIR) 0 else 6
        val max = if (metric == EffortMetric.RIR) 4 else 10
        val avg = vals.sum().toDouble() / vals.size
        val percents = barPercentsOf(vals, min, max)
        return EffortView(
            average = String.format(Locale.US, "%.1f", avg),
            metric = metric,
            barPercents = percents,
            barLabels = vals.indices.map { (it + 1).toString() },
        )
    }

    /** 努力程度序列（近 [count] 次训练的整体 RPE 1–10）；未评价（0）的场次跳过。 */
    fun effortLevels(sessions: List<WorkoutSession>, count: Int): List<Int> =
        sessions.sortedBy { it.startedAt }.takeLast(count)
            .map { it.sessionRpe }
            .filter { it > 0 }

    // ── 肌群部位表 ────────────────────────────────────────────────

    /** 可点选/可着色的 18 组肌肉（原型 `NO`）。 */
    val MUSCLE_IDS = listOf(
        "trapezius", "deltoids", "chest", "upper-back", "serratus", "biceps", "triceps",
        "forearm", "abs", "obliques", "lower-back", "gluteal", "quadriceps", "hamstring",
        "adductors", "hip-flexors", "calves", "tibialis",
    )

    private val MUSCLE_LABEL_RES = mapOf(
        "trapezius" to R.string.review_muscle_trapezius, "deltoids" to R.string.review_muscle_deltoids,
        "chest" to R.string.review_muscle_chest, "upper-back" to R.string.review_muscle_upper_back,
        "serratus" to R.string.review_muscle_serratus, "biceps" to R.string.review_muscle_biceps,
        "triceps" to R.string.review_muscle_triceps, "forearm" to R.string.review_muscle_forearm,
        "abs" to R.string.review_muscle_abs, "obliques" to R.string.review_muscle_obliques,
        "lower-back" to R.string.review_muscle_lower_back, "gluteal" to R.string.review_muscle_gluteal,
        "quadriceps" to R.string.review_muscle_quadriceps, "hamstring" to R.string.review_muscle_hamstring,
        "adductors" to R.string.review_muscle_adductors, "hip-flexors" to R.string.review_muscle_hip_flexors,
        "calves" to R.string.review_muscle_calves, "tibialis" to R.string.review_muscle_tibialis,
    )

    /** 肌肉名资源；未收录的 id 返回 `null`（UI 层回落显示原始 id）。 */
    @StringRes
    fun muscleLabelRes(id: String): Int? = MUSCLE_LABEL_RES[id]

    /** 18 个部位的显示名资源（与 [MUSCLE_IDS] 同序）。 */
    val MUSCLE_LABEL_RES_LIST: List<Int> = MUSCLE_IDS.map { MUSCLE_LABEL_RES.getValue(it) }

    /**
     * 内容库 6 个粗肌群 id（固定序：胸/背/肩/手臂/腿/核心，与鸿蒙
     * `COARSE_MUSCLE_IDS` 同序）。欠练 Top3 与结论句欠练分句按此口径；
     * 身体图/点选详情/排行抽屉仍按 [MUSCLE_IDS] 的 18 部位。
     */
    val COARSE_MUSCLE_IDS = listOf(
        "muscle_chest", "muscle_back", "muscle_shoulders",
        "muscle_arms", "muscle_legs", "muscle_core",
    )

    private val COARSE_MUSCLE_LABEL_RES = mapOf(
        // 胸/肩与部位名同字（zh 胸/肩、en Chest/Shoulders），复用部位资源，
        // 不另造同值键（中英字符串保持 104 键对齐）。
        "muscle_chest" to R.string.review_muscle_chest,
        "muscle_back" to R.string.review_muscle_group_back,
        "muscle_shoulders" to R.string.review_muscle_deltoids,
        "muscle_arms" to R.string.review_muscle_group_arms,
        "muscle_legs" to R.string.review_muscle_group_legs,
        "muscle_core" to R.string.review_muscle_group_core,
    )

    /** 粗肌群名资源（胸/背/肩/手臂/腿/核心）；未收录的 id 返回 `null`。 */
    @StringRes
    fun coarseMuscleLabelRes(id: String): Int? = COARSE_MUSCLE_LABEL_RES[id]

    /**
     * 粗肌群 id → 身体图部位。
     *
     * 内容库用 6 个粗肌群 id（muscle_chest/back/shoulders/arms/legs/core），
     * 身体图用 [MUSCLE_IDS] 的 18 个部位——下表是两者的映射。
     * 注：tibialis（胫骨）无粗肌群映射，恒为未练过（身体图灰、排行抽屉
     * 以「未练过」出现）；欠练 Top3 与结论句已改粗肌群口径，不再出现它。
     */
    fun bodyPartsForMuscle(muscleId: String): List<String> = when (muscleId) {
        "muscle_chest" -> listOf("chest", "serratus")
        "muscle_back" -> listOf("upper-back", "lower-back", "trapezius")
        "muscle_shoulders" -> listOf("deltoids", "trapezius")
        "muscle_arms" -> listOf("biceps", "triceps", "forearm")
        "muscle_legs" -> listOf("quadriceps", "hamstring", "gluteal", "adductors", "calves")
        "muscle_core" -> listOf("abs", "obliques", "hip-flexors")
        else -> emptyList()
    }
}
