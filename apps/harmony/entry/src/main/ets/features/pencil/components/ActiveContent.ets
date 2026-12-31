/** ActiveContent - 训练中界面体（供 PencilActivePage 独立渲染）。 */
import { AppRoutes } from '../../../app/AppRoutes'
import { Context } from '@kit.AbilityKit'
import { display, window } from '@kit.ArkUI'
import { ColorTokens, FontTokens, MotionTokens } from '../../../common/styles/DesignTokens'
import { WorkoutSession } from '../../../shared/models/TrainingModels'
import WorkoutRepository from '../../../shared/services/WorkoutRepository'
import ExerciseGifCatalog from '../../../shared/services/ExerciseGifCatalog'
import ActiveWorkoutService, {
  ActiveWorkoutExercise,
  ActiveWorkoutSetEntry,
  ActiveWorkoutState
} from '../../../shared/services/ActiveWorkoutService'
import WorkoutDraftService, {
  hasWorkoutDraftProgress,
  WorkoutDraftSnapshot
} from '../../../common/services/WorkoutDraftService'
import {
  fromWorkoutDraft,
  toWorkoutDraft
} from '../../../shared/services/ActiveWorkoutDraftMapper'
import FirstWorkoutPlanService from '../../../shared/services/FirstWorkoutPlanService'
import TelemetryService, { telemetryNumberProp } from '../../../common/telemetry/TelemetryService'
import { WorkoutPreviewSummary } from '../../../shared/services/WorkoutPreviewService'
import SettingsService, { AppSettings } from '../../../common/services/SettingsService'
import UserProfileService, { UserProfile, WeightUnit } from '../../../common/services/UserProfileService'
import { kgToDisplay, displayToKg } from '../../../common/utils/WeightUtils'
import HapticFeedbackService from '../../../common/services/HapticFeedbackService'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'
import {
  ActiveExerciseRecordGroup,
  buildRecordGroupFor,
  findUnfinishedExerciseIndex
} from './ActiveSetRecordModel'
import { ActiveTimerBar } from './active/ActiveTimerBar'
import { ActiveExerciseCard } from './active/ActiveExerciseCard'
import { ActiveSetRecorder } from './active/ActiveSetRecorder'
import { ButtonPress, ButtonVariant } from '../../../common/styles/ButtonPress'

interface ActiveWorkoutRouteParams {
  preview: WorkoutPreviewSummary
}

interface InitialSetValues {
  weight: number
  reps: number
}

// 组记录按动作分组（见 ActiveSetRecordModel）：分组键是 plannedExerciseId，
// 且记录区只显示「当前动作」那一组——切到下一个动作后，上一动作的组不留在列表里。

// 进度胶囊段数不固定：段数 = 选中动作的计划组数（见 setIndexes / plannedTargetSets）——
// 长按提前结束只收缩 targetSets，计划组数不变，胶囊因此不会「合并」。
// 此前这里硬编码 6 段，结束判据也压在它上面，于是「做完一个动作的组」就被当成整场训练做完。

// 重量步进区间（kg 基准，来自原型 `data-min/max`）；显示时按当前单位换算。
const WEIGHT_MIN_KG: number = 20
const WEIGHT_MAX_KG: number = 200
// 目标次数解析不出时的兜底（原型输入框占位为「8–10」）。
const FALLBACK_REPS: number = 8
// 长按「完成」提前结束：按住多久算数、进度推进的步长（16ms ≈ 一帧）。
const HOLD_DURATION_MS: number = 1200
const HOLD_TICK_MS: number = 16
// 进度超过该比例即视为「已进入长按」：此后松开只取消，不算一次点击（≈180ms）。
// 不区分的话，按住 0.6s 后放弃松开会被当成单击，弹窗会意外弹出来（真机实测过）。
const HOLD_ENGAGE_PROGRESS: number = 0.15
// 本动作录满后的「完成态停留」：让满格胶囊 + dock 的「已完成」先被看见，再翻到下一个动作。
// 取 800 而不是 300（DURATION_MARKER）：300 是动画时长量级，读一个状态词需要更久；
// 也不取 1200（HOLD_DURATION_MS）：那是长按判定阈值，跟可读性无关。
// 这一段落在天然停顿点（该换器械了），不是被牺牲掉的连续记录节奏。
const ADVANCE_HOLD_MS: number = 800
interface CelebratePiece {
  id: string
  x: number
  y: number
  width: number
  height: number
  rot: number
  color: string
}

