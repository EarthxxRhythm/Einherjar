package com.fittracker.app.data.service

import android.content.Context
import android.util.Log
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
 * 1. **动作按 exerciseId 解析，名称与肌群从内容库对象取**：用 [ContentRepository.getExercise]
 *    （不用按名称匹配——鸿蒙侧有别名感知的 `resolveByName`，安卓没有等价物，按名称做就变成
 *    双端各写一套，内容库改别名即漂）。卡上显示的 `nameZh` 与肌群名一律来自解析到的对象，
 *    本文件没有写死的中文动作名。只接受 `difficulty == "beginner"` 且器械含 `eq_bodyweight`
 *    的条目——卡面写着「无需器械」，不能让内容库改动默默把它变成假话。
 * 2. **解析不足 3 个就不显示卡片**：id 未命中 → 剔除该动作；剩不到 [MIN_ACTIONS] 个 → 整张卡
 *    不出（首页回落到原有空态），并记一条本地日志。不允许「显示 4 个但只有 2 个能点」。
 * 3. **启用时点 = 首次落草稿且有进度 或 整场训练完成（任一先到）**（PRD D5）：两个入口
 *    [enableOnDraftPersist] / [enableOnWorkoutFinish] 都走 [enableOnTrigger]，落盘复用现有
 *    「设为当前计划」链路（[TrainingPlanRepository.enableUserPlan] = 计划组「使用此计划」
 *    同一条 my_plans + 指针写盘），不新增计划状态、不改任何既有 plan id。
 *    两个时点必须都存在：鸿蒙只在退出时落草稿，只靠草稿会漏掉「一次练完整场」的用户。
 *    **进训练页时不落盘任何计划**——点开看一眼、一组未录就退出，不得凭空产生一份计划。
 *
 * [EXERCISE_IDS] 是**双端共享契约**：鸿蒙同名文件里有一份同值同序的列表，由
 * `apps/harmony/tools/check-parity.mjs` 第 7 项逐项逐序校验（并在门禁里回查内容库种子，
 * 防止 id 拼错导致卡片静默缩水）。改这里必须同步那一份。
 */
object FirstWorkoutPlanService {

    /** 本地日志 TAG（只用于「卡片没出」这类降级线索，不是埋点）。 */
    private const val TAG = "FirstWorkoutPlan"

    /**
     * 固定动作集合（**按 exerciseId**）。顺序即卡片与训练页的动作顺序：推 → 铰链 → 等长核心 → 动态核心。
     * 四个 id 均已在内容库种子核对：`ex_push_up` / `ex_bodyweight_glute_bridge` / `ex_plank` /
     * `ex_mountain_climber`，均为 `beginner` + `eq_bodyweight`。
     *
     * **改 id 不改名**：名称由内容库提供，改中文不需要动这里。
     */
    val EXERCISE_IDS: List<String> = listOf(
        "ex_push_up",
        "ex_bodyweight_glute_bridge",
        "ex_plank",
        "ex_mountain_climber",
    )

    /**
     * 至少解析出几个动作才显示首练卡。
     *
     * 3 是「四个徒手动作里缺一个仍能练，缺两个就不值得装作是一套计划」的分界。低于门槛时整张卡
     * 不出现（回落到原有空态），而不是显示一半可点的动作。
     */
    const val MIN_ACTIONS = 3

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

    /** 启用后落盘计划的封面色（与预设卡的强调色同一支口径）。 */
    const val PLAN_COLOR = "#50ECA7"

    /**
     * 首练计划 id 的前缀。
     *
     * 与 [TrainingPlanRepository] 的生成口径一致（`user_plan_<毫秒时间戳>`）：本文件只是把 id
     * **提前到进训练页时生成**，让预览、草稿、会话、启用后的当前计划共用同一个 id。
     * 不这么做的话，首练那场的会话会带一个和启用后的计划不同的 planId，首页周进度按
     * planId + dayId 去重就数不到它。
     */
    const val PLAN_ID_PREFIX = "user_plan_"

