/** ReviewContent - 回顾 Tab 界面体（供 PencilAppShell 与独立注册页复用）。 */

import { MotionTokens } from '../../../common/styles/DesignTokens'
import ReviewDashboardService, { ReviewDashboardSummary } from '../../../shared/services/ReviewDashboardService'
import ReviewInsightsService, { ReviewWeeklyTrendItem } from '../../../shared/services/ReviewInsightsService'
import WorkoutSessionPersistenceBridgeService from '../../workout/services/WorkoutSessionPersistenceBridgeService'
import { WorkoutSession, WorkoutSet } from '../../../shared/models/TrainingModels'
import SettingsService, { AppSettings } from '../../../common/services/SettingsService'
import UserProfileService, { UserProfile, WeightUnit } from '../../../common/services/UserProfileService'
import { kgToDisplay, displayToKg, weightUnitLabel } from '../../../common/utils/WeightUtils'
import BodyRecordService from '../../../shared/services/BodyRecordService'
import TrainingPlanService, { UserPlan } from '../../../common/services/TrainingPlanService'
import PlanProgressService, { PlanProgressSummary } from '../../../shared/services/PlanProgressService'
import ContentRepository from '../../../shared/services/ContentRepository'
import { ExerciseContent } from '../../../shared/models/TrainingModels'
import PersonalRecordService, { ExercisePersonalRecordDetail } from '../../../shared/services/PersonalRecordService'
import { WeightRecord, BodyTrend } from '../../../shared/models/BodyModels'
import { resolveWeekStart, WeekStart } from '../../../common/utils/WeekUtils'
import { shakeField } from '../../../common/utils/FieldShake'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'
import TelemetryService from '../../../common/telemetry/TelemetryService'
import { SegmentedPill, SegmentedPillItem, createSegmentedPillItem } from '../../../components/SegmentedPill'
import {
  BALANCE_FILLS, FATIGUE_FILLS, STRENGTH_FILLS,
  BALANCE_LEGEND, FATIGUE_LEGEND, STRENGTH_LEGEND,
  REVIEW_LABEL2, REVIEW_LABEL3, REVIEW_MODAL_SURFACE
} from './review/ReviewChartPalette'
import { MM_MUSCLE_KEYS, MM_MUSCLE_LABELS, ReviewMuscleMap } from './review/ReviewMuscleMap'
import {
  ReviewMuscleDetailRow, ReviewMuscleRankingTeaser, ReviewMuscleRankingSheet
} from './review/ReviewMuscleRanking'
import {
  ReviewWeightGoalCard, ReviewWeightGoalModal, WeightChartPoint
} from './review/ReviewWeightGoalCard'
import { ReviewEffortCard } from './review/ReviewEffortCard'
import { ReviewOneRepMaxCard, OneRmRowItem } from './review/ReviewOneRepMaxCard'
import { DOCK_INSET } from '../../../common/utils/NavBarGeometry'

/**
 * 回顾页三个分段控件的项表。
 *
 * 模块级常量（不是 build 内新建数组）：`SegmentedPill` 会按 `items` 逐项测量宽度，
 * 每次 build 换一个新数组会让测量结果失效、滑块位置反复归零。
 */
const TIME_SCALE_ITEMS: SegmentedPillItem[] = [
  createSegmentedPillItem('week', '周'),
  createSegmentedPillItem('month', '月')
]
const MUSCLE_MODE_ITEMS: SegmentedPillItem[] = [
  createSegmentedPillItem('balance', '平衡'),
  createSegmentedPillItem('fatigue', '疲劳'),
  createSegmentedPillItem('strength', '力量')
]
const EFFORT_MODE_ITEMS: SegmentedPillItem[] = [
  createSegmentedPillItem('rir', 'RIR'),
  createSegmentedPillItem('rpe', 'RPE')
]

/**
 * 回顾页固定头部展开高：上 8 + 工具条 50（按钮 44 + 容器 padding 3×2）+ 下 16.3。
 *
 * **不含状态栏**——鸿蒙窗口非全屏，页面区已在状态栏之下。安卓 `ReviewScaffold` 用的是
 * `statusBarHeight + 8 + 50 + 16.3`（它 edge-to-edge），不要把这套公式搬过来。
 */