const CELEBRATE_PIECES: CelebratePiece[] = [
  { id: 'cp0', x: 120, y: 220, width: 8, height: 14, rot: 25, color: PrototypeTokens.ACCENT },
  { id: 'cp1', x: 268, y: 212, width: 8, height: 14, rot: -30, color: PrototypeTokens.ACCENT_SOFT },
  { id: 'cp2', x: 300, y: 330, width: 8, height: 14, rot: 15, color: PrototypeTokens.ACCENT_DEEP },
  { id: 'cp3', x: 86, y: 342, width: 8, height: 14, rot: -20, color: PrototypeTokens.TEXT_HI },
  { id: 'cp4', x: 148, y: 432, width: 8, height: 14, rot: 40, color: PrototypeTokens.ACCENT },
  { id: 'cp5', x: 248, y: 444, width: 8, height: 14, rot: -45, color: PrototypeTokens.ACCENT_SOFT },
  { id: 'cp6', x: 187, y: 168, width: 8, height: 14, rot: 12, color: PrototypeTokens.ACCENT_DEEP },
  { id: 'cp7', x: 78, y: 262, width: 8, height: 14, rot: -15, color: PrototypeTokens.TEXT_HI },
  { id: 'cp8', x: 296, y: 258, width: 8, height: 14, rot: 30, color: PrototypeTokens.ACCENT },
  { id: 'cp9', x: 122, y: 186, width: 8, height: 14, rot: -35, color: PrototypeTokens.ACCENT_SOFT },
  { id: 'cp10', x: 254, y: 190, width: 8, height: 14, rot: 20, color: PrototypeTokens.ACCENT_DEEP },
  { id: 'cp11', x: 202, y: 494, width: 8, height: 14, rot: -25, color: PrototypeTokens.TEXT_HI }
]
@Component
export struct ActiveContent {
  @State private completed: number = 0
  @State private weight: number = 0
  @State private reps: number = 0
  @State private exerciseName: string = ''
  @State private exerciseGifSource: string = ExerciseGifCatalog.resolveDemoSource('')
  /**
   * 当前动作是否用的是实拍风格素材（free-exercise-db 实拍照合成）。
   *
   * 两套素材的容器需求不同，故须区分：
   * - 线稿素材已把页底色烘进图里，与页面无缝，加圆角对它是视觉无感的（圆角外即页底色）；
   * - 实拍照是全彩矩形实景、无白底，必须靠圆角卡片收敛，否则在深色页上是一块亮矩形。
   * 演示容器恰为正方形（DEMO_MEDIA_SIZE 230），圆角直接落在 Image 上即可，无需包壳。
   */
  @State private exerciseUsesPhotoStyle: boolean = false
  @State private exerciseIndex: number = 1
  @State private exerciseTotal: number = 0
  @State private showModal: boolean = false
  /** 当前动作的组记录（0 或 1 个分组）：页面只显示正在练的动作，历史动作不进列表。 */
  @State private recordGroups: ActiveExerciseRecordGroup[] = []
  @State private celebrating: boolean = false
  @State private elapsedSeconds: number = 0
  @State private submitPressed: boolean = false
  @State private ctaFocused: boolean = false
  @State private livePulseLow: boolean = false
  /** 顶部动作切换条选中的动作下标（0 起）；初值 = 首个未录满动作。 */
  @State private selectedExerciseIndex: number = 0
  /**
   * 训练内容区（Scroll）实测高度（vp）。0 = 尚未量到。
   *
   * 用途：窄屏下把演示卡压到「卡底正好落在视口下沿」，让组记录整块留在折叠线以下，
   * 而不是被视口切掉半行——320×533vp 实测卡高 280 + 组行会把「第 1 组 · 正式组」截成半行，
   * 紧挨下方 dock 面板，读起来像叠在面板上（实为内容高于视口，非叠层）。
   */
  @State private scrollViewportH: number = 0
  /** 动作切换弹层开关（点顶栏动作名打开）。 */
  @State private showExercisePicker: boolean = false
  /** 名称滚动替换：0 → -28 旧名上滑淡出；28 → 0 新名升入。 */
  @State private nameShift: number = 0
  @State private nameOpacity: number = 1
  /** 演示卡 Y 轴翻转角（0 → 90 → -90 → 0，中段换内容）。 */
  @State private cardFlipAngle: number = 0
  /** 长按「完成」的进度 0..1 与按住态。 */
  @State private holdProgress: number = 0
  @State private holding: boolean = false
  private holdTimer: number = -1
  private holdTriggered: boolean = false
  /** 已越过「长按判定线」——松开时据此区分「点击」与「按住后放弃」。 */
  private holdEngaged: boolean = false
  /** 挂起的自动前进：-1 表示没有待执行的切换。 */
  private advanceTimer: number = -1
  /** 挂起切换的来源动作 id：回调时用它判断用户是否已手动切走。 */
  private advanceFromId: string = ''
  private celebrateTimer: number = -1
  /** 收起动效进行中：整页下滑淡出（280ms 面板曲线），动画完成才返回。 */
  @State private collapsing: boolean = false
  /** 收起下滑的目标位移（vp，= 屏高，整页滑出屏底）；aboutToAppear 里按设备屏高赋值。 */
  private collapseShift: number = 0
  /** 收起动画到点的返回定时器：aboutToDisappear 里清理，防系统返回抢先后叠退。 */
  private collapseTimer: number = -1
  private clockTimer: number = -1
  private pulseTimer: number = -1
  private finished: boolean = false
  /** 本次退出是否已落过草稿：chevron 与 aboutToDisappear 两处调用靠它幂等。 */
  private draftSavedOnExit: boolean = false
  private win: window.Window | null = null
  private keepScreenOnApplied: boolean = false
  private soundEnabled: boolean = true
  /** 进入训练时解析出的完整训练状态（含真实 planId / dayId / 各动作 exerciseId）。 */
  private activeState: ActiveWorkoutState = {
    hasWorkout: false,
    planId: '',
    dayId: '',
    title: '',
    totalTargetSets: 0,
    completedSets: 0,
    currentExerciseName: '',
    currentExerciseSetProgress: '0/0 正式组',
    exercises: []
  }
  /** 展示单位（来自「设置 · 体重单位」）；重量基准值始终为 kg，仅输入与展示按单位换算。 */
  @State private displayUnit: WeightUnit = 'kg'

  async aboutToAppear(): Promise<void> {
    await this.applyDisplayUnitPreference()
    // 入口分流：带预览参数 = 从预览开始新一场（旧草稿作废）；否则可能是首页「继续训练」。
    const fromPreview: boolean = this.applyPreviewState()
    if (fromPreview) {
      await this.clearStaleDraft()
    } else {
      const restored: boolean = await this.restoreDraftIfAny()
      if (!restored) {
        this.applyState(this.createEmptyActiveState(), 0)
      }
    }
    this.clockTimer = setInterval(() => {
      this.elapsedSeconds += 1
    }, 1000)
    this.pulseTimer = setInterval(() => {
      this.livePulseLow = !this.livePulseLow
    }, MotionTokens.DURATION_PULSE / 2)
    // 收起下滑位移 = 屏高（vp）：整页滑出屏底（取法同 common/utils/CanvasScale.ets）。
    this.collapseShift = this.getUIContext().px2vp(display.getDefaultDisplaySync().height)
    this.applyKeepScreenOnPreference()
    this.applySoundPreference()
  }

  aboutToDisappear(): void {
    if (this.clockTimer !== -1) {
      clearInterval(this.clockTimer)
      this.clockTimer = -1
    }
    if (this.pulseTimer !== -1) {
      clearInterval(this.pulseTimer)
      this.pulseTimer = -1
    }
    if (this.celebrateTimer !== -1) {
      clearTimeout(this.celebrateTimer)
      this.celebrateTimer = -1
    }
    if (this.collapseTimer !== -1) {
      clearTimeout(this.collapseTimer)
      this.collapseTimer = -1
    }
    if (this.holdTimer !== -1) {
      clearInterval(this.holdTimer)
      this.holdTimer = -1
    }
    this.cancelAdvance()
    this.releaseKeepScreenOn()
    // 系统返回键 / 被 pop 时的兜底：chevron 之外的退出路径也要留下草稿
    this.persistDraftOnExit()
  }

  /** 当前输入重量的展示值（显示单位下的整数）。 */
  private displayWeightValue(): number {
    return Math.round(kgToDisplay(this.weight, this.displayUnit))
  }

  /** 读取「设置 · 体重单位」；读取失败保持 kg。 */
  private async applyDisplayUnitPreference(): Promise<void> {
    const host: Context | undefined = this.getUIContext().getHostContext()
    if (host === undefined) {
      return
    }
    try {
      const profile: UserProfile = await UserProfileService.loadProfile(host)
      this.displayUnit = profile.weightUnit
    } catch (error) {
      // 读取失败保持 kg 基准显示
    }
  }

  /** 读取「训练中屏幕常亮」偏好并应用到当前窗口；失败不阻塞训练流。 */
  private async applyKeepScreenOnPreference(): Promise<void> {
    const host: Context | undefined = this.getUIContext().getHostContext()
    if (host === undefined) {
      return
    }
    try {
      const settings: AppSettings = await SettingsService.loadSettings(host)
      if (!settings.keepOn) {
        return
      }
      const win: window.Window = await window.getLastWindow(host)
      this.win = win
      await win.setWindowKeepScreenOn(true)
      this.keepScreenOnApplied = true
    } catch (error) {
      // 常亮设置失败不阻塞训练流
    }
  }