    /** 动作表一行。 */
    data class Item(val name: String, val muscleText: String, val setsText: String)

    /** 首练卡展示数据。[visible] = false 时首页回落到原有空态卡。 */
    data class CardData(
        val visible: Boolean,
        val items: List<Item>,
        val muscleText: String,
    )

    /**
     * 首练计划的**启用触发**（两件事任一先到都算）。
     *
     * 为什么是两个而不是一个：鸿蒙只在退出训练页时落草稿，所以「从头练完整场、直接进完成页」
     * 的人永远不落草稿——而这恰恰是首练完成度最高的一类用户，不能反而被当成没练。
     * 安卓每组落草稿，天然两路都会命中；两端仍用同一份判定，避免口径分叉。
     *
     * [hasProgressDraft] 与 [finished] 同时为 false = 「只进训练页看了一眼」——不启用。
     */
    data class Trigger(
        val planName: String,
        val planId: String,
        val hasProgressDraft: Boolean,
        val finished: Boolean,
    )

    /**
     * 首练卡是否适用：**三级数据源全空**才适用。
     *
     * `HomeViewModel.load` 的优先级是 ① 启用预设计划 → ② 目标生成计划 → ③ 空态；只看第一级会把
     * 「有目标但没启用计划」的用户错拉进首练卡，主动破坏老用户路径。故显式要求两个条件都为空。
     */
    fun isEligible(hasCurrentPlan: Boolean, hasGoal: Boolean): Boolean = !hasCurrentPlan && !hasGoal

    /**
     * 解析结果够不够显示首练卡（纯函数，便于单测钉住门槛）。
     *
     * 两个端点都是硬条件：动作数 >= [MIN_ACTIONS]，且不能为 0 —— 不够时首页必须回到原有空态，
     * 不得白屏。
     */
    fun isCardVisible(resolvedCount: Int): Boolean = resolvedCount >= MIN_ACTIONS

    /**
     * 按 exerciseId 解析一个动作。
     *
     * 三道门槛都是同一件事：卡面承诺「4 个徒手动作、无需器械」，内容库对不上就把该动作剔除，
     * 而不是带着一个错的条目显示。`name` / 肌群全部取自返回对象的字段，本文件没有写死的中文动作名。
     */
    private fun resolveExercise(exerciseId: String): ExerciseContent? {
        val content = ContentRepository.getExercise(exerciseId) ?: return null
        if (content.difficulty != "beginner") return null
        if (!content.equipmentIds.contains("eq_bodyweight")) return null
        return content
    }

    /** 按固定 id 顺序解析出全部可用动作（未命中 / 不满足门槛的剔除）。 */
    private fun resolveExercises(): List<ExerciseContent> =
        EXERCISE_IDS.mapNotNull { id -> resolveExercise(id) }

    /**
     * 落盘计划的说明文字：动作名从解析结果拼，不写死中文。
     *
     * 计划说明会被首页计划卡与计划组直接展示，写死中文后内容库改名就会和卡上的动作名对不上——
     * 与「名称从内容库取」是同一条要求。
     */
    private fun buildPlanDescription(): String {
        val names = resolveExercises().map { it.nameZh }
        return names.joinToString(" / ") +
            "，每个动作 $SETS_PER_EXERCISE 组，约 $DURATION_MINUTES 分钟，无需器械。"
    }

    /**
     * 训练日（启用后落盘的内容，也是「进训练页带 4 个动作」的数据源）。
     *
     * `dayOfWeek` 故意留空：本计划只有一个训练日，`getTodayTrainingIndexForPlan` 对「无任何星期信息
     * 且 enabledAt > 0」走启用日循环，永远命中第 0 天 —— 首练当天不会撞休息日。
     */
    fun buildTrainingDay(): TrainingDay {
        val exercises = resolveExercises().map { content ->
            ExerciseRef(
                name = content.nameZh,
                targetMuscle = ContentRepository.getMuscleName(content.primaryMuscleIds.firstOrNull().orEmpty()),
                sets = SETS_PER_EXERCISE,
                reps = REPS,
            )
        }
        return TrainingDay(dayLabel = DAY_LABEL, exercises = exercises)
    }

