/**
 * 首页 Tab 状态层。
 *
 * 由 PencilAppShell 以 `@State` 持有（生命周期 = 主壳，tab 切换不销毁），
 * HomeContent 以 `@ObjectLink` 消费。装载编排从 HomeContent 迁入，
 * `onVisibleAreaChange` 的「每次可见无条件重读」升级为「按需 refresh」。
 *
 * 数据源优先级不变：① 计划组已启用的预置计划 → ② 目标生成计划 → 空态。
 * 空态再分两支：有进度的草稿 → 「继续训练」；无草稿 / 零进度 → 首练卡。
 * 草稿读取在分支之前，两支共用同一份（D5：首次落草稿才启用计划，空态也能接续）。
 */
import { Context } from '@kit.AbilityKit'
import { StateBase } from './StateBase'
import { UserGoal, TrainingPlan, PlanDay, WorkoutSession } from '../../../../shared/models/TrainingModels'
import WorkoutSessionService, { WeeklyStats } from '../../../../common/services/WorkoutSessionService'
import TrainingPlanService, { TrainingDay, UserPlan } from '../../../../common/services/TrainingPlanService'
import ContentRepository from '../../../../shared/services/ContentRepository'
import { dayFocusMuscles } from '../PlanTabModel'
import { countDistinctPlanDaysById } from '../../../../shared/services/StatsDashboardService'
import { resolveWeekStart } from '../../../../common/utils/WeekUtils'
import GoalRepository from '../../../../shared/services/GoalRepository'
import PlanEngine from '../../../../shared/services/PlanEngine'
import HomePlanService, { HomePlanSummary } from '../../../../shared/services/HomePlanService'
import WorkoutSessionPersistenceBridgeService from '../../../workout/services/WorkoutSessionPersistenceBridgeService'
import SettingsService, { AppSettings } from '../../../../common/services/SettingsService'
import WorkoutDraftService, {
  hasWorkoutDraftProgress,
  WorkoutDraftSnapshot,
  WorkoutExerciseDraft
} from '../../../../common/services/WorkoutDraftService'
import FirstWorkoutPlanService, {
  FirstWorkoutCardData,
  FirstWorkoutItem,
  isFirstWorkoutEligible
} from '../../../../shared/services/FirstWorkoutPlanService'
import TelemetryService from '../../../../common/telemetry/TelemetryService'

export interface HomeWeekDayItem {
  label: string
  dateText: string
  isTrained: boolean
}

@Observed
export class HomeState extends StateBase {
  currentDateText: string = ''
  greetingText: string = ''
  weeklyProgressPercent: number = 0
  // 今日训练卡文案：与「计划」Tab 同源，随当前计划（或目标生成计划）刷新。
  todayTitle: string = '尚未启用计划'
  todayMuscleText: string = '前往计划组选择训练计划'
  todayStatusText: string = '待安排'
  todayExerciseCount: number = 0
  todayDurationMinutes: number = 0
  todayMuscleGroupCount: number = 0
  // 首练空态卡（只在「无启用计划 且 无目标 且 无有进度草稿」分支下可见）。
  // 标题/时长/说明等文案是常量，由 HomeContent 直接从 FirstWorkoutPlanService 读，
  // 状态里只存「随数据变」的三项：是否可见、动作表、覆盖肌群。
  firstWorkoutVisible: boolean = false
  firstWorkoutItems: FirstWorkoutItem[] = []
  firstWorkoutMuscleText: string = ''
  weeklyTrainedCount: number = 0
  weeklyPlannedDays: number = 0
  // 数据一致性收口：本周进度去重所需的活动计划上下文（计划 id + 训练日 id 集合）。
  activePlanId: string = ''
  activePlanDayIds: string[] = []
  weekDays: HomeWeekDayItem[] = []