  /** 读取「声音与震动」开关（设置页门控）；读取失败保持默认开。 */
  private async applySoundPreference(): Promise<void> {
    const host: Context | undefined = this.getUIContext().getHostContext()
    if (host === undefined) {
      return
    }
    try {
      const settings: AppSettings = await SettingsService.loadSettings(host)
      this.soundEnabled = settings.sound
    } catch (error) {
      // 读取失败保持默认值
    }
  }

  /** 释放常亮并解除窗口引用。完成页以 pushUrl 压栈、本组件不销毁，finish() 需主动调用。 */
  private releaseKeepScreenOn(): void {
    if (this.keepScreenOnApplied && this.win !== null) {
      this.win.setWindowKeepScreenOn(false)
      this.keepScreenOnApplied = false
    }
    this.win = null
  }

  /**
   * 从路由参数建立新训练；返回是否拿到了可用预览。
   *
   * 拿不到（直接进入本页 / 参数异常）时**不写界面**——交给 restoreDraftIfAny 或空态兜底，
   * 否则先铺一遍空态再铺草稿，快照上会闪一次 0 组。
   */
  private applyPreviewState(): boolean {
    try {
      const params: ActiveWorkoutRouteParams = this.getUIContext().getRouter().getParams() as ActiveWorkoutRouteParams
      if (params.preview !== undefined) {
        const candidate: ActiveWorkoutState = ActiveWorkoutService.createState(params.preview)
        if (candidate.hasWorkout) {
          this.applyState(candidate, 0)
          return true
        }
      }
    } catch (e) {
      // 参数缺失或格式异常：交给草稿恢复 / 空态兜底
    }
    return false
  }

  /**
   * 把一份训练态铺到界面字段上。预览新建与草稿恢复共用同一段，
   * 避免两处各写一遍导致「恢复后的记录区口径」与「新建时」漂移。
   *
   * [elapsedSeconds] 只有草稿恢复时非 0（草稿存的是绝对起点，见 restoreDraftIfAny）。
   */
  private applyState(state: ActiveWorkoutState, elapsedSeconds: number): void {
    // 留存完整 state：保存会话时需回读真实 planId / dayId / 各动作 exerciseId
    //（此前的写死值 'active_plan' / 'active_day' / 'bench_press' 即源于此处丢失）。
    this.activeState = state
    this.exerciseName = state.currentExerciseName
    this.exerciseGifSource = ExerciseGifCatalog.resolveDemoSource(state.currentExerciseName)
    this.exerciseUsesPhotoStyle = ExerciseGifCatalog.usesPhotoStyle(state.currentExerciseName)
    this.exerciseTotal = state.exercises.length
    this.exerciseIndex = this.findCurrentExerciseIndex(state)
    this.completed = state.completedSets
    this.elapsedSeconds = elapsedSeconds
    // 顶部胶囊初值：首个未录满动作（= 改造前「当前动作」的同一口径）；全部录满时停在最后一个动作。
    const unfinished: number = findUnfinishedExerciseIndex(state.exercises)
    this.selectedExerciseIndex =
      unfinished >= 0 ? unfinished : Math.max(state.exercises.length - 1, 0)
    // 记录区只持有选中动作的分组；从预览新建的 state 通常还没有完成组，此处为空数组。
    this.recordGroups = this.selectedExerciseIndex < state.exercises.length
      ? buildRecordGroupFor(state.exercises, state.exercises[this.selectedExerciseIndex].plannedExerciseId)
      : []
    // 重量/次数必须有可落库的初值：组条目初建时是空文本（解析出 0），而
    // ActiveWorkoutService 只把 weight>0 && reps>0 的组判为已完成——沿用 0 时
    // 「完成本组」写不进进度，训练会卡在同一组反复覆盖。故回落到重量下限与目标次数。
    const initialValues: InitialSetValues = this.findInitialSetValues(state)
    this.weight = initialValues.weight > 0 ? initialValues.weight : WEIGHT_MIN_KG
    this.reps = initialValues.reps > 0 ? initialValues.reps : this.findTargetRepsValue(state)
  }

  /**
   * 草稿恢复：本页在没有预览参数时进入（首页「继续训练」），按上次退出的进度续练。
   * 返回是否恢复成功。
   */
  private async restoreDraftIfAny(): Promise<boolean> {
    const host: Context | undefined = this.getUIContext().getHostContext()
    if (host === undefined) {
      return false
    }
    const draft: WorkoutDraftSnapshot | null = await WorkoutDraftService.getDraft(host)
    if (draft === null || !hasWorkoutDraftProgress(draft)) {
      return false
    }
    const state: ActiveWorkoutState = fromWorkoutDraft(draft)
    if (!state.hasWorkout) {
      return false
    }
    // 时长接续：草稿存的是绝对起点，隔多久回来都算得准（此前 elapsedSeconds 只从 0 起）。
    const elapsed: number = Math.max(0, Math.floor((Date.now() - draft.startedAt) / 1000))
    this.applyState(state, elapsed)
    return true
  }

  /**
   * 落草稿。两个调用点共用：chevron 收起、aboutToDisappear 兜底（系统返回键）。
   *
   * 幂等（draftSavedOnExit）；整场做完（finished）与零完成组时不写——
   * 前者草稿已被 clearStaleDraft 清掉，后者避免首页留下「0/12 组」的空壳接续态。
   * fire-and-forget：preferences 失败不阻塞退出，Context 来自 UIAbility 不随组件销毁失效。
   */
  private persistDraftOnExit(): void {
    if (this.draftSavedOnExit || this.finished) {
      return
    }
    const host: Context | undefined = this.getUIContext().getHostContext()
    if (host === undefined) {
      return
    }
    if (ActiveWorkoutService.countCompletedSets(this.activeState.exercises) <= 0) {
      return
    }
    this.draftSavedOnExit = true
    const now: number = Date.now()
    const startedAt: number = now - this.elapsedSeconds * 1000
    // 第三参数（dayLabel 槽位）传入 dayId：草稿结构没有独立的 dayId 字段，
    // 借用该槽位保持往返无损，fromWorkoutDraft 再取回为 dayId。
    const snapshot: WorkoutDraftSnapshot = toWorkoutDraft(
      this.activeState,
      this.activeState.title,
      this.activeState.dayId,
      startedAt,
      now
    )
    WorkoutDraftService.saveDraft(host, snapshot)
    // D5：**首次落草稿且有进度**才是首练计划的启用时点（不是进训练页时）。
    // 本函数前面的 `countCompletedSets <= 0` 守卫已经挡掉了「点开看一眼、一组未录」，
    // 服务层再用 hasWorkoutDraftProgress 判一次，两层都不得凭空产生计划。
    // 只落草稿不阻塞退出：enableOnDraftPersist 内部降级为空操作。
    FirstWorkoutPlanService.enableOnDraftPersist(host, snapshot)
  }

  /** 清掉上一场残留的草稿（新一场开始 / 整场完成时调用）。 */
  private async clearStaleDraft(): Promise<void> {
    const host: Context | undefined = this.getUIContext().getHostContext()
    if (host === undefined) {
      return
    }
    await WorkoutDraftService.clearDraft(host)
  }

