package com.fittracker.app.data.service

import android.content.Context
import com.fittracker.app.R
import com.fittracker.app.data.model.ExerciseContent
import com.fittracker.app.data.model.ExerciseRef
import com.fittracker.app.data.model.TrainingDay
import com.fittracker.app.data.model.UserPlan
import com.fittracker.app.data.persist.JsonStore
import com.fittracker.app.data.telemetry.TelemetryService

/**
 * 首页「首练空态卡」的唯一数据源（Android 侧）。
 *
 * 与 `apps/harmony/entry/src/main/ets/shared/services/FirstWorkoutPlanService.ets` 逐值对齐：
 * 两端各有一份实现（本仓库没有共享代码层），改这里的任何数字都要同步那一份，两端的单测都断言
 * 同一组字面量。文案走 `res/values/strings_home.xml`（`first_workout_*`），鸿蒙侧是同值常量。
 *
 * 三条不变量（改本文件前先读）：
 * 1. **动作与肌群来自内容库**：按名称精确解析，只接受 `difficulty == "beginner"` 且器械含
 *    `eq_bodyweight` 的条目。前端不写死肌群标签——否则设计稿的「臀腿 / 心肺」会和内容库的
 *    「腿部 / 核心」各说一套。
 * 2. **解析失败降级，不白屏**：部分动作解析不到 → 只列解析到的动作；全部解析不到 → 卡片不出现
 *    （首页回落到原有「尚未启用计划」空态）。
 * 3. **启用复用现有「设为当前计划」链路**：走 [TrainingPlanRepository.enableCustomPlan]（= 计划组
 *    「使用此计划」同一条 my_plans + 指针写盘），不新增计划状态、不改任何既有 plan id。
 */
object FirstWorkoutPlanService {

    /** 固定动作集合（按名称解析）。顺序即卡片与训练页的动作顺序：推 → 铰链 → 等长核心 → 动态核心。 */
    val EXERCISE_NAMES: List<String> = listOf("俯卧撑", "臀桥", "平板支撑", "登山者")

    /** 每个动作的组数（设计稿：4 个动作 × 3 组 = 12 组）。 */
    const val SETS_PER_EXERCISE = 3

    /**
     * 每个动作的目标次数。
     *
     * 设计稿只给了「3 组」，没给次数；`ExerciseRef.reps` 是必填字段，训练页与预览都要读它，
     * 故统一取 "12"（一个常量，不按动作各编一个数字）。平板支撑这类等长动作按次数记并不理想，
     * 已回报产品经理，等答复后再决定是否改成时长口径。
     */
    const val REPS = "12"

    /** 卡片时长（分钟）。可信区间见设计稿 §6：依赖「组间 60 秒、末组后不歇」假设。 */
    const val DURATION_MINUTES = 20

    /** 启用后落盘的计划展示名 / 日标签 / 受众 / 频次 / 说明（首页计划卡与计划组都读它）。 */
    const val PLAN_NAME = "新手首练"
    const val DAY_LABEL = "新手首练"
    const val PLAN_AUDIENCE = "零基础"
    const val PLAN_FREQUENCY = "按需"
    const val PLAN_DESCRIPTION = "俯卧撑 / 臀桥 / 平板支撑 / 登山者，每个动作 3 组，约 20 分钟，无需器械。"

    /** 启用后落盘计划的封面色（与预设卡的强调色同一支口径）。 */
    const val PLAN_COLOR = "#50ECA7"

    /** 动作表一行。 */
    data class Item(val name: String, val muscleText: String, val setsText: String)

    /** 首练卡展示数据。[visible] = false 时首页回落到原有空态卡。 */
    data class CardData(
        val visible: Boolean,
        val items: List<Item>,
        val muscleText: String,
    )

