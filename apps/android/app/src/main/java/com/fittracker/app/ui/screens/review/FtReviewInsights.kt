package com.fittracker.app.ui.screens.review

import com.fittracker.app.data.model.UserPlan
import com.fittracker.app.data.model.WorkoutSession
import com.fittracker.app.data.model.estimateOneRepMax
import com.fittracker.app.data.service.WeekStart
import com.fittracker.app.data.service.WeekWindow
import java.util.Calendar
import java.util.Locale
import kotlin.math.floor
import kotlin.math.roundToInt

/**
 * 回顾页一期改造的纯聚合层（无 Compose / 无字符串资源，可单测）。
 *
 * 口径（双端统一，见回顾页内容审计与新提案）：
 * - 周/月透镜管辖 B 结论 / D 计划执行两张周期卡；
 *   A 进步 / C 肌群 / 努力 / 体重为状态型，不随透镜，恒定窗口并在卡上标注。
 * - 完成率只统计 notes 能解析出 `target_sets > 0` 的会话：写入端
 *   `ActiveWorkoutService.createCompletedSession` 恒写
 *   `completed_sets={n};target_sets={m}`，但旧/导入会话可能缺失——缺失时
 *   整场排除，绝不回落成「目标 = 完成」（那会假造 100%）。
 * - 容量 = 非热身组 `weight * reps`（kg·次）；会话无组记录时回落
 *   `session.totalVolume`（与 StatsDashboardService 同口径）。
 * - 肌群组数排除热身组，primary 权重 1、secondary 权重 0.5，窗口近 28 天；
 *   「距上次训练天数」按全历史最近一次（日历日差）。身体图与点选详情按
 *   18 部位，欠练 Top3 与结论句欠练分句按 6 个粗肌群（胸/背/肩/手臂/腿/核心）。
 * - 计划执行打勾只认本计划会话（planId 落在等价集内，含预置 id）；
 *   计划日练了非本计划、非计划日有训练都只是绿点，不计计划完成。
 * - PR 事件须有历史基线：某动作首次出现只建立基线，不算突破；
 *   e1RM 与最大重量同场突破记一条 both 事件，两值带原值一并展示。
 *
 * 文案不在此拼装：本层只产出结构化分句/数值，UI 层用字符串资源渲染，
 * 中英切换随之生效。
 */

/** 动作的主/次肌群（粗肌群 id，如 `muscle_chest`），由调用方注入解析。 */
data class ExerciseMuscles(
    val primaryMuscleIds: List<String>,
    val secondaryMuscleIds: List<String>,
)

// ── B 周期结论 ────────────────────────────────────────────────────

/** 结论句的一个分句；任一数据缺失时该分句不生成。 */
sealed interface ConclusionClause {
    data class Completion(val ratePercent: Int) : ConclusionClause
    data class VolumeChange(val percent: Int) : ConclusionClause
    data class Neglected(val muscleId: String, val daysSince: Int) : ConclusionClause
}

/**
 * 一个周期（本周/本月）的结论与四指标。
 *
 * [completionRate] 为 null = 周期内无可解析目标组数的会话（指标显示 `--`）；
 * [volumeChangePercent] 为 null = 上周期无容量基线或本周期无容量；
 * [neglectedMuscleId] 为粗肌群 id，为 null = 没有「已练过且至少 2 天没练」的粗肌群。
 */
data class PeriodConclusion(
    val sessionCount: Int,
    val durationSeconds: Int,
    val volumeKgReps: Double,
    val completionRate: Int?,
    val volumeChangePercent: Int?,
    val neglectedMuscleId: String?,
    val neglectedDays: Int?,
) {
    /** 按「完成率 → 容量环比 → 欠练肌群」顺序生成分句，缺失项省略。 */
    fun clauses(): List<ConclusionClause> {
        val result = mutableListOf<ConclusionClause>()
        completionRate?.let { result += ConclusionClause.Completion(it) }
        volumeChangePercent?.let { result += ConclusionClause.VolumeChange(it) }
        val muscleId = neglectedMuscleId
        val days = neglectedDays
        if (muscleId != null && days != null) {
            result += ConclusionClause.Neglected(muscleId, days)
        }
        return result
    }

    val hasConclusion: Boolean get() = clauses().isNotEmpty()
}

