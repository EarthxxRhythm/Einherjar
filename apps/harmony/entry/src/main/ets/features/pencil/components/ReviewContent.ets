/** ReviewContent - 回顾 Tab 界面体（供 PencilAppShell 与独立注册页复用）。
 *
 * 一期改造结构（上→下）：周/月透镜（管辖 B/D 两张周期卡）→ B 周期结论 →
 * D 计划执行（候选 C 时间轴，周 7 节点 / 月按周拆轴）→ A 进步叙事（恒近90天 PR + 累计里程碑）
 * → C 肌群状态（距上次天数着色 + 欠练 Top3）→ 努力程度（近 8 次）→
 * 体重与目标。A/C/努力/体重为状态型不随透镜。聚合全在 ReviewV2Service
 * 纯函数；旧写死 headline、三统计卡、肌群三模式、静态 1RM 四行与
 * 一致性热力卡已删除。
 */

import { ColorTokens, MotionTokens, RadiusTokens } from '../../../common/styles/DesignTokens'
import ReviewV2Service, {
  ExerciseMuscles, MusclePartStatus, MuscleStatusSummary, PlanWeekSummary,
  PrEvent, ReviewMilestones, ReviewPeriodStats
} from '../../../shared/services/ReviewV2Service'
import ReviewInsightsService from '../../../shared/services/ReviewInsightsService'
import WorkoutSessionPersistenceBridgeService from '../../workout/services/WorkoutSessionPersistenceBridgeService'
import { ExerciseContent, WorkoutSession } from '../../../shared/models/TrainingModels'
import SettingsService, { AppSettings } from '../../../common/services/SettingsService'
import UserProfileService, { UserProfile, WeightUnit } from '../../../common/services/UserProfileService'
import { kgToDisplay, displayToKg, weightUnitLabel } from '../../../common/utils/WeightUtils'
import BodyRecordService from '../../../shared/services/BodyRecordService'
import TrainingPlanService, { TrainingDay, UserPlan } from '../../../common/services/TrainingPlanService'
import ContentRepository from '../../../shared/services/ContentRepository'
import { WeightRecord, BodyTrend } from '../../../shared/models/BodyModels'
import { WeekStart } from '../../../common/utils/WeekUtils'
import { shakeField } from '../../../common/utils/FieldShake'
import TelemetryService from '../../../common/telemetry/TelemetryService'
import { SegmentedPill, SegmentedPillItem, createSegmentedPillItem } from '../../../components/SegmentedPill'
import {
  RECENCY_FILLS, RECENCY_LEGEND, RECENCY_LEGEND_LABELS, REVIEW_LABEL2, REVIEW_LABEL3
} from './review/ReviewChartPalette'
import { MM_MUSCLE_KEYS, MM_MUSCLE_LABELS, ReviewMuscleMap } from './review/ReviewMuscleMap'
import { ReviewMuscleDetailRow, ReviewNeglectedTop3 } from './review/ReviewMuscleRanking'
import {
  ReviewWeightGoalCard, ReviewWeightGoalModal, WeightChartPoint
} from './review/ReviewWeightGoalCard'
import { ReviewEffortCard } from './review/ReviewEffortCard'
import {
  ReviewConclusionCard, ReviewPlanWeekCard, ReviewProgressCard
} from './review/ReviewV2Cards'
import { DOCK_INSET } from '../../../common/utils/NavBarGeometry'

/**
 * 回顾页分段控件项表。模块级常量（不是 build 内新建数组）：`SegmentedPill`
 * 会按 `items` 逐项测量宽度，每次 build 换新数组会让测量失效、滑块归零。
 * 肌群三模式分段已随一期改造删除，只剩周/月透镜与努力程度 RIR/RPE。
 */
const TIME_SCALE_ITEMS: SegmentedPillItem[] = [
  createSegmentedPillItem('week', '周'),
  createSegmentedPillItem('month', '月')
]

/**
 * 回顾页固定头部展开高：上 8 + 工具条 50（按钮 44 + 容器 padding 3×2）+ 下 16.3。
 * **不含状态栏**——鸿蒙窗口非全屏，页面区已在状态栏之下。
 */
const REVIEW_HEADER_HEIGHT: number = 74.3
/** 收起 / 展开滚动阈值（vp），相对锚点计算；收起 24 > 展开 12 留迟滞。 */
const REVIEW_CHROME_COLLAPSE: number = 24
const REVIEW_CHROME_EXPAND: number = 12