  private createEmptyActiveState(): ActiveWorkoutState {
    const exercises: ActiveWorkoutExercise[] = []
    const state: ActiveWorkoutState = {
      hasWorkout: false,
      planId: '',
      dayId: '',
      title: '',
      totalTargetSets: 0,
      completedSets: 0,
      currentExerciseName: '',
      currentExerciseSetProgress: '0/0 正式组',
      exercises: exercises
    }
    return state
  }

  private findInitialSetValues(state: ActiveWorkoutState): InitialSetValues {
    const values: InitialSetValues = { weight: 0, reps: 0 }
    if (state.exercises.length === 0) {
      return values
    }
    const firstExercise: ActiveWorkoutExercise = state.exercises[0]
    if (firstExercise.sets.length === 0) {
      return values
    }
    const firstSet: ActiveWorkoutSetEntry = firstExercise.sets[0]
    values.weight = this.parsePositiveNumber(firstSet.weightText)
    values.reps = this.parsePositiveNumber(firstSet.repsText)
    return values
  }

  /**
   * 从首个动作的目标次数文本（「8–10」「10 次」等）里取首个数字；取不到回退 [FALLBACK_REPS]。
   *
   * 只作为输入框的初值——组条目自身是空文本，直接解析永远得到 0，而重量/次数为 0
   * 的组不会计入进度（见 ActiveWorkoutService.createSetEntry 的 isComplete 判据）。
   */
  private findTargetRepsValue(state: ActiveWorkoutState): number {
    if (state.exercises.length === 0) {
      return FALLBACK_REPS
    }
    const text: string = state.exercises[0].targetReps
    let digits: string = ''
    for (let index = 0; index < text.length; index++) {
      const char: string = text.charAt(index)
      if (char >= '0' && char <= '9') {
        digits += char
      } else if (digits.length > 0) {
        break
      }
    }
    if (digits.length === 0) {
      return FALLBACK_REPS
    }
    const parsed: number = Number(digits)
    if (Number.isNaN(parsed) || parsed <= 0) {
      return FALLBACK_REPS
    }
    return parsed
  }

  private parsePositiveNumber(text: string): number {
    if (text.length === 0) {
      return 0
    }
    const value: number = Number(text)
    if (Number.isNaN(value) || value < 0) {
      return 0
    }
    return value
  }

  private currentExerciseLabel(): string {
    if (this.exerciseName.length === 0) {
      return '未设置动作'
    }
    return this.exerciseName
  }

  /** 当前进行中的动作序号（1 起）；全部完成时取最后一个。 */
  private findCurrentExerciseIndex(state: ActiveWorkoutState): number {
    for (let index = 0; index < state.exercises.length; index++) {
      const exercise: ActiveWorkoutExercise = state.exercises[index]
      if (exercise.completedSets < exercise.targetSets) {
        return index + 1
      }
    }
    if (state.exercises.length === 0) {
      return 1
    }
    return state.exercises.length
  }

  /** 角标「当前动作 / 动作总数」；无训练数据时返回空串（不再回落原型示例值）。 */
  private exerciseBadgeText(): string {
    if (this.exerciseTotal <= 0) {
      return ''
    }
    return this.exerciseIndex.toString() + ' / ' + this.exerciseTotal.toString()
  }

  private finish(): void {
    this.releaseKeepScreenOn()
    this.getUIContext().getRouter().pushUrl({ url: AppRoutes.WORKOUT_COMPLETE })
  }

  private openModal(): void {
    // 判据是「选中动作还有空组」，不是全局组数——切到已录满的动作时不该开弹窗
    if (this.selectedCanRecord()) {
      this.getUIContext().animateTo({ duration: MotionTokens.DURATION_OVERLAY, curve: MotionTokens.EASE_MOTION }, () => {
        this.showModal = true
      })
    }
  }

  private closeModal(): void {
    this.showModal = false
  }

  private changeWeight(delta: number): void {
    // 步进在「显示单位」下进行（lbs 时每次 ±1 lbs），再换算回 kg 单一真源。
    const displayValue: number = kgToDisplay(this.weight, this.displayUnit)
    const minDisplay: number = Math.round(kgToDisplay(WEIGHT_MIN_KG, this.displayUnit))
    const maxDisplay: number = Math.round(kgToDisplay(WEIGHT_MAX_KG, this.displayUnit))
    const nextDisplay: number = Math.max(minDisplay, Math.min(maxDisplay, Math.round(displayValue) + delta))
    this.weight = displayToKg(nextDisplay, this.displayUnit)
  }

  private changeReps(delta: number): void {
    this.reps = Math.max(1, Math.min(15, this.reps + delta))
  }

  private completeSet(): void {
    if (this.finished) {
      return
    }
    const target: ActiveWorkoutExercise | undefined = this.selectedExercise()
    // 目标动作由「顶部胶囊选中的动作」决定，不再由 state 推导：
    // 沿用 recordSet（首个未录满动作）会让用户看着动作 3 却记到动作 1，且无任何可见报错。
    if (target === undefined || !this.selectedCanRecord()) {
      return
    }
    const nextState: ActiveWorkoutState = ActiveWorkoutService.recordSetFor(
      this.activeState,
      target.plannedExerciseId,
      this.weight.toString(),
      this.reps.toString()
    )
    if (nextState === this.activeState) {
      // 目标动作没有空组：服务原样返回，不落任何写
      return
    }
    this.activeState = nextState
    // 选中的动作刚录满 → 排一次自动前进（保持「做完自动切下一个」的既有体感）；
    // 用户跳着补录时不会被拽走。
    //
    // 这里不再直接改 selectedExerciseIndex：改完之后 applyCurrentExercise 立刻把展示换成新动作，
    // 而 selectedIsFull()、dock 的「已完成」、胶囊满格全都以 index 为准——
    // 在同一个同步块里改掉 index，这套完成态连一帧都渲染不出来（真机上就是「瞬间归零」）。
    if (target.completedSets + 1 >= target.targetSets) {
      const nextIndex: number = findUnfinishedExerciseIndex(nextState.exercises)
      if (nextIndex >= 0) {
        this.scheduleAdvance(target.plannedExerciseId, nextIndex)
      }
    }
    this.applyCurrentExercise(nextState)
    if (this.selectedExerciseIndex < nextState.exercises.length) {
      const selected: ActiveWorkoutExercise = nextState.exercises[this.selectedExerciseIndex]
      // 记录从刚更新的 activeState 派生（与落库同源），且只取选中动作：
      // 设备实测确认过增量维护 UI 状态会吞组，派生方案让展示与落库永远同源。
      this.recordGroups = buildRecordGroupFor(nextState.exercises, selected.plannedExerciseId)
    } else {
      this.recordGroups = []
    }
    this.getUIContext().animateTo({ duration: MotionTokens.DURATION_MARKER, curve: MotionTokens.EASE_MOTION }, () => {
      this.completed = nextState.completedSets
    })
    this.showModal = false
    if (this.soundEnabled) {
      HapticFeedbackService.confirm()
    }
    // 收尾判据改为「没有下一个未录满动作」，不再比较全局组号与总组数：
    // 跳着做时 completed 可能先追平，但那只是跳过的动作还没做。
    if (ActiveWorkoutService.nextExercise(nextState) === undefined) {
      // 庆祝只在里程碑出现。此前每组都置 celebrating=true 并铺 1.4s 全屏遮罩：
      // 一次训练放 N 次焰火，情绪价值被稀释，还会打断连续记录的输入节奏。
      this.celebrating = true
      this.finished = true
      this.saveCompletedSession()
      this.celebrateTimer = setTimeout(() => {
        this.celebrating = false
        this.celebrateTimer = -1
        this.finish()
      }, 900)
    }
  }