  // 进行中的训练草稿（首页接续态）：训练页收起后回到首页，主 CTA 变「继续训练」。
  // 四字段默认 0/空 = 无进行中训练，与训练页 persistDraftOnExit 的「零组不落草稿」对齐。
  activeDraftCompletedSets: number = 0
  activeDraftTotalSets: number = 0
  /**
   * 草稿开始时刻（epoch ms，由 load 时从 draft.startedAt 填入）。
   *
   * 胶囊计时的唯一来源：壳层每秒 tick 都拿 now - activeDraftStartedAt 重算，不做累加；
   * 状态里不存秒数快照（存了就得每个 tick 回写，读的人还会误以为是正在走秒的活值）。
   * 0 = 无草稿或 startedAt 不可用。
   */
  activeDraftStartedAt: number = 0
  activeDraftTitle: string = ''
  // 悬浮胶囊要显示的「当前动作 + 该动作内组数」：取自草稿里首个未录满的动作
  // （与训练页 findUnfinishedExerciseIndex 同口径），不是全部动作的合计。
  activeDraftExerciseName: string = ''
  activeDraftExerciseCompleted: number = 0
  activeDraftExerciseTarget: number = 0

  /** 按需装载。[force] 为 true 跳过新鲜度判断（首次 aboutToAppear 用）。 */
  async refresh(context: Context, force: boolean = false): Promise<void> {
    if (!force && !this.needRefresh()) {
      return
    }
    if (!this.tryBeginLoading()) {
      return
    }
    try {
      // 日期与问候是纯计算，每次 refresh 都重算（跨天时能自动更新）。
      this.applyDateAndGreeting()
      await this.load(context)
      this.markLoaded()
    } finally {
      this.endLoading()
    }
  }