@Component
export struct ReviewContent {
  // Tab 常驻（visibility 切换，aboutToAppear 只跑一次）：壳在切到本 Tab 时 bump，
  // 触发重读，避免身体数据/训练会话更新后本页残留旧数据（模式同 PlanContent.reloadToken）。
  @Prop @Watch('onReloadTokenChanged') reloadToken: number = 0
  /** 周/月透镜：管辖 B 结论 / D 计划执行两张周期卡，其余状态型卡恒定窗口。 */
  @State private timeScale: string = 'week'
  @State private hasHistory: boolean = false
  @State private weekStats: ReviewPeriodStats = ReviewV2Service.createEmptyPeriodStats()
  @State private monthStats: ReviewPeriodStats = ReviewV2Service.createEmptyPeriodStats()
  /** 当前计划名（D 卡）；空串 = 尚未启用计划。 */
  @State private currentPlanName: string = ''
  @State private planWeek: PlanWeekSummary = ReviewV2Service.createEmptyPlanWeek()
  /** D 卡月模式数据（与 planWeek 同时备好，透镜切换只换展示不重读）。 */
  @State private planMonth: PlanWeekSummary = ReviewV2Service.createEmptyPlanMonth()
  @State private prEvents: PrEvent[] = []
  @State private milestones: ReviewMilestones = ReviewV2Service.createEmptyMilestones()
  @State private muscleStatus: MuscleStatusSummary = ReviewV2Service.createEmptyMuscleStatus()
  @State private selectedMuscleKey: string = ''
  @State private effortMode: string = 'rir'
  /** 努力程度序列（近 8 次已评价训练的整体 RPE）；空 = 无数据。 */
  @State private effortLevels: number[] = []
  @State private showGoalModal: boolean = false
  /** 体重目标（kg）；`0` = 从未设置。 */
  @State private goalWeight: number = 0
  @State private goalInputText: string = ''
  @State private goalError: string = ''
  @State private shakeOffset: number = 0
  /** 展示单位（设置 · 体重单位）；基准值始终 kg。 */
  @State private displayUnit: WeightUnit = 'kg'
  /** 真实当前体重（kg）；undefined = 尚无记录，体重卡空态 `--`。 */
  @State private bodyWeightKg: number | undefined = undefined
  @State private bodyWeightDeltaKg: number = 0
  @State private weightChartPoints: WeightChartPoint[] = []
  @State private chartLoKg: number = 0
  @State private chartHiKg: number = 0
  @State private goalPressed: boolean = false
  /** 可收起头部是否收起（对齐安卓 FtChromeState.collapsed），经回调同步底栏。 */
  @State private chromeCollapsed: boolean = false
  onChromeCollapsed?: (collapsed: boolean) => void

  private weekStartKey: WeekStart = 'monday'
  /**
   * 滚动控制器。**必须挂 onScroll 不能挂 onDidScroll**：Scroll 官方文档明确
   * 不支持 onDidScroll，挂上去静默失效（真机实测头部与底栏都不收）。
   */
  private reviewScroller: Scroller = new Scroller()
  private chromeAnchorY: number = 0
  private scrollBaselineReady: boolean = false
  /** 两块画布重绘信号（Canvas 不走 @State 差量，父装载完 bump 触发子组件重绘）。 */
  @State private bodymapRevision: number = 0
  @State private weightChartRevision: number = 0

  async aboutToAppear(): Promise<void> {
    await this.loadReviewData()
  }

  /** reloadToken 变化（壳切到本 Tab 时 bump）→ 复位 chrome + 重读。 */
  onReloadTokenChanged(): void {
    // `review_viewed`：壳切到本 Tab 才算「看了一次回顾」。
    // 用 reportOnce（一次进程内最多一条）而不是 report：tab 来回切会刷量，口径与
    // `home_empty_state_shown` 一致。本事件无 props，**不传 props**（传 [] 会让服务端
    // 按 props_not_object 拒整行）。
    // 本页是常驻 Tab（visibility 切换，不重建）：在回顾页收起头部后切走再切回，
    // 若不复位就会看到一个既没头部也没底栏、滚动位置还停在中间的页面。
    // 安卓 `FtApp.kt:91-99` 正是为此在所有帧切换时 `chrome.updateCollapsed(false)`。
    this.resetChrome()
    this.loadReviewData()
    TelemetryService.reportOnce('review_viewed')
  }