    /**
     * 首练卡是否适用：**三级数据源全空**才适用。
     *
     * `HomeViewModel.load` 的优先级是 ① 启用预设计划 → ② 目标生成计划 → ③ 空态；只看第一级会把
     * 「有目标但没启用计划」的用户错拉进首练卡，主动破坏老用户路径。故显式要求两个条件都为空。
     */
    fun isEligible(hasCurrentPlan: Boolean, hasGoal: Boolean): Boolean = !hasCurrentPlan && !hasGoal

    /** 解析一个动作：必须存在、且为 beginner + eq_bodyweight，否则返回 null。 */
    private fun resolveExercise(name: String): ExerciseContent? {
        val all = ContentRepository.exercises()
        val matched = all.firstOrNull { it.nameZh == name }
            ?: all.firstOrNull { it.nameEn == name }
            ?: all.firstOrNull { exercise -> exercise.aliases.any { it == name } }
            ?: return null
        if (matched.difficulty != "beginner") return null
        if (!matched.equipmentIds.contains("eq_bodyweight")) return null
        return matched
    }

    /**
     * 训练日（启用后落盘的内容，也是「进训练页带 4 个动作」的数据源）。
     *
     * `dayOfWeek` 故意留空：本计划只有一个训练日，`getTodayTrainingIndexForPlan` 对「无任何星期信息
     * 且 enabledAt > 0」走启用日循环，永远命中第 0 天 —— 首练当天不会撞休息日。
     */
    fun buildTrainingDay(): TrainingDay {
        val exercises = EXERCISE_NAMES.mapNotNull { name ->
            val content = resolveExercise(name) ?: return@mapNotNull null
            ExerciseRef(
                name = content.nameZh,
                targetMuscle = ContentRepository.getMuscleName(content.primaryMuscleIds.firstOrNull().orEmpty()),
                sets = SETS_PER_EXERCISE,
                reps = REPS,
            )
        }
        return TrainingDay(dayLabel = DAY_LABEL, exercises = exercises)
    }

    /** 卡片展示数据。全部动作都解析不到时 `visible = false`（降级到原有空态卡）。 */
    fun buildCardData(context: Context): CardData {
        val items = mutableListOf<Item>()
        val muscles = mutableListOf<String>()
        EXERCISE_NAMES.forEach { name ->
            val content = resolveExercise(name) ?: return@forEach
            val muscleText = ContentRepository.getMuscleName(content.primaryMuscleIds.firstOrNull().orEmpty())
            if (muscleText.isNotEmpty() && !muscles.contains(muscleText)) muscles.add(muscleText)
            items.add(
                Item(
                    name = content.nameZh,
                    muscleText = muscleText,
                    setsText = context.getString(R.string.first_workout_sets, SETS_PER_EXERCISE),
                ),
            )
        }
        return CardData(visible = items.isNotEmpty(), items = items, muscleText = muscles.joinToString(" · "))
    }

    /**
     * 静默启用首练计划 —— **进入训练页时**调用（PRD D5），不是训练完成时。
     *
     * 复用 [TrainingPlanRepository.enableCustomPlan]（计划组「使用此计划」等价的写盘链路）：一次
     * my_plans + 当前计划指针写入，不新增任何计划状态字段、不改既有 plan id。启用后首页的
     * `getCurrentPlan` 不再为空，中途退出回首页会落到计划卡 +「继续训练」，不会撞空态把草稿入口清掉。
     *
     * 失败（写盘异常）返回 null，调用方按「无计划」继续放行到训练页，不阻塞用户。
     */
    suspend fun enable(context: Context, store: JsonStore): UserPlan? {
        ContentRepository.ensureLoaded(context)
        val day = buildTrainingDay()
        if (day.exercises.isEmpty()) return null
        val plan = TrainingPlanRepository.enableCustomPlan(
            store = store,
            name = PLAN_NAME,
            coverColor = PLAN_COLOR,
            targetAudience = PLAN_AUDIENCE,
            weeklyFrequency = PLAN_FREQUENCY,
            description = PLAN_DESCRIPTION,
            days = listOf(day),
        )
        if (plan != null) {
            TelemetryService.report("plan_enabled", mapOf("source" to "first_workout"))
        }
        return plan
    }
}