/**
 * 计划执行卡一格的状态（与鸿蒙 `PlanWeekCell.state` 同语义）：
 * [DONE] 计划日且有本计划会话（打勾）/ [TRAINED_OFF_PLAN] 计划日练了但
 * 非本计划（绿点）/ [MISSED] 计划日已到期未练（灰）/
 * [PLANNED_FUTURE] 计划日未到期（空心）/ [EXTRA] 非计划日有训练（绿点）/
 * [REST] 非计划日无训练。
 */
enum class PlanDayState { DONE, TRAINED_OFF_PLAN, MISSED, PLANNED_FUTURE, EXTRA, REST }

/** 计划执行卡的一格（周模式本周一至周日 / 月模式本月全部日期）。 */
data class PlanWeekDay(
    val dateMillis: Long,
    /** JS `getDay()` 口径：0=周日…6=周六。 */
    val jsDayOfWeek: Int,
    val isPlanned: Boolean,
    /** 当天有任意训练会话。 */
    val hasSession: Boolean,
    /** 当天有本计划会话（planId 在等价集内，含预置 id）。 */
    val hasPlanSession: Boolean,
    val isToday: Boolean,
    val isFuture: Boolean,
    val state: PlanDayState,
)

/**
 * 计划执行汇总（周模式 7 格 / 月模式本月全部日期格，同一类型）。
 *
 * 完成率分母 = 已到期计划日（今天及以前），分子 = 打勾数（本计划会话）；
 * 绿点（非本计划训练）不算计划完成。未到期计划日不进分母。
 * [completionRate] 为 null = 无启用计划、无训练日安排，
 * 或周期内已到期的计划日为 0。
 */
data class PlanWeekSummary(
    val hasPlan: Boolean,
    val planName: String?,
    val hasSchedule: Boolean,
    val days: List<PlanWeekDay>,
    val plannedElapsed: Int,
    val completedPlanned: Int,
    val completionRate: Int?,
)

// ── A 进步叙事 ────────────────────────────────────────────────────

/** PR 突破类型；[BOTH] = e1RM 与最大重量同场突破（与鸿蒙 `kind='both'` 同义）。 */
enum class PrType { E1RM, MAX_WEIGHT, BOTH }

/**
 * 一次个人纪录突破事件（kg 基准）。
 *
 * 两组新值/原值恒齐备：[type] 为 [PrType.BOTH] 时 UI 两值带原值一并展示；
 * 单项突破时展示对应新值（原值仍保留，供后续口径扩展，不另算）。
 */
data class PrEvent(
    val exerciseId: String,
    val exerciseName: String,
    val type: PrType,
    val e1rmKg: Double,
    val previousE1rmKg: Double,
    val maxWeightKg: Double,
    val previousMaxWeightKg: Double,
    val dateMillis: Long,
) {
    /** 主展示值：最大重量突破取最大重量，其余（e1RM / both）取 e1RM。 */
    val valueKg: Double get() = if (type == PrType.MAX_WEIGHT) maxWeightKg else e1rmKg
}

/** 累计里程碑（全历史）。 */
data class ReviewMilestones(
    val sessionCount: Int,
    val totalVolumeKgReps: Double,
    val totalReps: Int,
)

// ── C 肌群状态 ────────────────────────────────────────────────────

/**
 * 一个身体图部位的状态。
 *
 * [daysSince] 为 null = 从未练过；[weightedSets28] 为近 28 天加权组数
 * （primary 1 / secondary 0.5，排除热身组）；[level] 为着色等级
 * 0=未练过、1=≥14 天、2=7–13 天、3=3–6 天、4=≤2 天（越亮越新）。
 */
data class MuscleState(
    val id: String,
    val daysSince: Int?,
    val weightedSets28: Double,
    val level: Int,
)

/**
 * 一个粗肌群的状态（[FtReviewModel.COARSE_MUSCLE_IDS] 的 6 个 id：
 * 胸/背/肩/手臂/腿/核心）。字段口径与 [MuscleState] 相同，
 * 供欠练 Top3 与结论句欠练分句使用；身体图仍用 18 部位 [MuscleState]。
 */
data class MuscleGroupState(
    val id: String,
    val daysSince: Int?,
    val weightedSets28: Double,
    val level: Int,
)

/** 肌群状态汇总：18 部位（身体图/点选/排行）+ 6 粗肌群（欠练 Top3/结论句）。 */
data class MuscleStatus(
    val parts: List<MuscleState>,
    val groups: List<MuscleGroupState>,
)