  /** 头部/底栏回到展开态，并让下一次滚动重新取锚点（否则判定会与真实位移错位）。 */
  private resetChrome(): void {
    this.scrollBaselineReady = false
    this.applyChrome(false)
  }

  /**
   * 滚动驱动头部与底栏收起。
   *
   * **判定口径必须与安卓不同，这不是抄漏**：安卓 `observeChromeOnScroll` 用的是
   * `snapshotFlow { scrollState.value }` 的逐次发射差（Compose 一帧最多发一次），
   * 所以 `dy > 6` 相当于「一帧位移超过 6vp」，快速抛滑时轻松达到。
   * 鸿蒙 `Scroll.onScroll` 的回调粒度细得多——真机实测每次只有 1.5–2vp
   * （一帧要发三四条），照搬 `dy > 6` 的结果是**永远不触发**，头部与底栏永不上收。
   *
   * 因此改写成与回调频率无关的「迟滞极值」判定，方向语义与安卓一致：
   * - 展开态：锚点跟随**最低点**，从最低点再向下拉 `REVIEW_CHROME_COLLAPSE` 才收起；
   * - 收起态：锚点跟随**最高点**，从最高点向上推 `REVIEW_CHROME_EXPAND` 就展开；
   * - 回顶（`y <= 4`）无条件展开。
   *
   * 收起阈值 24 > 展开阈值 12，构成迟滞区间，避免在阈值附近来回抖。
   */
  private observeChromeScroll(y: number): void {
    if (!this.scrollBaselineReady) {
      this.scrollBaselineReady = true
      this.chromeAnchorY = y
      return
    }
    // 回顶一律展开，并把锚点落回顶部。
    if (y <= 4) {
      this.chromeAnchorY = y
      this.applyChrome(false)
      return
    }
    if (!this.chromeCollapsed) {
      // 展开态：锚点只跟着往上走（记录最低点），越过收起阈值才收起。
      if (y < this.chromeAnchorY) {
        this.chromeAnchorY = y
      } else if (y - this.chromeAnchorY > REVIEW_CHROME_COLLAPSE) {
        this.chromeAnchorY = y
        this.applyChrome(true)
      }
      return
    }
    // 收起态：锚点只跟着往下走（记录最高点），回撤到展开阈值就展开。
    if (y > this.chromeAnchorY) {
      this.chromeAnchorY = y
    } else if (this.chromeAnchorY - y > REVIEW_CHROME_EXPAND) {
      this.chromeAnchorY = y
      this.applyChrome(false)
    }
  }

  /** 写入收起态并同步壳层（只在这里触发回调，避免重复下发）。 */
  private applyChrome(collapsed: boolean): void {
    if (collapsed === this.chromeCollapsed) {
      return
    }
    this.chromeCollapsed = collapsed
    if (this.onChromeCollapsed !== undefined) {
      this.onChromeCollapsed(collapsed)
    }
  }

  private async loadReviewData(): Promise<void> {
    const now: number = Date.now()
    const context = this.getUIContext().getHostContext()
    if (context === undefined) {
      this.applyEmptyState(now)
      this.redrawCanvases()
      return
    }
    try {
      const settings: AppSettings = await SettingsService.loadSettings(context)
      this.weekStartKey = settings.weekStart
      this.goalWeight = settings.weightGoalKg
      try {
        const profile: UserProfile = await UserProfileService.loadProfile(context)
        this.displayUnit = profile.weightUnit
      } catch (error) {
        // 读取失败保持 kg 基准显示
      }
      const sessions: WorkoutSession[] =
        await WorkoutSessionPersistenceBridgeService.loadPersistedSessions(context)
      this.hasHistory = sessions.length > 0
      // B 结论卡：周/月两期都算好，透镜切换只换展示不重读。
      this.weekStats = ReviewV2Service.createPeriodStats(sessions, 'week', now, settings.weekStart)
      this.monthStats = ReviewV2Service.createPeriodStats(sessions, 'month', now, settings.weekStart)
      // A 进步叙事：近90天 PR 事件 + 累计里程碑。
      this.prEvents = ReviewV2Service.createPrEvents(
        sessions, now, (exerciseId: string) => this.exerciseNameOf(exerciseId))
      this.milestones = ReviewV2Service.createMilestones(sessions)
      // C 肌群状态：距上次天数 + 近4周加权组数（primary 1 / secondary 0.5、排热身）。
      this.muscleStatus = ReviewV2Service.createMuscleStatus(
        sessions, now, MM_MUSCLE_KEYS, (exerciseId: string) => this.musclesOf(exerciseId))
      if (!this.muscleStatus.hasData) {
        this.selectedMuscleKey = ''
      }
      this.effortLevels = ReviewInsightsService.createEffortLevels(sessions, 8)
      await this.loadBodyWeight(context, now)
      await this.loadPlanPeriod(context, sessions, now)
    } catch (error) {
      this.applyEmptyState(now)
    }
    this.redrawCanvases()
  }