  /** 装载主体（等价迁移自 HomeContent.loadDynamicContent）。 */
  private async load(context: Context): Promise<void> {
    const now: number = Date.now()
    // 首练卡先归零：本次装载若命中「有计划 / 有目标」任一分支，它就不得再留上一轮的值
    // （否则启用计划后从训练页回来，卡片还会停在首练态）。只在三级全空分支里重新置真。
    this.firstWorkoutVisible = false
    this.firstWorkoutItems = []
    this.firstWorkoutMuscleText = ''
    const weeklyStats: WeeklyStats = await WorkoutSessionService.getWeeklyStats(context)
    const trainingDates: string[] = await WorkoutSessionService.getTrainingDates(context)
    this.weekDays = this.createWeekDayItems(trainingDates)
    this.weeklyTrainedCount = weeklyStats.count

    // 数据源优先级与「计划」Tab 一致：① 计划组已启用的预置计划 → ② 目标生成计划。
    const goal: UserGoal | undefined = await GoalRepository.loadGoal(context)
    const current: UserPlan | null = await TrainingPlanService.getCurrentPlan(context)
    // 草稿读取提到分支**之前**：它是「继续训练」的唯一判据，空态/首练卡这一支也要用。
    // 放在空态分支之后 return 的位置上，会让空态下永远读不到草稿——有进度也只会显示首练卡。
    // 它只影响主 CTA 的文案与去向，不参与计划派生，所以读早点不改变计划分支的语义。
    const draft: WorkoutDraftSnapshot | null = await WorkoutDraftService.getDraft(context)
    this.applyDraftState(draft)
    const hasDraftProgress: boolean = this.activeDraftCompletedSets > 0

    if (current !== null) {
      const todayTraining: TrainingDay | null = TrainingPlanService.getTodayTraining(current)
      // 预置计划数据模型没有单次时长字段，暂沿用目标设置里的单次时长作为「预计用时」；
      // 未设置目标时为 0（数据缺口，见提交说明）。
      const sessionMinutes: number = goal === undefined ? 0 : goal.sessionMinutes
      const summary: HomePlanSummary = HomePlanService.createSummaryFromCurrentPlan(
        current,
        TrainingPlanService.getTodayLabel(),
        todayTraining,
        sessionMinutes
      )
      this.todayTitle = summary.todayTitle
      this.todayMuscleText = todayTraining === null ? '今日无训练安排' : dayFocusMuscles(todayTraining)
      this.todayStatusText = summary.hasTodayWorkout ? '训练日 · 建议完成' : '休息日 · 恢复优先'
      this.todayExerciseCount = summary.todayExerciseCount
      this.todayDurationMinutes = summary.sessionMinutes
      this.todayMuscleGroupCount = summary.todayMuscleGroupCount
      this.weeklyPlannedDays = summary.weeklyDays
      // 数据一致性收口：记录活动计划上下文供周进度去重（repository 会话 dayId 格式为 current_plan_day_N）。
      this.activePlanId = current.id
      this.activePlanDayIds = this.createCurrentPlanDayIds(current.days.length)
    } else if (goal !== undefined) {
      const plan: TrainingPlan = PlanEngine.generatePlan(goal)
      // 与训练预览同口径的目标日种子（createDaySeedFromGoal），保证两处的「今日训练」是同一天。
      const daySeed: number = HomePlanService.createDaySeedFromGoal(goal.createdAt, now)
      const summary: HomePlanSummary = HomePlanService.createSummary(goal, plan, daySeed)
      const todayDay: PlanDay | undefined = HomePlanService.pickTodayDay(plan, daySeed)
      this.todayTitle = summary.todayTitle
      this.todayMuscleText = todayDay === undefined || todayDay.focusMuscleIds.length === 0
        ? '今日无训练安排'
        : this.muscleNamesOf(todayDay.focusMuscleIds)
      this.todayStatusText = summary.hasTodayWorkout ? '训练日 · 建议完成' : '休息日 · 恢复优先'
      this.todayExerciseCount = summary.todayExerciseCount
      this.todayDurationMinutes = summary.sessionMinutes
      this.todayMuscleGroupCount = summary.todayMuscleGroupCount
      this.weeklyPlannedDays = plan.days.length
      // 目标生成计划：会话落库 planId = 'plan_' + goalId，dayId = 'day_N'（PlanEngine 契约）。
      this.activePlanId = plan.planId
      this.activePlanDayIds = this.createGoalPlanDayIds(plan.days)
    } else {
      // 三级数据源全空（① 无启用计划、② 无目标）—— 两支，看草稿：
      //   有进度草稿 → 主 CTA 是「继续训练」（不铺首练卡，否则那一场就接不上了）；
      //   无草稿 / 零进度 → 首练卡。
      this.applyEmptyState()
      if (hasDraftProgress && draft !== null) {
        this.applyDraftEmptyState(draft)
      } else {
        this.applyFirstWorkoutCard(current !== null, goal !== undefined)
      }
      return
    }

    const settings: AppSettings = await SettingsService.loadSettings(context)
    const sessions: WorkoutSession[] = await WorkoutSessionPersistenceBridgeService.loadPersistedSessions(context)
    // 数据一致性收口：首页环分子改「本周按计划训练日去重」（repository 会话按 planId+dayId），
    // 与计划页「本周 N/M 天」同一口径；不再用周会话数。
    const weekStartDate: Date = resolveWeekStart(new Date(now), settings.weekStart)
    const weekStartTime: number = weekStartDate.getTime()
    const weekEndExclusive: number = weekStartTime + 7 * 86400000
    const distinct: number = countDistinctPlanDaysById(
      sessions, this.activePlanId, this.activePlanDayIds, weekStartTime, weekEndExclusive)
    this.weeklyProgressPercent = this.createProgressPercent(distinct, this.weeklyPlannedDays)
  }

  private createCurrentPlanDayIds(dayCount: number): string[] {
    const ids: string[] = []
    for (let index = 1; index <= dayCount; index++) {
      ids.push('current_plan_day_' + index.toString())
    }
    return ids
  }

  private createGoalPlanDayIds(days: PlanDay[]): string[] {
    const ids: string[] = []
    for (let index = 0; index < days.length; index++) {
      ids.push(days[index].dayId)
    }
    return ids
  }

  // ── 派生（从 HomeContent 迁入） ──────────────────────────────────────────