const REVIEW_HEADER_HEIGHT: number = 74.3
/**
 * 收起 / 展开的滚动阈值（vp），相对锚点计算，与回调频率无关。
 *
 * 收起 24 > 展开 12：留出迟滞区间，避免在阈值附近来回抖。数值不是从安卓照搬的
 * （安卓 `dy > 6` / `dy < -6` 是「每次 `snapshotFlow` 发射」的差值，鸿蒙回调粒度细得多，
 * 两端不可比），量级对齐的是安卓「一次上滑就进入浏览态、轻微回撤不打断」的手感。
 */
const REVIEW_CHROME_COLLAPSE: number = 24
const REVIEW_CHROME_EXPAND: number = 12
@Component
export struct ReviewContent {
  // Tab 常驻（visibility 切换，aboutToAppear 只跑一次）：壳在切到本 Tab 时 bump，
  // 触发重读，避免身体数据/训练会话更新后本页残留旧数据（模式同 PlanContent.reloadToken）。
  @Prop @Watch('onReloadTokenChanged') reloadToken: number = 0
  @State private timeScale: string = 'week'
  @State private summary: ReviewDashboardSummary = ReviewDashboardService.createEmptySummary()
  @State private trendItems: ReviewWeeklyTrendItem[] = []
  @State private monthBadge: string = ''
  @State private weekRangeText: string = ''
  /** 当前启用的计划名；空串 = 尚未启用计划。回顾此前完全不感知计划归属。 */
  @State private currentPlanName: string = ''
  /** 当前计划下的训练次数（按 `session.planId` 聚合）；无计划时为 0。 */
  @State private currentPlanSessionCount: number = 0
  @State private monthSessionCount: number = 0
  @State private monthDurationMinutes: number = 0
  // 数据一致性收口：周尺度概览（随 timeScale 切换，与月尺度并列）。
  @State private weekSessionCount: number = 0
  @State private weekDurationMinutes: number = 0
  @State private muscleMode: string = 'balance'
  /** 肌群排行抽屉（`bindSheet` 半模态）是否展开。 */
  @State private showMuscleSheet: boolean = false
  @State private effortMode: string = 'rir'
  @State private showGoalModal: boolean = false
  /** 体重目标（kg）；`0` = 用户从未设置（不画目标线，头部按钮显示「设置目标」）。 */
  @State private goalWeight: number = 0
  /** 目标弹窗输入框初值（显示单位下的文本）；空 = 未设置。 */
  @State private goalInputText: string = ''
  /** 目标体重越界时的错误提示（空 = 无错误）。 */
  @State private goalError: string = ''
  /** 目标输入越界时的横向抖动偏移。 */
  @State private shakeOffset: number = 0
  /** 展示单位（来自「设置 · 体重单位」）；体重基准值始终为 kg，仅输入与展示按单位换算。 */
  @State private displayUnit: WeightUnit = 'kg'
  /** 真实当前体重（kg）；undefined 表示尚无记录，体重卡渲染空态 `--`（不回落原型样例）。 */
  @State private bodyWeightKg: number | undefined = undefined
  /** 真实「较上月」差值（kg，近 30 天首尾之差）；仅在 [bodyWeightKg] 有值时参与展示。 */
  @State private bodyWeightDeltaKg: number = 0
  /** 1RM 行：有训练会话时由 [loadPersonalRecords] 覆盖；无会话时为空态（不再回落原型样例）。 */
  @State private oneRmRows: OneRmRowItem[] = []
  /** 努力程度序列（近 8 次已评价训练的整体 RPE）；空 = 无数据（柱区渲染空态）。 */
  @State private effortLevels: number[] = []
  /** 肌群训练量（18 部位，与 [MM_MUSCLE_KEYS] 同序）；空/全零 = 无数据。 */
  @State private muscleVolume: number[] = []
  /** 真实体重折线点（由 [BodyRecordService] 周趋势派生）；空 = 无记录（折线区渲染空态）。 */
  @State private weightChartPoints: WeightChartPoint[] = []
  /** 折线归一量程下界（kg）——目标线据此换算 y，与折线共用坐标系。 */
  @State private chartLoKg: number = 0
  /** 折线归一量程上界（kg）。 */
  @State private chartHiKg: number = 0
  @State private selectedMuscleKey: string = ''
  @State private goalPressed: boolean = false
  /**
   * 可收起头部是否收起（对齐安卓 `FtChromeState.collapsed`）。
   *
   * 只驱动本屏头部；底栏由壳层通过 [onChromeCollapsed] 同步——壳必须在切 Tab /
   * onPageShow 时复位，否则离开回顾页后底栏会一直藏着。
   */
  @State private chromeCollapsed: boolean = false
  /** 壳层回调：把收起态同步给 `PencilAppShell`（驱动底栏收起）。 */
  onChromeCollapsed?: (collapsed: boolean) => void