  /** 装载完成后显式重绘两块 Canvas（数据变化只重渲染文字，画布停在旧图）。 */
  private redrawCanvases(): void {
    this.weightChartRevision += 1
    this.bodymapRevision += 1
  }

  /**
   * D 计划执行（随透镜）：当前计划的星期安排（dayOfWeek，缺失时 dayLabel「周X」
   * 兜底，与 TrainingPlanService.resolveTodayTrainingIndex 同口径）对照实际会话。
   * 会话 planId 落的是 UserPlan.id，预置 id 一并纳入等价集。无计划走空态引导。
   * 周（7 格）与月（全部日期）两份数据同时备好，透镜切换只换展示不重读
   * （与 B 卡 weekStats/monthStats 同做法）。
   */
  private async loadPlanPeriod(context: Context, sessions: WorkoutSession[], now: number): Promise<void> {
    try {
      const current: UserPlan | null = await TrainingPlanService.getCurrentPlan(context)
      if (current === null) {
        this.currentPlanName = ''
        this.planWeek = ReviewV2Service.createPlanWeek(sessions, [], [], false, now)
        this.planMonth = ReviewV2Service.createPlanMonth(sessions, [], [], false, now)
        return
      }
      this.currentPlanName = current.name
      const ids: string[] = [current.id]
      const presetId: string = TrainingPlanService.getPresetIdForPlan(current)
      if (presetId.length > 0) {
        ids.push(presetId)
      }
      const plannedWeekdays: number[] = this.plannedWeekdaysOf(current.days)
      this.planWeek = ReviewV2Service.createPlanWeek(
        sessions, plannedWeekdays, ids, true, now)
      this.planMonth = ReviewV2Service.createPlanMonth(
        sessions, plannedWeekdays, ids, true, now)
    } catch (error) {
      this.currentPlanName = ''
      this.planWeek = ReviewV2Service.createPlanWeek(sessions, [], [], false, now)
      this.planMonth = ReviewV2Service.createPlanMonth(sessions, [], [], false, now)
    }
  }

  /** 计划训练日 → 星期集合（JS getDay 口径 0=周日…6=周六，去重）。 */
  private plannedWeekdaysOf(days: TrainingDay[]): number[] {
    const weekdays: number[] = []
    for (let index = 0; index < days.length; index++) {
      const dayOfWeek: number[] | undefined = days[index].dayOfWeek
      if (dayOfWeek !== undefined && dayOfWeek.length > 0) {
        for (let cursor = 0; cursor < dayOfWeek.length; cursor++) {
          if (weekdays.indexOf(dayOfWeek[cursor]) < 0) {
            weekdays.push(dayOfWeek[cursor])
          }
        }
      } else {
        const labelWeekday: number = this.weekdayFromLabel(days[index].dayLabel)
        if (labelWeekday >= 0 && weekdays.indexOf(labelWeekday) < 0) {
          weekdays.push(labelWeekday)
        }
      }
    }
    return weekdays
  }

  private weekdayFromLabel(label: string): number {
    if (label.includes('周一')) return 1
    if (label.includes('周二')) return 2
    if (label.includes('周三')) return 3
    if (label.includes('周四')) return 4
    if (label.includes('周五')) return 5
    if (label.includes('周六')) return 6
    if (label.includes('周日')) return 0
    return -1
  }

  /** 动作肌群归属（经内容库解析）；未收录返回空。 */
  private musclesOf(exerciseId: string): ExerciseMuscles {
    const exercise: ExerciseContent | undefined = ContentRepository.getExerciseById(exerciseId)
    if (exercise === undefined) {
      const empty: ExerciseMuscles = { primary: [], secondary: [] }
      return empty
    }
    const muscles: ExerciseMuscles = {
      primary: exercise.primaryMuscleIds,
      secondary: exercise.secondaryMuscleIds
    }
    return muscles
  }

  private exerciseNameOf(exerciseId: string): string {
    const exercise: ExerciseContent | undefined = ContentRepository.getExerciseById(exerciseId)
    return exercise === undefined ? exerciseId : exercise.nameZh
  }