  private applyDateAndGreeting(): void {
    const now: Date = new Date()
    this.currentDateText = this.formatDateText(now)
    this.greetingText = this.createGreeting(now.getHours())
  }

  private formatDateText(now: Date): string {
    const weekdayLabels: string[] = ['日', '一', '二', '三', '四', '五', '六']
    return (now.getMonth() + 1).toString() + '月' + now.getDate().toString() + '日 周' + weekdayLabels[now.getDay()]
  }

  private createGreeting(hour: number): string {
    if (hour >= 5 && hour < 11) {
      return '早上好，专注训练'
    }
    if (hour >= 11 && hour < 18) {
      return '下午好，专注训练'
    }
    return '晚上好，专注训练'
  }

  /** 目标生成计划的今日肌群名（focusMuscleIds → 中文名）。 */
  private muscleNamesOf(muscleIds: string[]): string {
    const names: string[] = []
    for (let index = 0; index < muscleIds.length; index++) {
      names.push(ContentRepository.getMuscleName(muscleIds[index]))
    }
    return names.join(' · ')
  }

  /** 首页三格指标取值（在 @Builder 内部调用，保证读到的是最新状态）。 */
  metricValue(iconName: string): string {
    if (iconName === 'dumbbell') {
      return this.todayExerciseCount.toString()
    }
    if (iconName === 'clock-3') {
      return this.todayDurationMinutes.toString()
    }
    return this.todayMuscleGroupCount.toString()
  }

  private createProgressPercent(completed: number, planned: number): number {
    if (planned <= 0) {
      return 0
    }
    const percent: number = Math.round(completed * 100 / planned)
    if (percent > 100) {
      return 100
    }
    return percent
  }