    /** 卡片展示数据。解析不足 [MIN_ACTIONS] 个时 `visible = false`（降级到原有空态卡）。 */
    fun buildCardData(context: Context): CardData {
        val resolved = resolveExercises()
        val items = resolved.map { content ->
            Item(
                name = content.nameZh,
                muscleText = ContentRepository.getMuscleName(content.primaryMuscleIds.firstOrNull().orEmpty()),
                setsText = context.getString(R.string.first_workout_sets, SETS_PER_EXERCISE),
            )
        }
        val visible = isCardVisible(items.size)
        if (!visible) {
            // 本地日志（不是埋点事件，不动 props 白名单）：内容库版本对不上时先留一条线索，
            // 否则症状只是「首练卡不出现」，查起来要翻内容库。
            Log.w(TAG, "only ${items.size} of ${EXERCISE_IDS.size} fixed actions resolved " +
                "(need $MIN_ACTIONS); card hidden")
        }
        val muscles = items.map { it.muscleText }.filter { it.isNotEmpty() }.distinct()
        return CardData(
            visible = visible,
            items = if (visible) items else emptyList(),
            muscleText = if (visible) muscles.joinToString(" · ") else "",
        )
    }

    /** 生成本次首练的 plan id（只在进训练页时调一次，之后一路沿用）。 */
    fun generatePlanId(): String = PLAN_ID_PREFIX + System.currentTimeMillis()

    /**
     * 组一份**尚未落盘**的首练计划（进训练页时用，只活在内存里）。
     *
     * 为什么先组不落盘：D5 的启用时点是「首次落草稿且有进度」，不是进训练页。但训练页、草稿、
     * 会话都需要一个 planId，而 [TrainingPlanRepository.enableCustomPlan] 会现取时间戳生成 id——
     * 进页时生成、落草稿时落盘，两者必须是同一个 id，否则首练那场会话的 planId 跟启用后的
     * 当前计划对不上，首页周进度（按 planId + dayId 去重）就数不到这一场。
     *
     * 解析不足 [MIN_ACTIONS] 个时返回 null（不拿一半的动作起一套计划）。
     */
    suspend fun createPlan(context: Context, planId: String): UserPlan? {
        ContentRepository.ensureLoaded(context)
        val day = buildTrainingDay()
        if (!isCardVisible(day.exercises.size)) return null
        return UserPlan(
            id = planId,
            name = PLAN_NAME,
            coverColor = PLAN_COLOR,
            targetAudience = PLAN_AUDIENCE,
            weeklyFrequency = PLAN_FREQUENCY,
            description = buildPlanDescription(),
            days = listOf(day),
            enabledAt = 0L,
        )
    }

    /**
     * 把一份首练计划设为当前计划——复用「设为当前计划」链路（[TrainingPlanRepository.enableUserPlan]
     * = 计划组「使用此计划」同一条 my_plans + 指针写盘），不新增计划状态、不改既有 plan id。
     *
     * [UserPlan.enabledAt] 在这里才置为当前时刻（它决定「今日训练」走启用日循环的第几天，
     * 进页时就写死会凭空变旧）。写盘异常返回 null，调用方按「无计划」放行。
     */
    suspend fun enablePlan(store: JsonStore, plan: UserPlan?): UserPlan? {
        if (plan == null) return null
        val toEnable = plan.copy(enabledAt = System.currentTimeMillis())
        val saved = TrainingPlanRepository.enableUserPlan(store, toEnable)
        if (saved != null) {
            TelemetryService.report("plan_enabled", mapOf("source" to "first_workout"))
        }
        return saved
    }

    /**
     * 首练草稿的判定：本次训练是不是从首练卡进来的。
     *
     * 只看 `planName`：草稿里没有 plan 来源字段，而首练计划的展示名是固定常量。名称相同但用户
     * 已有启用计划时下面的 `getCurrentPlan` 也会挡住，故不需要再加更强的凭据。
     */
    fun isFirstWorkoutDraft(draft: WorkoutDraftSnapshot): Boolean = draft.planName == PLAN_NAME