  /** 全量复位为空态（无 context / 装载失败 / 切账号后无数据都不残留旧卡面）。 */
  private applyEmptyState(now: number): void {
    this.hasHistory = false
    this.weekStats = ReviewV2Service.createEmptyPeriodStats()
    this.monthStats = ReviewV2Service.createEmptyPeriodStats()
    this.currentPlanName = ''
    this.planWeek = ReviewV2Service.createPlanWeek([], [], [], false, now)
    this.planMonth = ReviewV2Service.createPlanMonth([], [], [], false, now)
    this.prEvents = []
    this.milestones = ReviewV2Service.createEmptyMilestones()
    this.muscleStatus = ReviewV2Service.createEmptyMuscleStatus()
    this.selectedMuscleKey = ''
    this.effortLevels = []
    this.bodyWeightKg = undefined
    this.weightChartPoints = []
    this.chartLoKg = 0
    this.chartHiKg = 0
  }

  // ── B 结论卡派生 ──────────────────────────────────────────────────────

  private currentStats(): ReviewPeriodStats {
    return this.timeScale === 'month' ? this.monthStats : this.weekStats
  }

  private conclusionText(): string {
    let topLabel: string = ''
    let topDays: number = -2
    if (this.muscleStatus.hasData && this.muscleStatus.groups.length > 0) {
      topLabel = this.muscleStatus.groups[0].label
      topDays = this.muscleStatus.groups[0].daysSince
    }
    return ReviewV2Service.createConclusionText(
      this.timeScale, this.currentStats(), this.hasHistory, topLabel, topDays)
  }

  // ── C 肌群状态卡派生 ──────────────────────────────────────────────────

  private muscleLevels(): number[] {
    const levels: number[] = []
    for (let index = 0; index < this.muscleStatus.parts.length; index++) {
      levels.push(this.muscleStatus.parts[index].level)
    }
    return levels
  }

  private selectedPart(): MusclePartStatus | undefined {
    for (let index = 0; index < this.muscleStatus.parts.length; index++) {
      if (this.muscleStatus.parts[index].key === this.selectedMuscleKey) {
        return this.muscleStatus.parts[index]
      }
    }
    return undefined
  }

  private selectedDaysSince(): number {
    const part: MusclePartStatus | undefined = this.selectedPart()
    return part === undefined ? -1 : part.daysSince
  }

  private selectedWeightedSets(): number {
    const part: MusclePartStatus | undefined = this.selectedPart()
    return part === undefined ? 0 : part.weightedSets4w
  }

  private selectedPartLabel(): string {
    const index: number = MM_MUSCLE_KEYS.indexOf(this.selectedMuscleKey)
    return index >= 0 && index < MM_MUSCLE_LABELS.length ? MM_MUSCLE_LABELS[index] : ''
  }

  private async loadBodyWeight(context: Context, now: number): Promise<void> {
    const records: WeightRecord[] = await BodyRecordService.loadRecords(context)
    if (records.length === 0) {
      // 记录被清空（删除 / 切账号）时复位折线与量程——否则会残留上一次的曲线与目标线。
      this.bodyWeightKg = undefined
      this.weightChartPoints = []
      this.chartLoKg = 0
      this.chartHiKg = 0
      return
    }
    const latest: number | undefined = BodyRecordService.latestKg(records)
    if (latest !== undefined) {
      this.bodyWeightKg = latest
    }
    const month: BodyTrend | undefined = BodyRecordService.monthTrend(records, now)
    if (month !== undefined) {
      this.bodyWeightDeltaKg = month.deltaKg
    }
    // 折线点由周趋势序列派生（与体重卡数字同源）。
    const week: BodyTrend | undefined = BodyRecordService.weekTrend(records, now, this.weekStartKey)
    if (week !== undefined) {
      this.weightChartPoints = this.buildWeightChartPoints(week.values)
    }
  }

