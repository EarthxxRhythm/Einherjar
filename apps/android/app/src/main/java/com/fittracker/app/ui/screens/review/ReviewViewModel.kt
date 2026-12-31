package com.fittracker.app.ui.screens.review

import android.app.Application
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.fittracker.app.R
import com.fittracker.app.data.persist.JsonStore
import com.fittracker.app.data.persist.appDataStore
import com.fittracker.app.data.service.BodyRecordService
import com.fittracker.app.data.service.ContentRepository
import com.fittracker.app.data.service.SettingsService
import com.fittracker.app.data.service.TrainingPlanRepository
import com.fittracker.app.data.service.UserProfileService
import com.fittracker.app.data.service.WeightUnit
import com.fittracker.app.data.service.WeightUtils
import com.fittracker.app.data.service.WorkoutRepository
import com.fittracker.app.data.service.currentLanguageTag
import com.fittracker.app.data.telemetry.TelemetryService
import kotlinx.coroutines.launch

/**
 * 回顾页（「回顾」Tab）的状态持有者。
 *
 * 一期改造后的卡片顺序：周/月透镜 → B 周期结论 → D 计划执行 → A 进步叙事
 * → C 肌群状态 → Effort → Weight。透镜管辖 B/D
 * 两张周期卡（周/月两份数据都备好，屏内按 scale 切换）；A/C/Effort/Weight
 * 为状态型，恒定窗口（卡上标注），聚合口径见 [FtReviewInsights]。
 *
 * 数据态与装载在此，`viewModel()` 取 NavBackStackEntry 作用域实例，
 * tab 切换（`saveState=true`）取回同一实例，装载只跑一次。
 * 纯 UI 交互态（scale/selectedMuscle/effortMetric/goalModalOpen/抽屉开合）留屏内。
 *
 * `load()` 公开 `suspend`（同其他屏：runBlocking 可驱动，规避 Robolectric Main dispatcher 死锁）。
 */
class ReviewViewModel(application: Application) : AndroidViewModel(application) {

    private val store: JsonStore = JsonStore(application.appDataStore)

    // ── 数据态 ────────────────────────────────────────────────────
    // 首帧语义：纯日期计算的字段首帧即真值，依赖数据的字段首帧空态，装载后替换。

    /** 体重目标（kg）；`0` = 从未设置（目标线与按钮走空态）。 */
    var goal by mutableDoubleStateOf(0.0)
        private set

    /** B 本周结论（透镜=周时显示）。 */
    var weekConclusion by mutableStateOf<PeriodConclusion?>(null)
        private set

    /** B 本月结论（透镜=月时显示）。 */
    var monthConclusion by mutableStateOf<PeriodConclusion?>(null)
        private set

    /** D 本周计划执行（周一至周日 7 格）；首帧为无计划空态，装载后替换。 */
    var planWeek by mutableStateOf<PlanWeekSummary?>(
        FtReviewInsights.planWeek(emptyList(), null, System.currentTimeMillis()),
    )
        private set

    /** D 本月计划执行（本月全部日期格）；首帧为无计划空态，装载后替换。 */
    var planMonth by mutableStateOf<PlanWeekSummary?>(
        FtReviewInsights.planMonth(emptyList(), null, System.currentTimeMillis()),
    )
        private set

    /** A 近 90 天 PR 突破事件（最多 5 条）。 */
    var prEvents by mutableStateOf<List<PrEvent>>(emptyList())
        private set

    /** A 累计里程碑；无会话时为 null（不显示假零）。 */
    var milestones by mutableStateOf<ReviewMilestones?>(null)
        private set

    /** C 18 部位状态（与 FtReviewModel.MUSCLE_IDS 同序）；首帧全未练过灰图。 */
    var muscleStates by mutableStateOf<List<MuscleState>>(
        FtReviewInsights.muscleStates(emptyList(), System.currentTimeMillis()) { null },
    )
        private set

    /** C 6 粗肌群状态（胸/背/肩/手臂/腿/核心，欠练 Top3）；首帧全未练过。 */
    var muscleGroupStates by mutableStateOf<List<MuscleGroupState>>(
        FtReviewInsights.muscleGroupStates(emptyList(), System.currentTimeMillis()) { null },
    )
        private set

    var chartLoKg by mutableDoubleStateOf(0.0)
        private set
    var chartHiKg by mutableDoubleStateOf(0.0)
        private set
    var weightCurrent by mutableStateOf<String?>(null)
        private set
    var weightDelta by mutableStateOf("")
        private set
    var weightPoints by mutableStateOf<List<Pair<Float, Float>>>(emptyList())
        private set
    var weightUnit by mutableStateOf(WeightUnit.KG)
        private set
    var hasWeightRecords by mutableStateOf(false)
        private set
    var effortLevels by mutableStateOf<List<Int>>(emptyList())
        private set