  /** 把选中动作同步到展示态（名称 / 演示素材 / 角标序号）。 */
  private applyCurrentExercise(state: ActiveWorkoutState): void {
    if (this.selectedExerciseIndex < 0 || this.selectedExerciseIndex >= state.exercises.length) {
      this.exerciseIndex = 1
      return
    }
    const exercise: ActiveWorkoutExercise = state.exercises[this.selectedExerciseIndex]
    this.exerciseName = exercise.name
    this.exerciseGifSource = ExerciseGifCatalog.resolveDemoSource(exercise.name)
    this.exerciseUsesPhotoStyle = ExerciseGifCatalog.usesPhotoStyle(exercise.name)
    this.exerciseIndex = this.selectedExerciseIndex + 1
  }

  /**
   * 保存本次训练会话。
   *
   * 走 [ActiveWorkoutService.createCompletedSession] 构建——planId / dayId 取自进入训练时解析的
   * 真实计划上下文，动作 id 取自各动作的真实 exerciseId（此前写死 'active_plan'/'active_day'/
   * 'bench_press'，会让回顾与 PR 统计失去真实归属）。
   *
   * 用户的组记录（weight / reps）写回 state 对应动作的组条目后再构建，保证落库的组数据是实测值。
   */
  private saveCompletedSession(): void {
    const endedAt: number = Date.now()
    const startedAt: number = endedAt - this.elapsedSeconds * 1000
    // 每组已在 completeSet 里实时写入 activeState（经 recordSet），此处不再按界面记录回填：
    // 旧实现按扁平顺序摊到所有动作，动作边界一变就会把组记到错误的动作/组上。
    const session: WorkoutSession = ActiveWorkoutService.createCompletedSession(
      'session_' + endedAt.toString(),
      this.activeState,
      startedAt,
      endedAt,
      ActiveWorkoutService.countCompletedSets(this.activeState.exercises)
    )
    WorkoutRepository.saveSession(session)
    // 草稿使命结束：整场已完成，首页不该再出现「继续训练」
    this.clearStaleDraft()
    // `workout_completed.exercise_count`：本次**真的练到**（有完成组）的动作数。
    // 用完成组判定而不是 exercises.length：中途长按结束会把某些动作的组压到 0，
    // 把它们算进去会让漏斗口径比实际训练量虚高。
    // 数值必须走 telemetryNumberProp —— 契约里是 integer，服务端按 jsonb_typeof 校验，
    // 发成字符串会被硬拒 400。0 不报（服务端下限是 1，且本函数只在有完成组时才会被调用）。
    let trainedExercises: number = 0
    for (let index = 0; index < this.activeState.exercises.length; index++) {
      if (this.activeState.exercises[index].completedSets > 0) {
        trainedExercises += 1
      }
    }
    if (trainedExercises > 0) {
      TelemetryService.report('workout_completed', [telemetryNumberProp('exercise_count', trainedExercises)])
    }
    // D5 的**第二个启用时点**：整场完成。「从头练完、直接进完成页」不落草稿，只靠落草稿
    // 就永远启用不了首练计划——那类用户的完成度最高，不能被当成没练。
    // 与落草稿共用 `enableOnTrigger`（非首练来源 / 已有计划 / 已有目标 / 无证据 → 不启用）。
    const host: Context | undefined = this.getUIContext().getHostContext()
    if (host !== undefined) {
      FirstWorkoutPlanService.enableOnWorkoutFinish(
        host, this.activeState.title, this.activeState.planId)
    }
  }

  /** 当前选中的动作；下标越界或无训练数据时返回 undefined。 */
  private selectedExercise(): ActiveWorkoutExercise | undefined {
    const exercises: ActiveWorkoutExercise[] = this.activeState.exercises
    if (this.selectedExerciseIndex < 0 || this.selectedExerciseIndex >= exercises.length) {
      return undefined
    }
    return exercises[this.selectedExerciseIndex]
  }

  /** 选中动作还能不能记一组（有未填的空组）。 */
  private selectedCanRecord(): boolean {
    const exercise: ActiveWorkoutExercise | undefined = this.selectedExercise()
    if (exercise === undefined) {
      return false
    }
    return exercise.completedSets < exercise.targetSets
  }

  /** 选中动作是否已录满（按钮置灰与弹窗关闭的判据）。 */
  private selectedIsFull(): boolean {
    return !this.selectedCanRecord()
  }

  /**
   * 选中动作是否被「长按提前结束」：计划组数大于收缩后的目标组数。
   *
   * 收缩后 completedSets >= targetSets 对「真的练满」与「放弃剩余组」同时成立，
   * 光看这两个数会把结束读成完成；plannedTargetSets 是唯一还留着差值的字段。
   */
  private selectedEndedEarly(): boolean {
    const exercise: ActiveWorkoutExercise | undefined = this.selectedExercise()
    return exercise !== undefined && exercise.plannedTargetSets > exercise.targetSets
  }

  /** 真·练满：计划组全部完成，不是提前结束。完成态文案只认这一条。 */
  private selectedCompletedFully(): boolean {
    return this.selectedIsFull() && !this.selectedEndedEarly()
  }

  /**
   * 选中动作的计划组数（caption 报总数、胶囊铺格都用它）。
   *
   * 不能用 targetSets：提前结束时它被收缩到 completedSets，照它报数会得出「共 1 组」。
   */
  private exerciseTargetSets(): number {
    const exercise: ActiveWorkoutExercise | undefined = this.selectedExercise()
    return exercise === undefined ? 0 : exercise.plannedTargetSets
  }

  /** 选中动作实际完成的组数（结束态文案的分子）。 */
  private completedSetsOfSelected(): number {
    const exercise: ActiveWorkoutExercise | undefined = this.selectedExercise()
    return exercise === undefined ? 0 : exercise.completedSets
  }

  /** 当前动作的组索引（0..plannedTargetSets-1）；提前结束不收缩，胶囊不再合并。 */
  private setIndexes(): number[] {
    const indexes: number[] = []
    const exercise: ActiveWorkoutExercise | undefined = this.selectedExercise()
    // 用 plannedTargetSets 而不是 targetSets：提前结束时 targetSets 已收缩到 completedSets，
    // 照它生成索引会让胶囊数量骤减、剩下的格子等分拉宽，读起来像「几格合并成了一根」。
    const total: number = exercise === undefined ? 0 : exercise.plannedTargetSets
    for (let index = 0; index < total; index++) {
      indexes.push(index)
    }
    return indexes
  }