  /**
   * 由真实体重序列派生折线坐标：x 均匀铺满绘图区，y 按 min/max 归一。
   *
   * 绘图区取自本组件既有坐标（x 12–330、y 16–100，见 `ReviewWeightGoalCard` 内 `drawWeightChart` 的网格与面积基线）。
   * 上界 100 与安卓 `WEIGHT_PLOT_BOTTOM` 同值：两端折线在同一量程里归一，高度才可比。
   * 面积基线仍是 120（安卓 `WEIGHT_AREA_BASE_Y`）——填充往网格下缘再延一档，不是绘图区。
   */
  private buildWeightChartPoints(values: number[]): WeightChartPoint[] {
    const points: WeightChartPoint[] = []
    if (values.length === 0) {
      return points
    }
    const x0: number = 12
    const x1: number = 330
    const yTop: number = 16
    const yBottom: number = 100
    let lo: number = values[0]
    let hi: number = values[0]
    for (let index = 0; index < values.length; index++) {
      if (values[index] < lo) {
        lo = values[index]
      }
      if (values[index] > hi) {
        hi = values[index]
      }
    }
    // 归一量程对外暴露给目标线计算：目标线与折线必须共用同一坐标系，否则线位置是假的。
    this.chartLoKg = lo
    this.chartHiKg = hi
    const span: number = hi - lo === 0 ? 1 : hi - lo
    const count: number = values.length
    for (let index = 0; index < count; index++) {
      const x: number = count === 1
        ? x0
        : x0 + (x1 - x0) * index / (count - 1)
      const y: number = yBottom - (values[index] - lo) / span * (yBottom - yTop)
      points.push({ x: x, y: y })
    }
    return points
  }

  /** 体重卡主数值：有真实记录用真实值，无记录显示空态 `--`（不回落原型样例）。 */
  private weightCardCurrentText(): string {
    if (this.bodyWeightKg === undefined) {
      return '--'
    }
    return this.weightSampleText(this.bodyWeightKg)
  }

  /** 体重卡「较上月」脚注：有真实记录用近 30 天差值，无记录显示空态脚注。 */
  private weightCardDeltaText(): string {
    if (this.bodyWeightKg === undefined) {
      return '较上月 --'
    }
    return '较上月 ' + this.signedWeightSampleText(this.bodyWeightDeltaKg)
  }

  /** 体重值（kg 基准）→ 当前单位下的展示文本。 */
  private weightSampleText(kg: number): string {
    return Math.round(kgToDisplay(kg, this.displayUnit) * 10) / 10 + ' ' + weightUnitLabel(this.displayUnit)
  }

  /** 体重差值（kg 基准）→ 当前单位下带符号的展示文本。 */
  private signedWeightSampleText(deltaKg: number): string {
    const value: number = kgToDisplay(deltaKg, this.displayUnit)
    const sign: string = value >= 0 ? '+' : '−'
    return sign + (Math.round(Math.abs(value) * 10) / 10).toString() + ' ' + weightUnitLabel(this.displayUnit)
  }

  /** 目标体重展示文本（显示单位、不含单位标签）；未设置返回空态 `--`。 */
  private goalWeightText(): string {
    if (this.goalWeight <= 0) {
      return '--'
    }
    // 目标体重以 kg 存储，展示时按当前单位换算。
    const displayValue: number = kgToDisplay(this.goalWeight, this.displayUnit)
    if (Math.round(displayValue * 10) % 10 === 0) {
      return Math.round(displayValue).toString()
    }
    return displayValue.toFixed(1)
  }

  /**
   * 目标线在绘图区的 y 坐标；返回 `-1` 表示不画线。
   *
   * 三种不画线的情形：未设置目标、折线量程退化（0 或 1 个点）、目标落在量程外。
   * 原实现用固定基准 71 kg / 固定跨度 4 kg 换算，与真实曲线不在同一坐标系——那条线看起来
   * 有目标，位置却是假的；量程外的目标若 clamp 到边界，又会被读成「已达成/已达上限」。
   */
  private goalLineY(): number {
    if (this.goalWeight <= 0 || this.chartHiKg <= this.chartLoKg) {
      return -1
    }
    if (this.goalWeight > this.chartHiKg || this.goalWeight < this.chartLoKg) {
      return -1
    }
    const ratio: number = (this.chartHiKg - this.goalWeight) / (this.chartHiKg - this.chartLoKg)
    // 与折线共用 16–100 的量程（跨度 84）。写死 104 会让目标线比真实位置低一档。
    return 16 + ratio * 84
  }

  private openGoalModal(): void {
    // 未设置目标时输入框留空（不预填 `--`，那会让用户以为要在此基础上编辑）。
    this.goalInputText = this.goalWeight > 0 ? this.goalWeightText() : ''
    // 每次打开回到干净态：上一次的错误提示不应遗留到下一次
    this.goalError = ''
    this.shakeOffset = 0
    this.showGoalModal = true
  }

  private closeGoalModal(): void {
    this.goalError = ''
    this.shakeOffset = 0
    this.showGoalModal = false
  }