    /** 装载回顾数据。 */
    suspend fun load() {
        // `review_viewed`：load() 由屏侧 `LaunchedEffect(Unit)` 触发，等价于「看了一次回顾」。
        // 用 reportOnce（一次进程内最多一条）而不是 report：来回切 tab 会刷量。
        // 本事件无 props，不传 props。
        TelemetryService.reportOnce("review_viewed")
        val res = getApplication<Application>().resources
        val now = System.currentTimeMillis()
        val settings = SettingsService.loadSettings(store)
        val weekStart = settings.weekStart
        // 体重目标：`0` = 从未设置（目标线与按钮走空态）。
        goal = settings.weightGoalKg
        weightUnit = UserProfileService.loadProfile(store).weightUnit
        val sessions = WorkoutRepository.getSessions(store)

        // C 肌群状态先算：B 的欠练分句依赖粗肌群状态。
        val muscleStatus = FtReviewInsights.muscleStatus(sessions, now) { exerciseId ->
            ContentRepository.getExercise(exerciseId)?.let { exercise ->
                ExerciseMuscles(exercise.primaryMuscleIds, exercise.secondaryMuscleIds)
            }
        }
        muscleStates = muscleStatus.parts
        muscleGroupStates = muscleStatus.groups

        // B 周期结论：透镜管辖 B/D，两张卡周/月两份数据都备好。
        weekConclusion = FtReviewInsights.periodConclusion(sessions, now, weekStart, isMonth = false, muscleStatus.groups)
        monthConclusion = FtReviewInsights.periodConclusion(sessions, now, weekStart, isMonth = true, muscleStatus.groups)

        // D 计划执行：当前启用计划（无计划时 planWeek 给空态引导数据）。
        // 打勾只认本计划会话：等价集 = UserPlan.id + 来源预置 id（旧会话
        // 可能按预置 id 落盘），与鸿蒙 loadPlanWeek 同口径。
        val currentPlan = TrainingPlanRepository.getCurrentPlan(store)
        val planIds = buildSet {
            currentPlan?.let { add(it.id) }
            val presetId = TrainingPlanRepository.getPresetIdForPlan(currentPlan)
            if (presetId.isNotEmpty()) add(presetId)
        }
        planWeek = FtReviewInsights.planWeek(sessions, currentPlan, now, planIds)
        planMonth = FtReviewInsights.planMonth(sessions, currentPlan, now, planIds)

        // A 进步叙事：近 90 天 PR 事件 + 累计里程碑。
        val languageTag = currentLanguageTag()
        prEvents = FtReviewInsights.prEvents(sessions, now, nameOf = { exerciseId ->
            val exercise = ContentRepository.getExercise(exerciseId)
            when {
                exercise == null -> exerciseId
                languageTag.startsWith("zh") -> exercise.nameZh
                else -> exercise.nameEn.ifBlank { exercise.nameZh }
            }
        })
        milestones = if (sessions.isEmpty()) null else FtReviewInsights.milestones(sessions)

        // 努力程度（近 8 次训练的整体 RPE）。
        effortLevels = FtReviewModel.effortLevels(sessions, 8)

        // 体重记录：有记录用真实值；无记录时主数值/脚注为 `--` 空态（不回落样例）。
        // 「较上月」脚注口径：近 30 天首尾之差。
        val records = BodyRecordService.loadRecords(store)
        if (records.isNotEmpty()) {
            val monthTrend = BodyRecordService.monthTrend(records, now)
            val deltaKg = monthTrend?.deltaKg ?: BodyRecordService.weekDeltaKg(records, now)
            weightCurrent = FtReviewModel.weightCurrentText(records.last().kg, weightUnit)
            weightDelta = res.getString(
                R.string.review_weight_delta_month,
                FtReviewModel.weightDeltaValue(deltaKg, weightUnit) + " " + WeightUtils.unitLabel(weightUnit),
            )
            hasWeightRecords = true
            val trend = BodyRecordService.weekTrend(records, now, weekStart, currentLanguageTag())
            if (trend != null) {
                weightPoints = FtReviewModel.weightPoints(trend.values)
                // 量程随折线一起记录：目标线必须落在同一坐标系里，否则线位置是假的。
                chartLoKg = (trend.values.minOrNull() ?: 0f).toDouble()
                chartHiKg = (trend.values.maxOrNull() ?: 0f).toDouble()
            }
        } else {
            // 记录被清空（删除 / 切账号）时复位折线与量程——否则残留上一次的曲线与目标线。
            hasWeightRecords = false
            weightCurrent = null
            weightDelta = res.getString(R.string.review_weight_delta_month, FtReviewModel.EMPTY_VALUE)
            weightPoints = emptyList()
            chartLoKg = 0.0
            chartHiKg = 0.0
        }
    }

    /**
     * 保存体重目标（目标弹窗的 onSave）。目标必须跨会话存在，否则每次进页都回到未设置态。
     * 更新本地状态 + 持久化（`SettingsService.saveWeightGoal`）。
     */
    fun saveGoal(value: Double) {
        goal = value
        viewModelScope.launch {
            SettingsService.saveWeightGoal(store, value)
        }
    }
}