object FtReviewInsights {

    /** 结论句欠练分句的最小天数：昨天刚练的粗肌群不算欠练，不进结论句。 */
    const val NEGLECTED_CLAUSE_MIN_DAYS = 2

    /** 肌群加权组数窗口（天，含今天）。 */
    const val MUSCLE_SETS_WINDOW_DAYS = 28

    /** PR 时间线窗口（天）。 */
    const val PR_WINDOW_DAYS = 90

    // ── 通用会话口径 ──────────────────────────────────────────────

    /** 非热身组容量（kg·次）；无组记录时回落会话总容量。 */
    fun sessionVolume(session: WorkoutSession): Double {
        if (session.sets.isNotEmpty()) {
            return session.sets.filter { !it.isWarmup }.sumOf { it.weight * it.reps }
        }
        return if (session.totalVolume > 0) session.totalVolume else 0.0
    }

    /** 已完成工作组数：非热身、重量与次数均大于 0。 */
    fun workingSetCount(session: WorkoutSession): Int =
        session.sets.count { !it.isWarmup && it.weight > 0 && it.reps > 0 }

    /**
     * 解析 notes 里的整数前缀（如 `target_sets=12`）。
     * 无前缀、空值或不可解析一律返回 null（缺失），不回落假值。
     */
    fun parseNotesInt(notes: String, prefix: String): Int? {
        val startIndex = notes.indexOf(prefix)
        if (startIndex < 0) return null
        val valueStart = startIndex + prefix.length
        var valueEnd = notes.indexOf(';', valueStart)
        if (valueEnd < 0) valueEnd = notes.length
        val raw = notes.substring(valueStart, valueEnd).trim()
        if (raw.isEmpty()) return null
        val parsed = raw.toDoubleOrNull() ?: return null
        return floor(parsed).toInt()
    }

    /**
     * 一组会话的完成率（0–100）。
     *
     * 只纳入 `target_sets > 0` 可解析的会话；完成组数取 notes 的
     * `completed_sets=`，缺失时按真实工作组数计。无合格会话返回 null。
     */
    fun completionRate(sessions: List<WorkoutSession>): Int? {
        var completed = 0
        var target = 0
        for (session in sessions) {
            val sessionTarget = parseNotesInt(session.notes, "target_sets=") ?: continue
            if (sessionTarget <= 0) continue
            val sessionCompleted = parseNotesInt(session.notes, "completed_sets=")
                ?: workingSetCount(session)
            completed += sessionCompleted.coerceIn(0, sessionTarget)
            target += sessionTarget
        }
        if (target <= 0) return null
        return ((completed * 100.0) / target).roundToInt().coerceIn(0, 100)
    }

    // ── B 周期结论 ────────────────────────────────────────────────

    /**
     * 周期窗口 [start, endExclusive)。
     * 周 = 设置周首起 7 天；月 = 自然月。
     */
    fun periodWindow(now: Long, weekStart: WeekStart, isMonth: Boolean): Pair<Long, Long> {
        if (!isMonth) return WeekWindow.weekRange(now, weekStart)
        val cal = calendarOf(now)
        val start = calendarAt(cal.get(Calendar.YEAR), cal.get(Calendar.MONTH), 1)
        val end = calendarAt(cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1, 1)
        return start.timeInMillis to end.timeInMillis
    }