  private async saveGoal(): Promise<void> {
    const value: number = Number(this.goalInputText)
    // 输入框为显示单位下的值，边界同按单位换算（30–200 kg）。
    // 空值/非数字单列：NaN 与任何数比较都为 false，会漏进保存分支。
    // 越界不静默收敛到边界——那是无声改写用户输入；改为报错 + 红框 + 抖动，让用户自己改。
    const minDisplay: number = kgToDisplay(30, this.displayUnit)
    const maxDisplay: number = kgToDisplay(200, this.displayUnit)
    const isEmpty: boolean = this.goalInputText.trim().length === 0
    if (isEmpty || !Number.isFinite(value) || value < minDisplay || value > maxDisplay) {
      this.goalError = this.goalRangeHint()
      shakeField(this.getUIContext(), (offset: number) => {
        this.shakeOffset = offset
      })
      return
    }
    const kg: number = displayToKg(value, this.displayUnit)
    const previous: number = this.goalWeight
    this.goalWeight = kg
    this.showGoalModal = false
    this.weightChartRevision += 1
    const context = this.getUIContext().getHostContext()
    if (context === undefined) {
      return
    }
    // 落库：目标必须是跨会话存在的数据，否则每次进页都回到未设置态（等于假数据）。
    await SettingsService.saveWeightGoal(context, kg)
    if (SettingsService.getLastPersistenceError().length > 0) {
      this.goalWeight = previous
      this.showGoalModal = true
      this.goalError = '保存失败，请重试'
      this.weightChartRevision += 1
    }
  }

  /** 目标体重越界时的提示文案（按当前显示单位取整，避免出现 66.1386 这类值）。 */
  private goalRangeHint(): string {
    const minLabel: number = Math.round(kgToDisplay(30, this.displayUnit))
    const maxLabel: number = Math.round(kgToDisplay(200, this.displayUnit))
    return '请输入 ' + minLabel.toString() + '–' + maxLabel.toString() + ' ' + weightUnitLabel(this.displayUnit)
  }