  private weekStartKey: WeekStart = 'monday'

  /**
   * 回顾页滚动控制器——滚动事件里用它的 `currentOffset()` 读**绝对**位移。
   *
   * **必须挂 `onScroll`，不能挂 `onDidScroll`**：`Scroll` 的官方文档在「事件」一节明确写
   * 「不支持滚动组件通用事件中的 onWillScroll、onDidScroll 事件」。挂上去既不报错也
   * 不触发（真机实测：滚动后头部与底栏都不收），属于静默失效，只看编译发现不了。
   */
  private reviewScroller: Scroller = new Scroller()
  /**
   * 收起判定的滚动锚点（vp）：展开态记录**最低点**，收起态记录**最高点**。
   *
   * 不用「相邻两次回调的差值」——鸿蒙 `onScroll` 的回调频率远高于 Compose 的
   * `snapshotFlow`，差值口径两端不可比，原因详见 [observeChromeScroll]。
   */
  private chromeAnchorY: number = 0
  private scrollBaselineReady: boolean = false

  /**
   * 两块画布的重绘信号（子组件 @Watch 监听）。
   *
   * Canvas 不走 `@State` 差量更新：`onReady` 只在挂载时跑一次，之后数据变化只重渲染卡面文字，
   * 画布仍停在上一次的旧图。拆分后绘制在子组件内，父每次装载完 bump 一次即可触发重绘。
   */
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
    this.initCalendarShell(now)
    const context = this.getUIContext().getHostContext()
    if (context === undefined) {
      this.applyEmptyState()
      this.redrawCanvases()
      return
    }
    try {
      const settings: AppSettings = await SettingsService.loadSettings(context)
      this.weekStartKey = settings.weekStart
      // 体重目标：`0` = 从未设置 → 目标线与「目标 N kg」按钮走空态。
      this.goalWeight = settings.weightGoalKg
      try {
        const profile: UserProfile = await UserProfileService.loadProfile(context)
        this.displayUnit = profile.weightUnit
      } catch (error) {
        // 读取失败保持 kg 基准显示
      }
      this.initCalendarShell(now)
      const sessions: WorkoutSession[] = await WorkoutSessionPersistenceBridgeService.loadPersistedSessions(context)
      if (sessions.length === 0) {
        this.summary = ReviewDashboardService.createEmptySummary()
      } else {
        this.summary = ReviewDashboardService.createSummary(sessions)
      }
      this.trendItems = ReviewInsightsService.createWeeklyTrendItems(sessions, now, settings.weekStart)
      this.computeMonthTotals(sessions, now)
      this.computeWeekTotals(sessions, now, settings.weekStart)
      // 真实数据接线：体重折线 / 努力程度 / 肌群热力 / 1RM 表（无数据时各渲染空态）。
      await this.loadBodyWeight(context, now)
      this.loadPersonalRecords(sessions)
      this.effortLevels = ReviewInsightsService.createEffortLevels(sessions, 8)
      this.muscleVolume = ReviewInsightsService.createMuscleVolume(
        sessions,
        (exerciseId: string) => this.primaryMusclesOf(exerciseId),
        8
      )
      await this.loadPlanAffiliation(context, sessions)
    } catch (error) {
      this.applyEmptyState()
    }
    this.redrawCanvases()
  }

  /**
   * 装载完成后显式重绘两块 Canvas。
   *
   * Canvas 不走 `@State` 差量更新：`onReady` 只在挂载时跑一次，之后 `weightChartPoints` /
   * `muscleVolume` 的 `@State` 变化只会让卡面文字重渲染，画布仍停在上一次装载的旧图——
   * 表现为「体重卡数字已经变了，曲线还是旧的」。故每次装载（含空态回落）后统一重绘。
   *
   * 画布未就绪时 `ctx.width/height` 为 0，两个绘制方法都会直接返回，提前调用无害。
   */
  private redrawCanvases(): void {
    this.weightChartRevision += 1
    this.bodymapRevision += 1
  }

  /** 读回体重记录：填充当前体重、「较上月」差值与折线点；无记录时保持空态。 */
  /**
   * 加载当前计划归属与本计划训练次数。
   *
   * 回顾此前完全不感知计划：会话里的 `planId` 一直存在但没人读。这里补上「这些训练
   * 属于哪个计划、该计划下练了几次」，与计划组详情用同一套 `PlanProgressService` 口径。
   * 读取失败保持空态（不显示计划行），不影响回顾其余内容。
   */
  private async loadPlanAffiliation(context: Context, sessions: WorkoutSession[]): Promise<void> {
    try {
      const current: UserPlan | null = await TrainingPlanService.getCurrentPlan(context)
      if (current === null) {
        this.currentPlanName = ''
        this.currentPlanSessionCount = 0
        return
      }
      this.currentPlanName = current.name
      // 会话里落的是 `UserPlan.id`（`user_plan_<时间戳>`）；预置 id 一并纳入匹配，
      // 否则按预置 id 聚合会全部落空。
      const ids: string[] = [current.id]
      const presetId: string = TrainingPlanService.getPresetIdForPlan(current)
      if (presetId.length > 0) {
        ids.push(presetId)
      }
      const progress: PlanProgressSummary =
        PlanProgressService.createSummaryForIds(sessions, presetId, ids)
      this.currentPlanSessionCount = progress.totalSessions
    } catch (error) {
      this.currentPlanName = ''
      this.currentPlanSessionCount = 0
    }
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

  /** 动作主肌群（经内容库解析）；未收录返回空数组。 */
  private primaryMusclesOf(exerciseId: string): string[] {
    const exercise: ExerciseContent | undefined = ContentRepository.getExerciseById(exerciseId)
    if (exercise === undefined) {
      return []
    }
    return exercise.primaryMuscleIds
  }

  /** 由训练会话派生 1RM 行（取前 4 项）；无会话时保持样例态。 */
  private loadPersonalRecords(sessions: WorkoutSession[]): void {
    if (sessions.length === 0) {
      return
    }
    const details: ExercisePersonalRecordDetail[] = PersonalRecordService.createRecordDetails(sessions)
    if (details.length === 0) {
      return
    }
    const rows: OneRmRowItem[] = []
    const limit: number = details.length < 4 ? details.length : 4
    for (let i = 0; i < limit; i++) {
      const detail: ExercisePersonalRecordDetail = details[i]
      rows.push({
        name: detail.exerciseName,
        source: detail.bestDateText,
        value: this.oneRmDisplayText(detail.bestOneRepMax.toString())
      })
    }
    this.oneRmRows = rows
  }

  private applyEmptyState(): void {
    this.summary = ReviewDashboardService.createEmptySummary()
    this.trendItems = []
    this.monthSessionCount = 0
    this.monthDurationMinutes = 0
  }

  private initCalendarShell(now: number): void {
    const date: Date = new Date(now)
    const month: number = date.getMonth()
    this.monthBadge = '本月 · ' + (month + 1).toString() + '月'
    this.weekRangeText = this.formatWeekRange(now, this.weekStartKey)
  }

  /**
   * 当前自然月的汇总：次数 / 总分钟。
   *
   * 原 `initCalendarData` 一个函数承担两件事——月历热力格（日等级、日摘要）与月份汇总。
   * 训练节奏卡删除后，热力格连同它的日摘要一起下线，只剩概览卡月视图的描述文案
   * （`weekDescText`）还需要这两个数，故拆出这一段保留。
   */
  private computeMonthTotals(sessions: WorkoutSession[], now: number): void {
    const date: Date = new Date(now)
    const year: number = date.getFullYear()
    const month: number = date.getMonth()
    let sessionCount: number = 0
    let durationSeconds: number = 0
    for (let index = 0; index < sessions.length; index++) {
      const sessionDate: Date = new Date(sessions[index].startedAt)
      if (sessionDate.getFullYear() !== year || sessionDate.getMonth() !== month) {
        continue
      }
      sessionCount++
      durationSeconds += sessions[index].durationSeconds
    }
    this.monthSessionCount = sessionCount
    this.monthDurationMinutes = Math.round(durationSeconds / 60)
  }

  /**
   * 数据一致性收口：周尺度概览（与月尺度并列）。概览卡「训练 / 时长」随 timeScale
   * 切换——week 取本周窗口、month 取本月窗口，不再显示全量累计。
   */
  private computeWeekTotals(sessions: WorkoutSession[], now: number, weekStart: WeekStart): void {
    const weekStartDate: Date = resolveWeekStart(new Date(now), weekStart)
    const weekStartTime: number = weekStartDate.getTime()
    const weekEndExclusive: number = weekStartTime + 7 * 86400000
    let sessionCount: number = 0
    let durationSeconds: number = 0
    for (let index = 0; index < sessions.length; index++) {
      const startedAt: number = sessions[index].startedAt
      if (startedAt < weekStartTime || startedAt >= weekEndExclusive) {
        continue
      }
      sessionCount++
      durationSeconds += sessions[index].durationSeconds
    }
    this.weekSessionCount = sessionCount
    this.weekDurationMinutes = Math.round(durationSeconds / 60)
  }

  private formatWeekRange(now: number, weekStart: WeekStart): string {
    const weekStartDate: Date = resolveWeekStart(new Date(now), weekStart)
    const weekEndDate: Date = new Date(
      weekStartDate.getFullYear(), weekStartDate.getMonth(), weekStartDate.getDate() + 6
    )
    const startText: string = (weekStartDate.getMonth() + 1).toString() + '月' +
      weekStartDate.getDate().toString() + '日'
    const endText: string = (weekEndDate.getMonth() + 1).toString() + '月' + weekEndDate.getDate().toString() + '日'
    return startText + '–' + endText
  }

  private weekText(): string {
    if (this.timeScale === 'month') {
      return this.monthBadge
    }
    return '本周 · ' + this.weekRangeText
  }

  private badgeText(): string {
    // 数据一致性收口（有意口径变化，非等价迁移）：徽标由「最近 2 次 vs 其余历史」
    // 改为「本周 vs 上周完成率环比」，与 Android badgeText（FtReviewModel.kt:619）
    // 同公式同数据源（createWeeklyTrendItems）。
    if (!this.summary.hasSessions) {
      return '待积累'
    }
    if (this.trendItems.length === 0 || this.trendItems[0].sessionCount === 0) {
      return '待积累'
    }
    if (this.trendItems.length < 2 || this.trendItems[1].sessionCount === 0) {
      return '首次回顾'
    }
    const delta: number = this.trendItems[0].completionRate - this.trendItems[1].completionRate
    if (delta > 0) {
      return '↑ +' + delta.toString() + '%'
    }
    if (delta < 0) {
      return '↓ -' + Math.abs(delta).toString() + '%'
    }
    return '— 持平'
  }

  private headlineText(): string {
    if (!this.summary.hasSessions) {
      return '完成一次训练，开始你的回顾。'
    }
    // 与 Android 同屏同文案（静态短句）：真源 strings_review.xml:46 / :49，
    // 消费点 ReviewScreen.kt:465 + FtReviewModel.kt:119（headlineRes）。
    // 旧口径（trendSummary.summaryText，最近 2 次对比）已随徽标收口下线，
    // 且 week 视图下与 descriptionText 同源同句（撞车），故标题位改为静态。
    if (this.timeScale === 'month') {
      return '本月节奏更稳定。'
    }
    return '状态不错，继续保持。'
  }

  private descriptionText(): string {
    if (!this.summary.hasSessions) {
      return '完成第一次训练后，这里会汇总训练次数、时长与体重变化。'
    }
    if (this.timeScale === 'month') {
      return '本月已完成 ' + this.monthSessionCount.toString() + ' 次训练，平均每周 ' +
        this.monthWeeklyAverage() + ' 次，累计训练 ' + this.monthDurationMinutes.toString() + ' 分钟。'
    }
    if (this.trendItems.length > 0) {
      return this.trendItems[0].summaryText
    }
    return '继续按计划训练，保持稳定节奏。'
  }

  private monthWeeklyAverage(): string {
    const date: Date = new Date()
    const dayOfMonth: number = date.getDate()
    const elapsedWeeks: number = Math.max(1, Math.ceil(dayOfMonth / 7))
    const average: number = Math.round((this.monthSessionCount / elapsedWeeks) * 10) / 10
    return average.toString()
  }

  private statValue(index: number): string {
    if (index === 0) {
      // 数据一致性收口：随周/月尺度切换（默认周），不再显示全量累计。
      if (this.timeScale === 'month') {
        return this.monthSessionCount.toString()
      }
      return this.weekSessionCount.toString()
    }
    if (index === 1) {
      if (this.timeScale === 'month') {
        return this.monthDurationMinutes.toString()
      }
      return this.weekDurationMinutes.toString()
    }
    if (!this.summary.hasSessions) {
      return '—'
    }
    // 第三格是「体重变化」：只有体重记录成立时才展示，否则空态（不再回落原型样例 -0.8 / -1.6）。
    if (this.bodyWeightKg === undefined) {
      return '—'
    }
    return this.weightDeltaValueText()
  }

  /**
   * 热力等级（18 部位，与 [MM_MUSCLE_KEYS] 同序）——由真实肌群训练量归一为 1–4 级。
   *
   * 三模式共用同一真实派生（当前数据源只有「按组数的肌群训练量」一项；三者的区分由
   * 配色与文案承载，见 [currentFills] / [muscleMeta] / [muscleNote]）。无训练数据时全 0
   * （UI 渲染空态）。
   */
  private currentLevels(): number[] {
    if (this.muscleVolume.length === 0) {
      return []
    }
    return ReviewInsightsService.createMuscleLevels(this.muscleVolume)
  }

  private currentFills(): string[] {
    if (this.muscleMode === 'fatigue') {
      return FATIGUE_FILLS
    }
    if (this.muscleMode === 'strength') {
      return STRENGTH_FILLS
    }
    return BALANCE_FILLS
  }

  private currentLegend(): string[] {
    if (this.muscleMode === 'fatigue') {
      return FATIGUE_LEGEND
    }
    if (this.muscleMode === 'strength') {
      return STRENGTH_LEGEND
    }
    return BALANCE_LEGEND
  }



  private muscleMeta(): string {
    if (this.muscleMode === 'fatigue') {
      return '当前恢复状态'
    }
    if (this.muscleMode === 'strength') {
      return '力量与最佳成绩'
    }
    return '近 8 次训练 · 训练量'
  }

  /**
   * 肌群结论文案——由真实最高/最低训练量部位拼装（经 [ReviewInsightsService.createMuscleSummary]）。
   *
   * 三模式共用同一份真实训练量结论；无数据时给空态文案。
   */
  private muscleNote(): string {
    if (this.muscleVolume.length === 0) {
      return '完成训练后，这里会显示肌群训练分布。'
    }
    return ReviewInsightsService.createMuscleSummary(this.muscleVolume, MM_MUSCLE_LABELS)
  }







  /** 原型样例 1RM（kg 基准字符串）→ 当前单位下的展示文本。 */
  private oneRmDisplayText(kgText: string): string {
    const kg: number = Number(kgText)
    if (Number.isNaN(kg)) {
      return kgText
    }
    const value: number = kgToDisplay(kg, this.displayUnit)
    return Math.round(value * 10) % 10 === 0 ? Math.round(value).toString() : value.toFixed(1)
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

  /** 体重变化数值（显示单位、带符号、不含单位标签）——回顾统计第三格使用。 */
  private weightDeltaValueText(): string {
    const value: number = Math.round(kgToDisplay(this.bodyWeightDeltaKg, this.displayUnit) * 10) / 10
    if (value > 0) {
      return '+' + value.toString()
    }
    return value.toString()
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










  private applyOpenStatsSegment(group: string, key: string): void {
    if (group === 'muscle') {
      this.muscleMode = key
      this.selectedMuscleKey = ''
      this.bodymapRevision += 1
    } else {
      this.effortMode = key
    }
  }

  /**
   * 肌群排行抽屉内容。`bindSheet` 的第二个参数要求 `CustomBuilder`（builder 函数），
   * 不能直接传子组件实例——必须经 `@Builder` 方法包一层。
   */
  @Builder
  private muscleRankingSheet() {
    ReviewMuscleRankingSheet({
      keys: this.muscleRankingKeys(),
      mode: this.muscleMode,
      levels: this.currentLevels(),
      volume: this.muscleVolume,
      meta: this.muscleMeta()
    })
  }

  build() {
    Stack() {
      Column() {
        // ── 固定头部（对齐安卓 `ReviewScaffold` 的 header） ─────────────────────
        // 胶囊是**浮层**，不是一条固定高度的头部带：滚动区铺满整页、从页面顶（页面区已在
        // 状态栏下）起算，首屏位置由内容自身的 top 内边距让出。滚动时这段内边距随内容滚走，
        // 卡片因此能穿到胶囊与状态栏下方——顶部不再有一块永远空着的死区。
        // 展开高 74.3 = 上 8 + 工具条 50（44 + 容器 padding 3×2）+ 下 16.3。
        Stack({ alignContent: Alignment.Top }) {
          Scroll(this.reviewScroller) {
            Column({ space: 16.3 }) {
              this.overviewCard()
              this.statsRow()
              this.muscleMapCard()
              this.weightGoalCard()
              this.effortCard()
              this.oneRmCard()
            }
            .width('100%')
            // 让开胶囊；随内容滚走，不占死区。底部 36.3 与安卓一致。
            .padding({ left: 16.3, right: 16.3, top: REVIEW_HEADER_HEIGHT, bottom: 36.3 + DOCK_INSET })
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.None)
          // `Scroll` 不支持 `onDidScroll`（见 reviewScroller 的注释），用 `onScroll`。
          .onScroll(() => {
            this.observeChromeScroll(this.reviewScroller.currentOffset().yOffset)
          })

          // 胶囊浮层：`HitTestMode.Transparent` 让手势穿透到下层滚动区，自身仍可点击。
          // 向下浏览时淡出上移，回到顶部恢复。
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
          .animation({ duration: MotionTokens.DURATION_OVERLAY, curve: MotionTokens.EASE_PANEL })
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
    .backgroundColor(PrototypeTokens.BG_INK)
    // 肌群排行抽屉：系统半模态（自带遮罩、拖拽把手与下拉关闭），不是自绘浮层——
    // 自绘只能盖住内容区、盖不到底栏，且手势冲突要自己调。
    // `isShow` 用单向绑定 + `onDisappear` 回写：本 SDK 的 ArkTS 编译器不认 `$` 双向语法
    // （实测报 `Cannot find name '$this'`），单向绑定同样能做到「下拉关闭后状态复位」。
    .bindSheet(this.showMuscleSheet, this.muscleRankingSheet(), {
      detents: [SheetSize.MEDIUM, SheetSize.LARGE],
      dragBar: true,
      showClose: false,
      preferType: SheetType.BOTTOM,
      backgroundColor: REVIEW_MODAL_SURFACE,
      onDisappear: () => {
        this.showMuscleSheet = false
      }
    })
  }

  /** 周 / 月：描边胶囊、无填充、按内容宽。选中块由 `SegmentedPill` 平移而来。 */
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
        // 胶囊是浮层、内容会从它后面穿过：必须有不透明底，否则滚过的卡片文字会与
        // 「周 / 月」叠在一起。底取页面同色 BG_INK——视觉上像挖空，但字不再互相压。
        trackFillColor: PrototypeTokens.BG_INK,
        inactiveColor: REVIEW_LABEL2,
        onSelect: (key: string) => {
          this.timeScale = key
        }
      })
    }
    .width('100%')
    // 与安卓对齐：固定在头部内、水平居中（原为滚动区内首项、靠左）。
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private overviewCard() {
    Column({ space: 12.7 }) {
      Row() {
        Text(this.weekText())
          .fontFamily('Noto Sans SC')
          .fontSize(12.7)
          .fontWeight(FontWeight.Medium)
          .fontColor(PrototypeTokens.WHITE_A70)
        Text(this.badgeText())
          .fontFamily('Inter')
          .fontSize(10.9)
          .lineHeight(10.9) // 与安卓对齐：显式行高
          .fontWeight(FontWeight.Medium)
          .fontColor(PrototypeTokens.ACCENT)
          .padding({ left: 9.1, right: 9.1, top: 5.4, bottom: 5.4 })
          .backgroundColor(PrototypeTokens.ACCENT_A10)
          .borderRadius(999)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Text(this.headlineText())
        .fontFamily('Noto Sans SC')
        .fontSize(20)
        .lineHeight(22) // 与安卓对齐：1.1 倍行高
        .letterSpacing(-0.2) // 与安卓对齐：-.01em × 20
        .fontWeight(FontWeight.Bold)
        .fontColor(PrototypeTokens.TEXT_HI)
        .width('100%')

      Text(this.descriptionText())
        .fontFamily('Noto Sans SC')
        .fontSize(11.8)
        .lineHeight(15.9)
        .fontColor(PrototypeTokens.WHITE_A48)
        .width('100%')

      // 计划归属：会话里的 planId 一直存在但此前无人读取，回顾因此看不到「练的是哪个计划」。
      if (this.currentPlanName.length > 0) {
        Row({ space: 6 }) {
          Image($rawfile('pencil-lucide-dumbbell.svg'))
            .width(13)
            .height(13)
            .fillColor(PrototypeTokens.ACCENT)
          Text('当前计划：' + this.currentPlanName +
            (this.currentPlanSessionCount > 0 ? ' · 已练 ' + this.currentPlanSessionCount.toString() + ' 次' : ''))
            .fontFamily('Noto Sans SC')
            .fontSize(11.8)
            .fontColor(PrototypeTokens.ACCENT)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 145.1 })
    .padding(16.3)
    // 卡面统一 Card Surface v1（与首页「本周节奏」卡一致）：底 3.1% 白 + 描边 10.2% 白。
    .backgroundColor(PrototypeTokens.WHITE_A03)
    .borderRadius(25.4)
    .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
  }

  @Builder
  private statsRow() {
    Row({ space: 9.1 }) {
      this.statCard('训练', '次', 0)
      this.statCard('时长', '分钟', 1)
      this.statCard('体重变化', weightUnitLabel(this.displayUnit), 2)
    }
    .width('100%')
    .height(73.5)
  }

  @Builder
  private statCard(label: string, unit: string, index: number) {
    Column({ space: 4.5 }) {
      Text(label)
        .fontFamily('Noto Sans SC')
        .fontSize(10.9)
        .fontColor(PrototypeTokens.WHITE_A48)
      Row({ space: 3.6 }) {
        Text(this.statValue(index))
          .fontFamily('Geist Mono')
          .fontSize(21.8)
          .lineHeight(21.8) // 与安卓对齐：显式行高
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
        Text(unit)
          .fontFamily('Noto Sans SC')
          .fontSize(10.9)
          .lineHeight(12.5) // 与安卓对齐：显式行高
          .fontColor(PrototypeTokens.ACCENT)
      }
    }
    .layoutWeight(1)
    .height(73.5)
    .padding(12.7)
    .backgroundColor(PrototypeTokens.WHITE_A03)
    .borderRadius(18.1)
    .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private muscleMapCard() {
    Column() {
      Row() {
        Text('肌肉地图')
          .fontFamily('Noto Sans SC')
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
        Text(this.muscleMeta())
          .fontFamily('Noto Sans SC')
          .fontSize(10.9)
          .fontColor(REVIEW_LABEL3)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Bottom)
      .margin({ bottom: 14 })

      SegmentedPill({
        items: MUSCLE_MODE_ITEMS,
        selectedKey: this.muscleMode,
        itemHeight: 36,
        fillWidth: true,
        itemRadius: 999,
        trackRadius: 999,
        track: 'fill',
        inactiveColor: REVIEW_LABEL2,
        onSelect: (key: string) => {
          this.applyOpenStatsSegment('muscle', key)
        }
      })

      ReviewMuscleMap({
        levels: this.currentLevels(),
        fills: this.currentFills(),
        legend: this.currentLegend(),
        selectedKey: this.selectedMuscleKey,
        revision: this.bodymapRevision,
        onSelectMuscle: (key: string): void => {
          this.selectedMuscleKey = key
        }
      })

      if (this.selectedMuscleKey !== '') {
        ReviewMuscleDetailRow({
          muscleKey: this.selectedMuscleKey,
          mode: this.muscleMode,
          levels: this.currentLevels(),
          volume: this.muscleVolume
        })
      }

      // 收起态入口：只在真有训练量时出现——「前三个」在空数据下无意义，卡底已有空态结论。
      if (this.muscleVolume.length > 0) {
        ReviewMuscleRankingTeaser({
          keys: this.muscleRankingKeys(),
          mode: this.muscleMode,
          levels: this.currentLevels(),
          volume: this.muscleVolume,
          onOpen: (): void => {
            this.showMuscleSheet = true
          }
        })
      }

      Text(this.muscleNote())
        .fontFamily('Noto Sans SC')
        .fontSize(12)
        .fontColor(REVIEW_LABEL3)
        .lineHeight(17.4) // 与安卓对齐：1.45 × 12px，写成绝对值才看得出目标行高
        .margin({ top: 10 })
        .width('100%')
    }
    .width('100%')
    .padding(16.3)
    .backgroundColor(PrototypeTokens.WHITE_A03)
    .borderRadius(25.4)
    .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
  }

  private muscleRankingKeys(): string[] {
    const order: number[] = ReviewInsightsService.createMuscleRanking(
      this.currentLevels(), this.muscleVolume, this.muscleMode
    )
    const keys: string[] = []
    for (let index = 0; index < order.length; index++) {
      keys.push(MM_MUSCLE_KEYS[order[index]])
    }
    return keys
  }

  @Builder
  private weightGoalCard() {
    ReviewWeightGoalCard({
      goalLabel: this.goalWeight > 0 ? '目标 ' + this.goalWeightText() + ' ' + weightUnitLabel(this.displayUnit) : '设置目标',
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

  @Builder
  private effortCard() {
    ReviewEffortCard({
      mode: this.effortMode,
      levels: this.effortLevels,
      onSelectMode: (key: string): void => {
        this.applyOpenStatsSegment('effort', key)
      }
    })
  }

  @Builder
  private oneRmCard() {
    ReviewOneRepMaxCard({
      rows: this.oneRmRows,
      displayUnit: this.displayUnit
    })
  }

}