  /**
   * 演示卡高度：默认 280（原型加高版），窄屏按视口压缩。
   *
   * 留 40 给上下 padding（16 + 24），保证卡底不越过折叠线；下限 180 保住图片可读性。
   * 不压组记录的原因：组记录是训练时的操作对象，宁可让它整块在折叠线以下被滚出来，
   * 也不要把一行字切一半。
   */
  private demoCardHeight(): number {
    if (this.scrollViewportH <= 0) {
      return 280
    }
    const available: number = this.scrollViewportH - 40
    if (available >= 280) {
      return 280
    }
    return Math.max(180, available)
  }

  /** 该组是否已完成（实心态）。 */
  private isSetDone(index: number): boolean {
    const exercise: ActiveWorkoutExercise | undefined = this.selectedExercise()
    if (exercise === undefined) {
      return false
    }
    // 长按提前结束后整行原地切完成态：胶囊保持计划组数、全部填充。
    // 长按的语义是「这个动作到此为止」，不是逐格记账——留灰格会让整行读成「没做完」，
    // 而实际诉求是「原地切换为完成态，不要消失」。
    if (this.selectedEndedEarly()) {
      return index < exercise.plannedTargetSets
    }
    return index < exercise.completedSets
  }

  /** 该组是否是「正在做的那一组」（实线描边 + 呼吸）；提前结束后不再有「正在做」。 */
  private isSetCurrent(index: number): boolean {
    const exercise: ActiveWorkoutExercise | undefined = this.selectedExercise()
    return exercise !== undefined && !this.selectedEndedEarly() &&
      index === exercise.completedSets && index < exercise.targetSets
  }

  /**
   * 组胶囊的三态序列：2 = 已完成、1 = 当前组、0 = 未做；长度 = 计划组数。
   *
   * 判定口径与原先把胶囊就地渲染时完全一致（isSetDone / isSetCurrent）：提前结束后整行切完成态，
   * 「当前组」只在未结束且未录满时存在。子组件只拿结果做形态，不重复这套判定。
   */
  private pillStates(): number[] {
    const indexes: number[] = this.setIndexes()
    const states: number[] = []
    for (let index: number = 0; index < indexes.length; index++) {
      const setIndex: number = indexes[index]
      if (this.isSetDone(setIndex)) {
        states.push(2)
      } else if (this.isSetCurrent(setIndex)) {
        states.push(1)
      } else {
        states.push(0)
      }
    }
    return states
  }

  /** 弹层用的动作名序列：索引即动作下标，选中态与切换后的回调都按它对齐。 */
  private exerciseNames(): string[] {
    const names: string[] = []
    for (let index: number = 0; index < this.activeState.exercises.length; index++) {
      names.push(this.activeState.exercises[index].name)
    }
    return names
  }

  /**
   * 选中某个动作：关闭弹层 → 旧名上滑淡出 + 卡片转到 90° → 换内容 → 名称升入 + 卡片转回。
   *
   * 中段的 setTimeout 是切换点：卡片此时正好侧对屏幕，换素材不露馅。
   */
  /**
   * 挂起一次自动前进：停留期满、且用户没有手动切走时，才走 chooseExercise。
   *
   * 用 plannedExerciseId 而不是 index 标识来源：提前结束会收缩 targetSets，
   * index 的可比性不如这条动作的稳定身份。
   */
  private scheduleAdvance(fromId: string, targetIndex: number): void {
    this.cancelAdvance()
    this.advanceFromId = fromId
    this.advanceTimer = setTimeout(() => {
      this.advanceTimer = -1
      const source: string = this.advanceFromId
      this.advanceFromId = ''
      const current: ActiveWorkoutExercise | undefined = this.selectedExercise()
      // 这段时间里用户自己切走了 → 尊重用户选择，不把他拽回自动前进的目标
      if (current === undefined || current.plannedExerciseId !== source) {
        return
      }
      this.chooseExercise(targetIndex)
    }, ADVANCE_HOLD_MS)
  }

  /** 取消挂起的自动前进（手动切换、离开页面、再次录满时都要先取消）。 */
  private cancelAdvance(): void {
    if (this.advanceTimer !== -1) {
      clearTimeout(this.advanceTimer)
      this.advanceTimer = -1
    }
    this.advanceFromId = ''
  }

  private chooseExercise(index: number): void {
    this.showExercisePicker = false
    // 手动切换优先于任何挂起的自动前进（含用户点开菜单又选回当前动作）
    this.cancelAdvance()
    if (index === this.selectedExerciseIndex) {
      return
    }
    this.getUIContext().animateTo({ duration: 120, curve: MotionTokens.EASE_MOTION }, () => {
      this.nameShift = -28
      this.nameOpacity = 0
      this.cardFlipAngle = 90
    })
    setTimeout(() => {
      this.selectExercise(index)
      this.nameShift = 28
      this.cardFlipAngle = -90
      this.getUIContext().animateTo({ duration: 160, curve: MotionTokens.EASE_MOTION }, () => {
        this.nameShift = 0
        this.nameOpacity = 1
        this.cardFlipAngle = 0
      })
    }, 120)
  }

  // --- 长按「完成」：提前结束当前动作 ---------------------------------------

  private startHold(): void {
    if (this.selectedIsFull()) {
      return
    }
    this.holding = true
    this.holdTriggered = false
    this.holdEngaged = false
    this.holdProgress = 0
    this.stopHoldTimer()
    this.holdTimer = setInterval(() => {
      this.holdProgress += HOLD_TICK_MS / HOLD_DURATION_MS
      if (this.holdProgress >= HOLD_ENGAGE_PROGRESS) {
        this.holdEngaged = true
      }
      if (this.holdProgress >= 1) {
        this.holdProgress = 1
        this.holdTriggered = true
        this.stopHoldTimer()
        this.endCurrentExercise()
      }
    }, HOLD_TICK_MS)
  }

  /** 中途松开：停表 + 复位（回落由渲染处的 animation 补出来）。 */
  private cancelHold(): void {
    this.stopHoldTimer()
    this.holding = false
    this.holdProgress = 0
  }

  private stopHoldTimer(): void {
    if (this.holdTimer !== -1) {
      clearInterval(this.holdTimer)
      this.holdTimer = -1
    }
  }