    /** 上一周期窗口（上周/上月），与 [periodWindow] 同口径。 */
    fun previousPeriodWindow(now: Long, weekStart: WeekStart, isMonth: Boolean): Pair<Long, Long> {
        val (start, _) = periodWindow(now, weekStart, isMonth)
        if (!isMonth) {
            val prevStart = Calendar.getInstance().apply {
                timeInMillis = start
                add(Calendar.DAY_OF_MONTH, -7)
            }
            return prevStart.timeInMillis to start
        }
        val cal = calendarOf(start)
        val prevStart = calendarAt(cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) - 1, 1)
        return prevStart.timeInMillis to start
    }

    /**
     * 生成一个周期的结论数据。
     *
     * 欠练分句按粗肌群取「已练过且距上次 ≥ [NEGLECTED_CLAUSE_MIN_DAYS] 天」中
     * 最久未练者（从未练过的粗肌群不进结论句，只在肌群卡 Top3 标注）。
     */
    fun periodConclusion(
        sessions: List<WorkoutSession>,
        now: Long,
        weekStart: WeekStart,
        isMonth: Boolean,
        muscleGroupStates: List<MuscleGroupState>,
    ): PeriodConclusion {
        val (start, end) = periodWindow(now, weekStart, isMonth)
        val (prevStart, prevEnd) = previousPeriodWindow(now, weekStart, isMonth)
        val current = sessions.filter { it.startedAt in start until end }
        val previous = sessions.filter { it.startedAt in prevStart until prevEnd }

        val volume = current.sumOf { sessionVolume(it) }
        val prevVolume = previous.sumOf { sessionVolume(it) }
        val volumeChange = if (prevVolume > 0 && volume > 0) {
            (((volume - prevVolume) * 100.0) / prevVolume).roundToInt()
        } else {
            null
        }

        val neglected = muscleGroupStates
            .filter { (it.daysSince ?: -1) >= NEGLECTED_CLAUSE_MIN_DAYS }
            .sortedWith(neglectedGroupComparator())
            .firstOrNull()

        return PeriodConclusion(
            sessionCount = current.size,
            durationSeconds = current.sumOf { it.durationSeconds },
            volumeKgReps = volume,
            completionRate = completionRate(current),
            volumeChangePercent = volumeChange,
            neglectedMuscleId = neglected?.id,
            neglectedDays = neglected?.daysSince,
        )
    }

    /**
     * 把结论分句拼成一句话；无分句返回 null（UI 显示体面空态）。
     * [render] 由 UI 层把分句渲染成当前语言文本。
     */
    fun conclusionText(
        conclusion: PeriodConclusion,
        render: (ConclusionClause) -> String,
        separator: String = "，",
        suffix: String = "。",
    ): String? {
        val clauses = conclusion.clauses()
        if (clauses.isEmpty()) return null
        return clauses.joinToString(separator) { render(it) } + suffix
    }

    // ── D 计划执行 ────────────────────────────────────────────────

    /**
     * 本周（周一至周日）计划执行 7 格。透镜=周时 D 卡口径；
     * 周界恒周一（与设置 weekStart 无关，与鸿蒙同口径）。
     * 状态语义与完成率见 [planPeriod]。
     */
    fun planWeek(
        sessions: List<WorkoutSession>,
        plan: UserPlan?,
        now: Long,
        planIds: Set<String> = plan?.let { setOf(it.id) } ?: emptySet(),
    ): PlanWeekSummary {
        val (weekStartMillis, _) = WeekWindow.weekRange(now, WeekStart.MONDAY)
        return planPeriod(sessions, plan, now, planIds, weekStartMillis, dayCount = 7)
    }

    /**
     * 本月计划执行（本月全部日期格）。透镜=月时 D 卡口径；
     * 状态语义与完成率与 [planWeek] 完全一致（共用 [planPeriod]），
     * 完成率分母 = 本月已到期计划日，未到期计划日不进分母。
     */
    fun planMonth(
        sessions: List<WorkoutSession>,
        plan: UserPlan?,
        now: Long,
        planIds: Set<String> = plan?.let { setOf(it.id) } ?: emptySet(),
    ): PlanWeekSummary {
        val cal = calendarOf(now)
        val monthStart = calendarAt(cal.get(Calendar.YEAR), cal.get(Calendar.MONTH), 1)
        return planPeriod(
            sessions, plan, now, planIds,
            startMillis = monthStart.timeInMillis,
            dayCount = monthStart.getActualMaximum(Calendar.DAY_OF_MONTH),
        )
    }

    /**
     * 计划执行周期聚合：[startMillis] 起 [dayCount] 天逐格判定。
     *
     * 计划日口径与 `TrainingPlanRepository.getTodayTrainingIndexForPlan` 一致：
     * 先看每个训练日的 `dayOfWeek`（JS 口径 0=周日），无 `dayOfWeek` 的
     * 训练日按 `dayLabel` 里的「周X」兜底；计划完全无星期信息且已启用时，
     * 按启用日循环（每一天都是训练日，周期 = 训练日数）。
     *
     * 打勾语义（与鸿蒙一致）：计划日有本计划会话（会话 `planId` 落在
     * [planIds] 等价集内，含预置 id）才打勾；计划日练了非本计划或
     * 非计划日有训练为绿点；计划日到期未练灰、未到期空心。
     * 完成率分母 = 已到期计划日，分子 = 打勾数（绿点不算计划完成）。
     *
     * [planIds] 默认只含计划自身 id；调用方应把预置等价 id 一并传入
     * （`TrainingPlanRepository.getPresetIdForPlan`），否则按预置 id
     * 落盘的旧会话会漏打勾。
     */
    private fun planPeriod(
        sessions: List<WorkoutSession>,
        plan: UserPlan?,
        now: Long,
        planIds: Set<String>,
        startMillis: Long,
        dayCount: Int,
    ): PlanWeekSummary {
        val todayStart = startOfDay(now)
        val plannedJsDays = plannedJsDaysOf(plan)
        val cycleFallback = plan != null && plannedJsDays.isEmpty() &&
            plan.enabledAt > 0 && plan.days.isNotEmpty() && !planHasWeekdayInfo(plan)
        val hasSchedule = plannedJsDays.isNotEmpty() || cycleFallback
        // 空 id 不算本计划：自由训练会话 planId 可能为空串，绝不误打勾。
        val effectivePlanIds = planIds.filter { it.isNotBlank() }.toSet()

        val days = (0 until dayCount).map { offset ->
            val date = Calendar.getInstance().apply {
                timeInMillis = startMillis
                add(Calendar.DAY_OF_MONTH, offset)
            }
            val dateStart = date.timeInMillis
            val dateEnd = Calendar.getInstance().apply {
                timeInMillis = dateStart
                add(Calendar.DAY_OF_MONTH, 1)
            }.timeInMillis
            val jsDay = date.get(Calendar.DAY_OF_WEEK) - 1
            val isPlanned = jsDay in plannedJsDays || cycleFallback
            val daySessions = sessions.filter { it.startedAt in dateStart until dateEnd }
            val hasSession = daySessions.isNotEmpty()
            val hasPlanSession = daySessions.any { it.planId in effectivePlanIds }
            val isFuture = dateStart > todayStart
            PlanWeekDay(
                dateMillis = dateStart,
                jsDayOfWeek = jsDay,
                isPlanned = isPlanned,
                hasSession = hasSession,
                hasPlanSession = hasPlanSession,
                isToday = dateStart == todayStart,
                isFuture = isFuture,
                state = when {
                    isPlanned && hasPlanSession -> PlanDayState.DONE
                    isPlanned && hasSession -> PlanDayState.TRAINED_OFF_PLAN
                    isPlanned && isFuture -> PlanDayState.PLANNED_FUTURE
                    isPlanned -> PlanDayState.MISSED
                    hasSession -> PlanDayState.EXTRA
                    else -> PlanDayState.REST
                },
            )
        }

        val plannedElapsedDays = days.filter { it.isPlanned && !it.isFuture }
        // 分子只数打勾（本计划会话）；绿点不算计划完成。
        val completedPlanned = plannedElapsedDays.count { it.hasPlanSession }
        val rate = if (plan != null && hasSchedule && plannedElapsedDays.isNotEmpty()) {
            ((completedPlanned * 100.0) / plannedElapsedDays.size).roundToInt().coerceIn(0, 100)
        } else {
            null
        }
        return PlanWeekSummary(
            hasPlan = plan != null,
            planName = plan?.name,
            hasSchedule = hasSchedule,
            days = days,
            plannedElapsed = plannedElapsedDays.size,
            completedPlanned = completedPlanned,
            completionRate = rate,
        )
    }

    /** 计划的训练星期集合（JS 口径）；无星期信息时为空集。 */
    fun plannedJsDaysOf(plan: UserPlan?): Set<Int> {
        if (plan == null) return emptySet()
        val result = mutableSetOf<Int>()
        for (day in plan.days) {
            val dayOfWeek = day.dayOfWeek
            if (!dayOfWeek.isNullOrEmpty()) {
                result += dayOfWeek.filter { it in 0..6 }
            } else {
                val fromLabel = jsDayFromLabel(day.dayLabel)
                if (fromLabel >= 0) result += fromLabel
            }
        }
        return result
    }

    private fun planHasWeekdayInfo(plan: UserPlan): Boolean = plannedJsDaysOf(plan).isNotEmpty()

    /** 按「周X」反推 JS 星期（与 TrainingPlanRepository 同口径）。 */
    fun jsDayFromLabel(label: String): Int = when {
        "周一" in label -> 1
        "周二" in label -> 2
        "周三" in label -> 3
        "周四" in label -> 4
        "周五" in label -> 5
        "周六" in label -> 6
        "周日" in label -> 0
        else -> -1
    }

    // ── A 进步叙事 ────────────────────────────────────────────────

    /**
     * 近 [PR_WINDOW_DAYS] 天的 PR 突破事件（最多 [limit] 条，最新在前）。
     *
     * 按会话聚合每个动作的当场最佳 e1RM / 最大重量，与该动作此前的
     * 历史最佳比较：任一突破即生成一条事件；两者同场突破记一条
     * [PrType.BOTH]，两值带原值一并展示（与鸿蒙一致）。
     * 动作首次出现只建立基线。热身组与重量/次数为 0 的组不计。
     */
    fun prEvents(
        sessions: List<WorkoutSession>,
        now: Long,
        nameOf: (String) -> String,
        limit: Int = 5,
    ): List<PrEvent> {
        val windowStart = now - PR_WINDOW_DAYS * DAY_MILLIS
        val bestE1rm = mutableMapOf<String, Double>()
        val bestWeight = mutableMapOf<String, Double>()
        val events = mutableListOf<PrEvent>()

        for (session in sessions.sortedBy { it.startedAt }) {
            // 当场每个动作的最佳值
            val sessionBestE1rm = mutableMapOf<String, Double>()
            val sessionBestWeight = mutableMapOf<String, Double>()
            for (set in session.sets) {
                if (set.isWarmup || set.weight <= 0 || set.reps <= 0 || set.exerciseId.isEmpty()) continue
                val e1rm = estimateOneRepMax(set.weight, set.reps)
                if (e1rm > (sessionBestE1rm[set.exerciseId] ?: 0.0)) {
                    sessionBestE1rm[set.exerciseId] = e1rm
                }
                if (set.weight > (sessionBestWeight[set.exerciseId] ?: 0.0)) {
                    sessionBestWeight[set.exerciseId] = set.weight
                }
            }
            for ((exerciseId, e1rm) in sessionBestE1rm) {
                val weight = sessionBestWeight[exerciseId] ?: 0.0
                val priorE1rm = bestE1rm[exerciseId]
                val priorWeight = bestWeight[exerciseId]
                if (priorE1rm != null && priorWeight != null && session.startedAt >= windowStart) {
                    val e1rmBreak = e1rm > priorE1rm + EPSILON
                    val weightBreak = weight > priorWeight + EPSILON
                    if (e1rmBreak || weightBreak) {
                        events += PrEvent(
                            exerciseId = exerciseId,
                            exerciseName = nameOf(exerciseId),
                            type = when {
                                e1rmBreak && weightBreak -> PrType.BOTH
                                e1rmBreak -> PrType.E1RM
                                else -> PrType.MAX_WEIGHT
                            },
                            e1rmKg = e1rm,
                            previousE1rmKg = priorE1rm,
                            maxWeightKg = weight,
                            previousMaxWeightKg = priorWeight,
                            dateMillis = session.startedAt,
                        )
                    }
                }
                if (e1rm > (bestE1rm[exerciseId] ?: 0.0)) bestE1rm[exerciseId] = e1rm
                if (weight > (bestWeight[exerciseId] ?: 0.0)) bestWeight[exerciseId] = weight
            }
        }
        return events
            .sortedWith(compareByDescending<PrEvent> { it.dateMillis }.thenByDescending { it.valueKg })
            .take(limit)
    }

    /** 累计里程碑：累计容量 / 累计训练次数 / 总动作次数（非热身组 reps）。 */
    fun milestones(sessions: List<WorkoutSession>): ReviewMilestones = ReviewMilestones(
        sessionCount = sessions.size,
        totalVolumeKgReps = sessions.sumOf { sessionVolume(it) },
        totalReps = sessions.sumOf { session ->
            session.sets.filter { !it.isWarmup }.sumOf { it.reps }
        },
    )

    // ── C 肌群状态 ────────────────────────────────────────────────

    /** 距上次训练天数 → 着色等级（0 未练过 … 4 最新鲜）。 */
    fun recencyLevel(daysSince: Int?): Int = when {
        daysSince == null -> 0
        daysSince <= 2 -> 4
        daysSince <= 6 -> 3
        daysSince <= 13 -> 2
        else -> 1
    }

    /**
     * 肌群状态汇总：18 部位 + 6 粗肌群，一次聚合。
     *
     * 每组（排除热身、reps > 0）按动作 primary/secondary 粗肌群计权重
     * （primary 1 / secondary 0.5）：粗肌群直接计入对应组，部位经
     * [FtReviewModel.bodyPartsForMuscle] 展开计入；同一组内同一粗肌群/
     * 同一部位取最高权重不叠加（肩+背都映射斜方肌时只计一次）。
     * 自重动作 weight=0 仍计肌群训练。非 6 粗肌群的未知 id 不计入粗肌群，
     * 部位展开为空时同样不计（与既有口径一致）。
     */
    fun muscleStatus(
        sessions: List<WorkoutSession>,
        now: Long,
        resolveMuscles: (String) -> ExerciseMuscles?,
    ): MuscleStatus {
        val todayStart = startOfDay(now)
        val windowStart = Calendar.getInstance().apply {
            timeInMillis = todayStart
            add(Calendar.DAY_OF_MONTH, -(MUSCLE_SETS_WINDOW_DAYS - 1))
        }.timeInMillis
        val partLastTrainedAt = mutableMapOf<String, Long>()
        val partWeightedSets = mutableMapOf<String, Double>()
        val groupLastTrainedAt = mutableMapOf<String, Long>()
        val groupWeightedSets = mutableMapOf<String, Double>()

        fun creditAll(
            credit: Map<String, Double>,
            startedAt: Long,
            lastTrainedAt: MutableMap<String, Long>,
            weightedSets: MutableMap<String, Double>,
        ) {
            for ((id, weight) in credit) {
                if (startedAt > (lastTrainedAt[id] ?: Long.MIN_VALUE)) {
                    lastTrainedAt[id] = startedAt
                }
                if (startedAt >= windowStart) {
                    weightedSets[id] = (weightedSets[id] ?: 0.0) + weight
                }
            }
        }

        for (session in sessions) {
            for (set in session.sets) {
                if (set.isWarmup || set.reps <= 0) continue
                val muscles = resolveMuscles(set.exerciseId) ?: continue
                val groupCredit = mutableMapOf<String, Double>()
                val partCredit = mutableMapOf<String, Double>()
                fun addMuscle(muscleId: String, weight: Double) {
                    if (muscleId in FtReviewModel.COARSE_MUSCLE_IDS) {
                        groupCredit[muscleId] = maxOf(groupCredit[muscleId] ?: 0.0, weight)
                    }
                    for (part in FtReviewModel.bodyPartsForMuscle(muscleId)) {
                        partCredit[part] = maxOf(partCredit[part] ?: 0.0, weight)
                    }
                }
                for (muscleId in muscles.primaryMuscleIds) addMuscle(muscleId, 1.0)
                for (muscleId in muscles.secondaryMuscleIds) addMuscle(muscleId, 0.5)
                creditAll(partCredit, session.startedAt, partLastTrainedAt, partWeightedSets)
                creditAll(groupCredit, session.startedAt, groupLastTrainedAt, groupWeightedSets)
            }
        }

        fun daysSinceOf(last: Long?): Int? = last?.let {
            // 日历日差：夏令时日长不是 24h，四舍五入而非截断。
            val diff = (todayStart - startOfDay(it)).toDouble() / DAY_MILLIS
            diff.roundToInt().coerceAtLeast(0)
        }

        val parts = FtReviewModel.MUSCLE_IDS.map { id ->
            val daysSince = daysSinceOf(partLastTrainedAt[id])
            MuscleState(
                id = id,
                daysSince = daysSince,
                weightedSets28 = partWeightedSets[id] ?: 0.0,
                level = recencyLevel(daysSince),
            )
        }
        val groups = FtReviewModel.COARSE_MUSCLE_IDS.map { id ->
            val daysSince = daysSinceOf(groupLastTrainedAt[id])
            MuscleGroupState(
                id = id,
                daysSince = daysSince,
                weightedSets28 = groupWeightedSets[id] ?: 0.0,
                level = recencyLevel(daysSince),
            )
        }
        return MuscleStatus(parts = parts, groups = groups)
    }

    /** 18 个部位的状态（与 [FtReviewModel.MUSCLE_IDS] 同序，身体图/点选/排行）。 */
    fun muscleStates(
        sessions: List<WorkoutSession>,
        now: Long,
        resolveMuscles: (String) -> ExerciseMuscles?,
    ): List<MuscleState> = muscleStatus(sessions, now, resolveMuscles).parts

    /** 6 个粗肌群的状态（与 [FtReviewModel.COARSE_MUSCLE_IDS] 同序，欠练 Top3/结论句）。 */
    fun muscleGroupStates(
        sessions: List<WorkoutSession>,
        now: Long,
        resolveMuscles: (String) -> ExerciseMuscles?,
    ): List<MuscleGroupState> = muscleStatus(sessions, now, resolveMuscles).groups

    /**
     * 欠练排序：从未练过最前，其次天数久者优先，
     * 同天数时近 28 天加权组数少者优先，最后按原序稳定。
     */
    private fun <T> neglectedOrder(
        daysSince: (T) -> Int?,
        weightedSets28: (T) -> Double,
        orderIndex: (T) -> Int,
    ): Comparator<T> =
        compareBy<T> { if (daysSince(it) == null) 0 else 1 }
            .thenByDescending { daysSince(it) ?: Int.MAX_VALUE }
            .thenBy { weightedSets28(it) }
            .thenBy { orderIndex(it) }

    /** 18 部位欠练排序（排行抽屉）。 */
    fun neglectedComparator(): Comparator<MuscleState> = neglectedOrder(
        daysSince = { it.daysSince },
        weightedSets28 = { it.weightedSets28 },
        orderIndex = { FtReviewModel.MUSCLE_IDS.indexOf(it.id) },
    )

    /** 粗肌群欠练排序（欠练 Top3 / 结论句；同值按胸/背/肩/手臂/腿/核心原序）。 */
    fun neglectedGroupComparator(): Comparator<MuscleGroupState> = neglectedOrder(
        daysSince = { it.daysSince },
        weightedSets28 = { it.weightedSets28 },
        orderIndex = { FtReviewModel.COARSE_MUSCLE_IDS.indexOf(it.id) },
    )

    /** 粗肌群欠练 Top N（含从未练过）。 */
    fun neglectedGroupTop(states: List<MuscleGroupState>, limit: Int = 3): List<MuscleGroupState> =
        states.sortedWith(neglectedGroupComparator()).take(limit)

    /** 全部部位按欠练程度排序（排行抽屉，18 部位不变）。 */
    fun muscleRanking(states: List<MuscleState>): List<MuscleState> =
        states.sortedWith(neglectedComparator())

    // ── 数值文案（语言无关部分） ──────────────────────────────────

    /** 容量吨数数值文本（一位小数去尾零）：`12400 kg·次 → "12.4"`。 */
    fun tonsValueText(volumeKgReps: Double): String {
        val tons = volumeKgReps / 1000.0
        val rounded = (tons * 10).roundToInt() / 10.0
        return if (rounded % 1.0 == 0.0) {
            rounded.toLong().toString()
        } else {
            String.format(Locale.US, "%.1f", rounded)
        }
    }

    /** 加权组数文本（整数去尾零，否则一位小数）：`6.5 / 6`。 */
    fun weightedSetsText(value: Double): String =
        if (value % 1.0 == 0.0) value.toLong().toString()
        else String.format(Locale.US, "%.1f", value)

    /** 带符号百分比数值：`+12 / -5 / 0`。 */
    fun signedPercentText(percent: Int): String = when {
        percent > 0 -> "+$percent"
        else -> percent.toString()
    }

    // ── 日期内部工具 ──────────────────────────────────────────────

    private const val DAY_MILLIS = 24L * 60 * 60 * 1000
    private const val EPSILON = 0.005

    private fun calendarOf(millis: Long): Calendar =
        Calendar.getInstance().apply { timeInMillis = millis }

    private fun calendarAt(year: Int, month0: Int, dayOfMonth: Int): Calendar {
        val cal = Calendar.getInstance()
        cal.clear()
        cal.set(year, month0, dayOfMonth)
        return cal
    }

    private fun startOfDay(millis: Long): Long = calendarOf(millis).apply {
        set(Calendar.HOUR_OF_DAY, 0)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
    }.timeInMillis
}