  build() {
    Stack() {
      Column() {
        // 胶囊是浮层：滚动区铺满整页，首屏由内容 top 内边距让出，卡片可穿到胶囊下。
        Stack({ alignContent: Alignment.Top }) {
          Scroll(this.reviewScroller) {
            Column({ space: 16.3 }) {
              this.conclusionCard()
              this.planWeekCard()
              this.progressCard()
              this.muscleStatusCard()
              this.effortCard()
              this.weightGoalCard()
            }
            .width('100%')
            .padding({ left: 16.3, right: 16.3, top: REVIEW_HEADER_HEIGHT, bottom: 36.3 + DOCK_INSET })
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.None)
          .onScroll(() => {
            this.observeChromeScroll(this.reviewScroller.currentOffset().yOffset)
          })

          // 周/月透镜浮层：HitTestMode.Transparent 让手势穿透到滚动区，自身仍可点。
          // 向下浏览时淡出上移（弹簧），回到顶部恢复。透镜管辖 B/D 两张周期卡。
          Column() {
            Column() {
              this.segmentedControl()
            }
            .width('100%')
            .padding({ left: 16.3, right: 16.3, top: 8, bottom: 16.3 })
          }
          .width('100%')
          .hitTestBehavior(HitTestMode.Transparent)
          .opacity(this.chromeCollapsed ? 0 : 1)
          .translate({ y: this.chromeCollapsed ? -10 : 0 })
          .animation({ curve: MotionTokens.SPRING_UNFOLD })
        }
        .width('100%')
        .height('100%')
      }
      .width('100%')
      .height('100%')

      if (this.showGoalModal) {
        ReviewWeightGoalModal({
          inputText: this.goalInputText,
          errorText: this.goalError,
          shakeOffset: this.shakeOffset,
          unitLabel: weightUnitLabel(this.displayUnit),
          onInputChange: (value: string): void => {
            this.goalInputText = value
            if (this.goalError.length > 0) {
              this.goalError = ''
            }
          },
          onCancel: (): void => {
            this.closeGoalModal()
          },
          onSave: (): void => {
            this.saveGoal()
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ColorTokens.SURFACE_LEVEL_PAGE)
  }

  /** 周 / 月透镜：浮层胶囊、按内容宽，选中块由 SegmentedPill 弹簧滑移。 */
  @Builder
  private segmentedControl() {
    Row() {
      SegmentedPill({
        items: TIME_SCALE_ITEMS,
        selectedKey: this.timeScale,
        itemHeight: 44,
        itemPadH: 20,
        itemFontSize: 13,
        fillWidth: false,
        itemRadius: 999,
        trackRadius: 999,
        track: 'fill',
        // 胶囊是浮层、内容会从后面穿过：不透明底取页面同色，文字不叠。
        trackFillColor: ColorTokens.SURFACE_LEVEL_PAGE,
        inactiveColor: REVIEW_LABEL2,
        onSelect: (key: string) => {
          this.timeScale = key
        }
      })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private conclusionCard() {
    ReviewConclusionCard({
      conclusion: this.conclusionText(),
      sessionCount: this.currentStats().sessionCount,
      durationMinutes: this.currentStats().durationMinutes,
      volumeKgReps: this.currentStats().volumeKgReps,
      completionRate: this.currentStats().completionRate,
      hasCompletion: this.currentStats().hasCompletion
    })
  }

  // D 随透镜：周/月两份数据已同时备好，这里按 scale 选一份展示。
  private planSummary(): PlanWeekSummary {
    return this.timeScale === 'month' ? this.planMonth : this.planWeek
  }

  @Builder
  private planWeekCard() {
    ReviewPlanWeekCard({
      planName: this.currentPlanName,
      hasPlan: this.planSummary().hasPlan,
      isMonth: this.timeScale === 'month',
      cells: this.planSummary().cells
    })
  }

  @Builder
  private progressCard() {
    ReviewProgressCard({
      events: this.prEvents,
      totalVolumeKgReps: this.milestones.totalVolumeKgReps,
      totalSessions: this.milestones.totalSessions,
      totalReps: this.milestones.totalReps,
      hasReps: this.milestones.hasReps,
      displayUnit: this.displayUnit,
      hasHistory: this.hasHistory
    })
  }

  /** C 肌群状态：身体图按距上次天数着色 + 图例 + 点选详情 + 欠练 Top3。无三模式。 */
  @Builder
  private muscleStatusCard() {
    Column() {
      Row() {
        Text('肌群状态')
          .fontFamily('Noto Sans SC')
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(ColorTokens.TEXT_PRIMARY)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Bottom)

      ReviewMuscleMap({
        levels: this.muscleLevels(),
        fills: RECENCY_FILLS,
        legend: RECENCY_LEGEND,
        legendLabels: RECENCY_LEGEND_LABELS,
        selectedKey: this.selectedMuscleKey,
        revision: this.bodymapRevision,
        onSelectMuscle: (key: string): void => {
          this.selectedMuscleKey = key
        }
      })

      if (!this.muscleStatus.hasData) {
        Text('完成训练后显示肌群状态。')
          .fontFamily('Noto Sans SC')
          .fontSize(12.5)
          .lineHeight(18)
          .fontColor(ColorTokens.TEXT_SECONDARY)
          .width('100%')
          .margin({ top: 10 })
      } else {
        if (this.selectedMuscleKey !== '' && this.selectedPart() !== undefined) {
          ReviewMuscleDetailRow({
            label: this.selectedPartLabel(),
            daysSince: this.selectedDaysSince(),
            weightedSets4w: this.selectedWeightedSets()
          })
        }
        ReviewNeglectedTop3({
          groups: this.muscleStatus.groups
        })
      }
    }
    .width('100%')
    .padding(16.3)
    .backgroundColor(ColorTokens.SURFACE_LEVEL_CARD)
    .borderRadius(RadiusTokens.CARD_MD)
  }

  @Builder
  private effortCard() {
    ReviewEffortCard({
      mode: this.effortMode,
      levels: this.effortLevels,
      onSelectMode: (key: string): void => {
        this.effortMode = key
      }
    })
  }

  @Builder
  private weightGoalCard() {
    ReviewWeightGoalCard({
      goalLabel: this.goalWeight > 0 ?
        '目标 ' + this.goalWeightText() + ' ' + weightUnitLabel(this.displayUnit) : '设置目标',
      goalPressed: this.goalPressed,
      currentText: this.weightCardCurrentText(),
      deltaText: this.weightCardDeltaText(),
      points: this.weightChartPoints,
      lineY: this.goalLineY(),
      revision: this.weightChartRevision,
      onOpenGoal: (): void => {
        this.openGoalModal()
      },
      onPressChange: (pressed: boolean): void => {
        this.goalPressed = pressed
      }
    })
  }
}