  /**
   * 提前结束当前动作：收缩到已完成的组数，然后自动前进到下一个未录满动作。
   *
   * 收尾判据与「完成本组」共用 nextExercise——最后一个动作也被结束时直接进庆祝/完成页。
   */
  private endCurrentExercise(): void {
    const target: ActiveWorkoutExercise | undefined = this.selectedExercise()
    if (target === undefined) {
      return
    }
    const nextState: ActiveWorkoutState =
      ActiveWorkoutService.endExercise(this.activeState, target.plannedExerciseId)
    this.holding = false
    this.holdProgress = 0
    if (nextState === this.activeState) {
      return
    }
    this.activeState = nextState
    const nextIndex: number = findUnfinishedExerciseIndex(nextState.exercises)
    // 先让本动作的胶囊原地切完成态并停留，再翻到下一个动作。
    // 立即改 selectedExerciseIndex 会让完成态一帧都渲染不出来（与「完成本组」同一处理）。
    if (nextIndex >= 0) {
      this.scheduleAdvance(target.plannedExerciseId, nextIndex)
    }
    this.applyCurrentExercise(nextState)
    this.completed = nextState.completedSets
    const selected: ActiveWorkoutExercise | undefined = this.selectedExercise()
    this.recordGroups = selected === undefined
      ? []
      : buildRecordGroupFor(nextState.exercises, selected.plannedExerciseId)
    if (this.soundEnabled) {
      HapticFeedbackService.confirm()
    }
    if (ActiveWorkoutService.nextExercise(nextState) === undefined) {
      this.celebrating = true
      this.finished = true
      this.saveCompletedSession()
      this.celebrateTimer = setTimeout(() => {
        this.celebrating = false
        this.celebrateTimer = -1
        this.finish()
      }, 900)
    }
  }

  /** 动作内组号（1 起，录满停在 targetSets）——替换原来的全场组号。 */
  private selectedSetNumber(): number {
    const exercise: ActiveWorkoutExercise | undefined = this.selectedExercise()
    if (exercise === undefined) {
      return 1
    }
    const next: number = exercise.completedSets + 1
    return next > exercise.targetSets ? exercise.targetSets : next
  }

  /** 切到指定动作：名称、演示素材、角标、记录区、输入初值一起跟随。 */
  private selectExercise(index: number): void {
    if (index === this.selectedExerciseIndex) {
      return
    }
    if (index < 0 || index >= this.activeState.exercises.length) {
      return
    }
    this.selectedExerciseIndex = index
    const exercise: ActiveWorkoutExercise = this.activeState.exercises[index]
    this.exerciseName = exercise.name
    this.exerciseGifSource = ExerciseGifCatalog.resolveDemoSource(exercise.name)
    this.exerciseUsesPhotoStyle = ExerciseGifCatalog.usesPhotoStyle(exercise.name)
    this.exerciseIndex = index + 1
    this.recordGroups = buildRecordGroupFor(this.activeState.exercises, exercise.plannedExerciseId)
    this.applyExerciseInputDefaults(exercise)
  }

  /** 输入初值跟随选中动作：取该动作最后一个已完成组；没有则保持当前输入。 */
  private applyExerciseInputDefaults(exercise: ActiveWorkoutExercise): void {
    for (let index = exercise.sets.length - 1; index >= 0; index--) {
      const entry: ActiveWorkoutSetEntry = exercise.sets[index]
      if (!entry.isComplete) {
        continue
      }
      const weight: number = this.parsePositiveNumber(entry.weightText)
      const reps: number = this.parsePositiveNumber(entry.repsText)
      if (weight > 0) {
        this.weight = weight
      }
      if (reps > 0) {
        this.reps = reps
      }
      return
    }
  }