  private createWeekDayItems(trainingDates: string[]): HomeWeekDayItem[] {
    const items: HomeWeekDayItem[] = []
    const now: Date = new Date()
    const dayOfWeek: number = now.getDay()
    const mondayOffset: number = dayOfWeek === 0 ? 6 : dayOfWeek - 1
    const monday: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() - mondayOffset)
    const weekdayLabels: string[] = ['一', '二', '三', '四', '五', '六', '日']
    for (let index = 0; index < 7; index++) {
      const date: Date = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + index)
      const item: HomeWeekDayItem = {
        label: weekdayLabels[index],
        dateText: date.getDate().toString(),
        isTrained: this.containsTrainingDate(trainingDates, this.formatDateKey(date))
      }
      items.push(item)
    }
    return items
  }

  private containsTrainingDate(dates: string[], target: string): boolean {
    for (let index = 0; index < dates.length; index++) {
      if (dates[index] === target) {
        return true
      }
    }
    return false
  }

  private formatDateKey(date: Date): string {
    return date.getFullYear().toString() + '-' + this.padTwoDigits(date.getMonth() + 1) + '-' +
      this.padTwoDigits(date.getDate())
  }

  private padTwoDigits(value: number): string {
    if (value < 10) {
      return '0' + value.toString()
    }
    return value.toString()
  }

  private applyEmptyState(): void {
    this.weeklyProgressPercent = 0
    this.todayTitle = '尚未启用计划'
    this.todayMuscleText = '前往计划组选择训练计划'
    this.todayStatusText = '待安排'
    this.todayExerciseCount = 0
    this.todayDurationMinutes = 0
    this.todayMuscleGroupCount = 0
    this.weeklyPlannedDays = 0
    this.activePlanId = ''
    this.activePlanDayIds = []
    // 首练卡也一并复位：从「有计划」回到空态时不能留着上一轮的旧动作表。
    this.firstWorkoutVisible = false
    this.firstWorkoutItems = []
    this.firstWorkoutMuscleText = ''
    // **不清草稿展示态**：本函数只管「无计划的那一半」展示判定，草稿那一半由
    // `applyDraftState` 统一决定（有进度才铺、没进度才清）。在这里无条件清掉，就会把
    // 「有进度草稿 → 继续训练」这条支线抹掉，回首页再也接不上那一场。
    // 也不在这里碰任何落盘数据：本次只改展示判定，不做删除/迁移。
  }

  /**
   * 空态 + 有进度草稿：把今日卡说成「未完成的训练」，主 CTA 由 `activeDraftCompletedSets`
   * 决定为「继续训练」（见 HomeContent 的接续态分支）。
   *
   * 不复用计划卡的标题是因为那两句（「尚未启用计划」/「前往计划组选择训练计划」）与眼前的
   * 「已做 N/M 组」自相矛盾；只改这三句展示文案，不动任何数据。
   */
  private applyDraftEmptyState(draft: WorkoutDraftSnapshot): void {
    this.todayTitle = draft.planName.length > 0 ? draft.planName : '未完成的训练'
    this.todayMuscleText = '继续上次未完成的训练'
    this.todayStatusText = '待继续'
  }

  /**
   * 铺首练卡数据。
   *
   * [hasCurrentPlan] / [hasGoal] 是**调用点实测**的两级数据源结果，不是常量：
   * 卡片是否适用由 `isFirstWorkoutEligible` 统一判定，不允许这里再写一套「只看有无计划」——
   * 那会把「有目标但未启用计划」的老用户错拉进首练卡。
   */
  private applyFirstWorkoutCard(hasCurrentPlan: boolean, hasGoal: boolean): void {
    if (!isFirstWorkoutEligible(hasCurrentPlan, hasGoal)) {
      return
    }
    const card: FirstWorkoutCardData = FirstWorkoutPlanService.buildCardData()
    this.firstWorkoutVisible = card.visible
    this.firstWorkoutItems = card.items
    this.firstWorkoutMuscleText = card.muscleText
    if (card.visible) {
      // 一次进程内只报一次「空态露出」，否则每次 tab 切回首页都算一次露出。
      // 无 props 的事件**不传 props**（与安卓 `reportOnce("home_empty_state_shown")` 同形）：
      // 传 `[]` 会让服务端按 `props_not_object` 拒掉整行——数组的类型是 array 不是 object。
      TelemetryService.reportOnce('home_empty_state_shown')
    }
  }

  /** 把草稿铺成首页接续态；无草稿或草稿无进度时清零。 */
  private applyDraftState(draft: WorkoutDraftSnapshot | null): void {
    if (draft === null || !hasWorkoutDraftProgress(draft)) {
      this.clearDraftState()
      return
    }
    this.activeDraftCompletedSets = draft.completedSets
    this.activeDraftTotalSets = draft.totalTargetSets
    // startedAt 有效性兜底：旧版本/异常写入的 startedAt 可能是 0 或负数，此时
    // (now - 0)/1000 会算出天文数字。不可用就停在 0，宁可显示 00:00 也不显示假值。
    this.activeDraftStartedAt = draft.startedAt > 0 ? draft.startedAt : 0
    this.activeDraftTitle = draft.planName
    // 当前动作：首个未录满的动作（全部录满时退到最后一个）——与训练页的选中口径一致，
    // 否则胶囊上的动作名会和点进去看到的那个对不上。
    let current: WorkoutExerciseDraft | undefined = undefined
    for (let index = 0; index < draft.exercises.length; index++) {
      if (draft.exercises[index].completedSets < draft.exercises[index].targetSets) {
        current = draft.exercises[index]
        break
      }
    }
    if (current === undefined && draft.exercises.length > 0) {
      current = draft.exercises[draft.exercises.length - 1]
    }
    this.activeDraftExerciseName = current === undefined ? draft.currentExerciseName : current.name
    this.activeDraftExerciseCompleted = current === undefined ? 0 : current.completedSets
    this.activeDraftExerciseTarget = current === undefined ? 0 : current.targetSets
  }

  private clearDraftState(): void {
    this.activeDraftCompletedSets = 0
    this.activeDraftTotalSets = 0
    this.activeDraftStartedAt = 0
    this.activeDraftTitle = ''
    this.activeDraftExerciseName = ''
    this.activeDraftExerciseCompleted = 0
    this.activeDraftExerciseTarget = 0
  }
}