    /**
     * **首次落草稿且有进度**时静默启用首练计划（PRD D5）。
     *
     * 为什么时点是「落草稿」而不是「进训练页」：进页只是看一眼（安卓的 active 屏进页就会写一份
     * 零进度草稿），一组没录就退出不该凭空产生一份计划；反过来说，只要有进度落地了，就必须让
     * 计划存在——否则回首页会撞空态，把「继续训练」入口清掉，那一场就再也接不上。
     *
     * 幂等：启用后 `getCurrentPlan` 不再为空，后续每次落草稿都会在这里直接返回。
     * 有目标（未启用计划）的用户不动：他练的是目标生成的计划，启用首练计划会把首页从目标分支
     * 拽到计划分支。
     *
     * @param draft 刚落盘的那份草稿（无进度 / 非首练来源 → 返回 null，不写盘）
     */
    suspend fun enableOnDraftPersist(store: JsonStore, draft: WorkoutDraftSnapshot?): UserPlan? {
        if (draft == null || !hasWorkoutDraftProgress(draft)) return null
        return enableOnTrigger(
            store,
            Trigger(
                planName = draft.planName,
                planId = draft.planId,
                hasProgressDraft = true,
                finished = false,
            ),
        )
    }

    /**
     * **第二个启用时点**：整场训练完成（不落草稿也算做到了事）。
     *
     * 与「落草稿」共用同一条判定：非首练来源、已有当前计划、已有目标、两种证据都没有 → 不启用。
     */
    suspend fun enableOnWorkoutFinish(store: JsonStore, planName: String, planId: String): UserPlan? =
        enableOnTrigger(
            store,
            Trigger(planName = planName, planId = planId, hasProgressDraft = false, finished = true),
        )

    /**
     * 启用判定（唯一入口）。两个时点、两端都走这里，避免「一处放宽、另一处没跟」。
     *
     * 顺序：证据 → 来源 → 是否已启用 → 是否有目标。任一不满足返回 null（不写盘）。
     */
    suspend fun enableOnTrigger(store: JsonStore, trigger: Trigger): UserPlan? {
        // 证据：落草稿有进度 或 整场完成；只是进页看一眼不算。
        if (!trigger.hasProgressDraft && !trigger.finished) return null
        if (trigger.planName != PLAN_NAME) return null
        if (TrainingPlanRepository.getCurrentPlan(store) != null) return null
        if (GoalRepository.hasSavedGoal(store)) return null
        val planId = trigger.planId.ifEmpty { generatePlanId() }
        return enablePlan(store, createPlanForStore(planId))
    }

    /**
     * 用**盘上已有的内容库**组计划（不拿 Context）：草稿落盘发生在训练页退出路径上，
     * 那里只有 store。内容库由启动同步预先装载，`buildTrainingDay` 解析不到就返回 null。
     */
    private fun createPlanForStore(planId: String): UserPlan? {
        val day = buildTrainingDay()
        if (!isCardVisible(day.exercises.size)) return null
        return UserPlan(
            id = planId,
            name = PLAN_NAME,
            coverColor = PLAN_COLOR,
            targetAudience = PLAN_AUDIENCE,
            weeklyFrequency = PLAN_FREQUENCY,
            description = buildPlanDescription(),
            days = listOf(day),
            enabledAt = 0L,
        )
    }

    /**
     * 静默启用首练计划（生成新 id）。
     *
     * **D5 后不进训练页调了**：启用时点是首次落草稿，见 [enableOnDraftPersist]。
     * 保留本函数给「已经知道要立即启用」的调用方（目前无主流程调用，单测用来验门槛与写盘链路）。
     *
     * 失败（写盘异常）返回 null，调用方按「无计划」继续放行，不阻塞用户。
     */
    suspend fun enable(context: Context, store: JsonStore): UserPlan? =
        enablePlan(store, createPlan(context, generatePlanId()))
}