  /**
   * 收起训练：落草稿后返回主壳（首页据此显示「继续训练」）。
   *
   * 与系统返回键走同一条退出路径——aboutToDisappear 里也调 persistDraftOnExit 兜底，
   * 两处靠 draftSavedOnExit 幂等，不会重复写盘。
   */
  private collapseWorkout(): void {
    if (this.collapsing) {
      return
    }
    this.collapsing = true
    this.releaseKeepScreenOn()
    this.persistDraftOnExit()
    // 收起动效：落草稿先行，整页下滑淡出（280ms 面板曲线），动画到点才返回。
    // 定时器存成员、aboutToDisappear 清理：动画期间按系统返回 → 定时器被清，
    // 不会在 pop 之后再 back 一次造成叠退（对齐安卓 requestCollapse 的 scope 取消语义）。
    this.collapseTimer = setTimeout(() => {
      this.collapseTimer = -1
      this.getUIContext().getRouter().back()
    }, MotionTokens.DURATION_PANEL)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(PrototypeTokens.BG_INK)

      Column() {
        ActiveTimerBar({
          exerciseLabel: this.currentExerciseLabel(),
          nameShift: this.nameShift,
          nameOpacity: this.nameOpacity,
          elapsedSeconds: this.elapsedSeconds,
          livePulseLow: this.livePulseLow,
          pillStates: this.pillStates(),
          exerciseNames: this.exerciseNames(),
          selectedIndex: this.selectedExerciseIndex,
          showExercisePicker: this.showExercisePicker,
          onCollapse: (): void => {
            this.collapseWorkout()
          },
          onChoose: (index: number): void => {
            this.chooseExercise(index)
          }
        })
        Scroll() {
          Column({ space: 14 }) {
            ActiveExerciseCard({
              exerciseLabel: this.currentExerciseLabel(),
              badgeText: this.exerciseBadgeText(),
              captionText: this.captionText(),
              gifSource: this.exerciseGifSource,
              usesPhotoStyle: this.exerciseUsesPhotoStyle,
              flipAngle: this.cardFlipAngle,
              recordGroups: this.recordGroups,
              displayUnit: this.displayUnit,
              demoHeight: this.demoCardHeight()
            })
          }
          .width('100%')
          .padding({ left: 18, right: 18, top: 16, bottom: 24 })
        }
        .align(Alignment.Top)
        .layoutWeight(1)
        .width('100%')
        .onAreaChange((oldArea: Area, newArea: Area) => {
          const height: number = Number(newArea.height)
          if (Number.isFinite(height) && Math.abs(height - this.scrollViewportH) > 1) {
            this.scrollViewportH = height
          }
        })
        this.dock()
      }
      .width('100%')
      .height('100%')

      if (this.showModal) {
        ActiveSetRecorder({
          exerciseLabel: this.currentExerciseLabel(),
          setNumber: this.selectedSetNumber(),
          displayUnit: this.displayUnit,
          weightDisplay: this.displayWeightValue(),
          reps: this.reps,
          onClose: (): void => {
            this.closeModal()
          },
          onComplete: (): void => {
            this.completeSet()
          },
          onWeightDelta: (delta: number): void => {
            this.changeWeight(delta)
          },
          onRepsDelta: (delta: number): void => {
            this.changeReps(delta)
          }
        })
      }

      this.celebrateOverlay()
    }
    .width('100%')
    .height('100%')
    // 收起动效：整页下滑（位移 = 屏高）+ 淡出至 0.35。
    // 时长/曲线与安卓 `FtMotion.DURATION_PANEL`/`EASE_PANEL` 逐值一致。
    .translate({ y: this.collapsing ? this.collapseShift : 0 })
    .opacity(this.collapsing ? 0.35 : 1)
    .animation({ duration: MotionTokens.DURATION_PANEL, curve: MotionTokens.EASE_PANEL })
  }
  /** 演示卡标题条右侧的组况文案：真·练满 / 长按提前结束 / 进行中。 */
  private captionText(): string {
    if (this.selectedCompletedFully()) {
      return '本动作完成 · 共 ' + this.exerciseTargetSets().toString() + ' 组'
    }
    if (this.selectedEndedEarly()) {
      return '本动作已结束 · 完成 ' + this.completedSetsOfSelected().toString() +
        '/' + this.exerciseTargetSets().toString() + ' 组'
    }
    return '第 ' + this.selectedSetNumber().toString() + ' 组 · 正式组'
  }

  /** dock 说明行文案：完成态与结束态必须说两句不同的话。 */
  private dockHintText(): string {
    if (this.selectedCompletedFully()) {
      return '本动作已完成'
    }
    return this.selectedEndedEarly() ? '本动作已结束 · 剩余组已跳过' : '长按「完成」提前结束本动作'
  }

  /** dock 主按钮文案：提前结束不能自称「已完成」。 */
  private primaryButtonLabel(): string {
    if (this.selectedCompletedFully()) {
      return '已完成'
    }
    return this.selectedEndedEarly() ? '已结束' : '完成'
  }
  @Builder
  private dock() {
    Column({ space: 8 }) {
      if (this.holding) {
        Column({ space: 4 }) {
          Row() {
            Row()
              .width((this.holdProgress * 100).toFixed(1) + '%')
              .height(3)
              .borderRadius(999)
              .backgroundColor(PrototypeTokens.ACCENT)
          }
          .width('100%')
          .height(3)
          .borderRadius(999)
          .backgroundColor(PrototypeTokens.WHITE_A10)
          .animation({ duration: HOLD_TICK_MS, curve: Curve.Linear })
          Text('松开取消 · 继续按住结束本动作')
            .fontFamily('Noto Sans SC')
            .fontSize(11)
            .fontColor(PrototypeTokens.ACCENT)
        }
        .width('100%')
      } else {
        Text(this.dockHintText())
          .fontFamily('Noto Sans SC')
          .fontSize(11)
          .fontColor(PrototypeTokens.WHITE_A40)
          .width('100%')
          .textAlign(TextAlign.Center)
      }

      Button(this.primaryButtonLabel())
        .width('100%')
        .height(50)
        .padding(0)
        .fontFamily('Noto Sans SC')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.selectedIsFull() ? PrototypeTokens.WHITE_A40 : PrototypeTokens.TEXT_ON_ACCENT)
        .backgroundColor(this.selectedIsFull() ? PrototypeTokens.WHITE_A06 : ButtonPress.face(ButtonVariant.Primary, this.submitPressed))
        .borderRadius(16)
        .shadow({ radius: this.selectedIsFull() ? 0 : 22, color: this.selectedIsFull() ? PrototypeTokens.TRANSPARENT : PrototypeTokens.BLACK_A24, offsetX: 0, offsetY: this.selectedIsFull() ? 0 : 10 })
        .enabled(!this.selectedIsFull())
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.submitPressed = true
            this.startHold()
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.submitPressed = false
            // 先读后复位：长按触发后松开会同时走到这里，必须抑掉那次「单击」。
            // holdEngaged 再区分「快速点击」与「按住后放弃」——后者也不该弹窗。
            const triggered: boolean = this.holdTriggered
            const engaged: boolean = this.holdEngaged
            this.holdTriggered = false
            this.holdEngaged = false
            this.cancelHold()
            if (!triggered && !engaged) {
              this.openModal()
            }
          }
        })
        // 平面按压（docs/ui/buttons.md）：按下换 #45C9A1 面 + scale .99
        .scale({
          x: ButtonPress.scale(ButtonVariant.Primary, this.submitPressed),
          y: ButtonPress.scale(ButtonVariant.Primary, this.submitPressed)
        })
        .animation({ duration: ButtonPress.DURATION, curve: ButtonPress.EASE })
        // 获焦：2vp 外圈 accent 30%（触屏不触发，键盘/TV 生效）
        .outline({ width: this.ctaFocused ? 2 : 0, color: ColorTokens.BUTTON_FOCUS_RING, radius: 18 })
        .onFocus(() => {
          this.ctaFocused = true
        })
        .onBlur(() => {
          this.ctaFocused = false
        })
        // 不再用 .onClick：长按完成后松开会同时触发 click，导致结束动作后又弹窗
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 10, bottom: 18 })
    // 原型 .wo-dock: rgba(10,13,18,.98)（同族笔误，原为 #0A0D12FA）
    .backgroundColor('#FA0A0D12')
    .border({ width: { top: 1 }, color: PrototypeTokens.WHITE_A06 })
  }
  @Builder
  private celebrateOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#8C0B0F13')
        .backdropBlur(18)
        .saturate(1.06)

      ForEach(CELEBRATE_PIECES, (piece: CelebratePiece) => {
        Row()
          .width(piece.width)
          .height(piece.height)
          .backgroundColor(piece.color)
          .borderRadius(2)
          .rotate({ angle: piece.rot })
          .position({ x: piece.x, y: piece.y })
          .scale({ x: this.celebrating ? 1 : 0.45, y: this.celebrating ? 1 : 0.45 })
          .animation({ duration: MotionTokens.DURATION_CONFETTI_FLY, curve: MotionTokens.EASE_FLY })
      }, (piece: CelebratePiece) => piece.id)

      Column({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width(120)
            .height(120)
            .borderRadius(60)
            .backgroundColor(PrototypeTokens.ACCENT_A07)
          Row()
            .width(88)
            .height(88)
            .borderRadius(44)
            .backgroundColor(PrototypeTokens.ACCENT)
            .shadow({ radius: 54, color: PrototypeTokens.ACCENT_A20, offsetX: 0, offsetY: 0 })
          Image($rawfile('pencil-active-set-check.svg'))
            .width(42)
            .height(42)
        }
        .width(120)
        .height(120)
        .scale({ x: this.celebrating ? 1 : 0.72, y: this.celebrating ? 1 : 0.72 })
        .animation({ duration: MotionTokens.DURATION_CORE, curve: MotionTokens.EASE_MOTION, delay: MotionTokens.DELAY_CORE })

        Text('本组完成')
          .fontFamily('HarmonyOS Sans')
          .fontSize(21)
          // 视觉审查 P1：限制系统字号放大（覆盖层居中三行，放大后与上方 120 圆冲突）
          .maxFontScale(FontTokens.MAX_SCALE)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)

        Text('做得很好')
          .fontFamily('HarmonyOS Sans')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(PrototypeTokens.WHITE_A70)
          .margin({ top: -5 })
      }
      .translate({ y: -84 })
    }
    .width('100%')
    .height('100%')
    .opacity(this.celebrating ? 1 : 0)
    .visibility(this.celebrating ? Visibility.Visible : Visibility.Hidden)
    .animation({ duration: MotionTokens.DURATION_CORE, curve: MotionTokens.EASE_MOTION, delay: MotionTokens.DELAY_CORE })
  }
}

