/**
 * PlanGroupDetailContent —— 计划组详情页（F 大图封面 + E2 周历大格选择器）。
 *
 * 规格真源：F-deep-spec.md（2026-12-27）。封面高 292（小高度 232/200），
 * coverColor 混色渐变 + 杠铃片，无水印无 chips；抽屉顶 268 圆角 28 面 #171717，
 * 滚动收起为 72 标题条且选择器吸顶；CTA 高 52 固定底部。
 * 数据源与逻辑不变：TrainingPlanService.getPresetPlanById(planId)，
 * 「使用此计划」调用 enablePlan 真正落库，进度按 planId 聚合。
 *
 * 动作行可点性见 PlanExerciseAlias（与安卓逐项一致）：整套计划全部动作可解析
 * 才开启箭头/按压/详情弹层（四/五分化全行可点），任一未解析整表静态
 * （二/三分化），不做部分行可点的混合态。详情弹层与动作库共用
 * ExerciseDetailSheet（不再 pushUrl 旧全页）；显隐状态由页面壳持有，
 * 以便 @Entry 的 onBackPress 先关弹层再退页。
 */
import { ColorTokens, MotionTokens } from '../../../common/styles/DesignTokens'
import { BackButton } from '../../../components/BackButton'
import TrainingPlanService, {
  PresetPlan,
  TrainingDay,
  UserPlan
} from '../../../common/services/TrainingPlanService'
import { resolveEffectiveAppLanguage } from '../../../common/services/SettingsService'
import { Context } from '@kit.AbilityKit'
import { window } from '@kit.ArkUI'
import PlanProgressService, { PlanProgressSummary } from '../../../shared/services/PlanProgressService'
import WorkoutSessionPersistenceBridgeService from '../../workout/services/WorkoutSessionPersistenceBridgeService'
import { WorkoutSession } from '../../../shared/models/TrainingModels'
import { ButtonPress, ButtonVariant } from '../../../common/styles/ButtonPress'
import {
  DefaultDaySelection,
  WeekPickerCell,
  buildWeekPickerCells,
  clampNumber,
  coverHeightForScreen,
  defaultDaySelection,
  exerciseRowHeightForScreen,
  pickerMargin,
  weekdayEn,
  weekdayZh
} from './PlanGroupFModel'
import { PlanCoverArt, PlanDayPicker, audienceResource, dayTitleResource, planNameResource } from './PlanGroupFComponents'
import ContentRepository from '../../../shared/services/ContentRepository'
import { ExerciseContent } from '../../../shared/models/TrainingModels'
import { ExerciseDetailSheet } from '../../exercise/components/ExerciseDetailSheet'
import {
  PlanExerciseContentRef,
  allPlanExercisesResolvable,
  resolvePlanExerciseId
} from './PlanExerciseAlias'

const DETAIL_TEXT_PRIMARY: string = '#F5F5F5'
const DETAIL_DRAWER_FILL: string = '#F01F1F1F'
const DETAIL_TEXT_SECONDARY: string = '#969696'
const DETAIL_TEXT_SOFT: string = '#CDD6DE'
const DETAIL_TEXT_MUTED: string = '#B4B4B4'
const DETAIL_CHIP_FILL: string = '#262626'

interface GroupExercise {
  name: string
  sets: number
  reps: string
  /** 内容库解析结果（PlanExerciseAlias）；未解析为空串。 */
  exerciseId: string
}

interface GroupDay {
  title: string
  exercises: GroupExercise[]
}

function createGroupExercise(name: string, sets: number, reps: string, exerciseId: string): GroupExercise {
  const item: GroupExercise = {
    name: name,
    sets: sets,
    reps: reps,
    exerciseId: exerciseId
  }
  return item
}

function createGroupDay(title: string, exercises: GroupExercise[]): GroupDay {
  const item: GroupDay = {
    title: title,
    exercises: exercises
  }
  return item
}

@Component
export struct PlanGroupDetailContent {
  // 计划 id（由 PencilPlanGroupDetailPage 从 getParams() 转入）。
  @Prop planId: string = ''
  /** 动作详情弹层显隐与当前动作（状态在页面壳，返回键先关弹层）。 */
  @Prop detailVisible: boolean = false
  @Prop detailExerciseId: string = ''

  onOpenDetail?: (exerciseId: string) => void
  onCloseDetail?: () => void

  @State private planName: string = ''
  @State private coverColor: string = '#1E88E5'
  @State private days: GroupDay[] = []
  @State private cells: WeekPickerCell[] = []
  @State private notFound: boolean = false
  @State private isCurrent: boolean = false
  /** 「使用此计划」落库进行中：期间禁用 CTA，避免重复点击。 */
  @State private enabling: boolean = false
  /** 该计划的真实训练进度（由已落库会话按 planId 聚合）；无数据时为零态。 */
  @State private progress: PlanProgressSummary = PlanProgressService.createEmpty('')
  @State private ctaPressed: boolean = false
  @State private ctaFocused: boolean = false
  @State private activeDay: number = 0
  /** 选中格的星期下标（三分化同一训练日两格靠此区分标题星期）。 */
  @State private selectedWeekday: number = -1
  /** 今天休息默认选下个训练日时标题带「下个训练日」前缀；手动选日后清除。 */
  @State private showNextLabel: boolean = false
  @State private toastMessage: string = ''
  @State private toastVisible: boolean = false
  @State private toastTimer: number = -1
  // 系统状态栏高度（vp）。页面区本身落在状态栏之下，规格坐标以屏幕顶为原点须扣掉它。
  @State private topInsetVp: number = 0
  @State private screenWidth: number = 414
  @State private screenHeight: number = 844
  @State private scrollY: number = 0
  @State private isEnglish: boolean = false
  /** 整套计划全行可解析才开启动作行点击（门槛见 PlanExerciseAlias）。 */
  @State private allClickable: boolean = false
  /** 按压中的动作行下标（-1 无）；按压底与安卓同值 #1F1F1F。 */
  @State private pressedExerciseIndex: number = -1

  private scroller: Scroller = new Scroller()

  aboutToAppear(): void {
    // 顺序有讲究：loadPlan 的同步段会先把 days/cells 填好，首帧才不会撞上空数据；
    // 安全区只是几何修正项，异步到达后重算即可，不能挡在数据加载前面。
    this.isEnglish = resolveEffectiveAppLanguage() === 'en-US'
    this.loadPlan()
    this.resolveTopInset()
  }

  private async resolveTopInset(): Promise<void> {
    const hostContext: Context | undefined = this.getUIContext().getHostContext()
    if (hostContext === undefined) {
      return
    }
    try {
      const mainWindow: window.Window = await window.getLastWindow(hostContext)
      const avoidArea: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
      this.topInsetVp = this.getUIContext().px2vp(avoidArea.topRect.height)
    } catch (e) {
      // 取不到安全区时按 0 处理，几何回退为规格原值。
      this.topInsetVp = 0
    }
  }

  private async loadPlan(): Promise<void> {
    const plan: PresetPlan | undefined = TrainingPlanService.getPresetPlanById(this.planId)
    if (plan === undefined) {
      this.notFound = true
      return
    }
    this.notFound = false
    this.planName = plan.name
    this.coverColor = plan.coverColor
    const contents: PlanExerciseContentRef[] = this.contentRefs()
    this.days = this.buildDays(plan, contents)
    const allNames: string[] = []
    for (let dayIndex = 0; dayIndex < plan.days.length; dayIndex++) {
      for (let exerciseIndex = 0; exerciseIndex < plan.days[dayIndex].exercises.length; exerciseIndex++) {
        allNames.push(plan.days[dayIndex].exercises[exerciseIndex].name)
      }
    }
    this.allClickable = allPlanExercisesResolvable(allNames, contents)
    this.cells = buildWeekPickerCells(plan.id, plan.days, new Date().getDay())
    // 默认选中（E2 规格）：今天训练选今天；今天休息选下个排期训练日（跨周），
    // 标题带「下个训练日」前缀。排期只读模板，不替用户排期。
    const selection: DefaultDaySelection = defaultDaySelection(this.cells)
    if (selection.dayIndex >= 0) {
      this.activeDay = selection.dayIndex
      this.selectedWeekday = selection.weekdayIndex
      this.showNextLabel = selection.isNext
    } else {
      this.activeDay = 0
      this.selectedWeekday = -1
      this.showNextLabel = false
    }
    await this.refreshCurrentState()
    await this.loadProgress(plan)
  }

  /**
   * 加载并聚合本计划的训练进度。
   *
   * 会话里一直有 `planId` / `dayId`，此前没有读取方，计划组因此看不到「练了几次」。
   * 读取失败保持零态，不阻塞页面其余部分。
   */
  private async loadProgress(plan: PresetPlan): Promise<void> {
    const hostContext: Context | undefined = this.getUIContext().getHostContext()
    if (hostContext === undefined) {
      return
    }
    let sessions: WorkoutSession[] = []
    try {
      sessions = await WorkoutSessionPersistenceBridgeService.loadPersistedSessions(hostContext)
    } catch (error) {
      this.progress = PlanProgressService.createEmpty(this.planId)
      return
    }
    // 会话里落的是 `UserPlan.id`（`user_plan_<时间戳>`），本页拿到的是预置 id；
    // 当前计划就是本组时把它的 `UserPlan.id` 一并纳入匹配，否则聚合会全部落空。
    const ids: string[] = [this.planId]
    try {
      const current: UserPlan | null = await TrainingPlanService.getCurrentPlan(hostContext)
      if (current !== null && TrainingPlanService.getPresetIdForPlan(current) === this.planId) {
        ids.push(current.id)
      }
    } catch (error) {
      // 读不到当前计划时只按预置 id 匹配（历史数据里两者相等的情况仍然可用）。
    }
    this.progress = PlanProgressService.createSummaryForIds(sessions, this.planId, ids)
  }

  /** 内容库最小引用集（同步种子数据）；解析口径与安卓 PlanExerciseAlias 一致。 */
  private contentRefs(): PlanExerciseContentRef[] {
    const contents: ExerciseContent[] = ContentRepository.getExercises()
    const refs: PlanExerciseContentRef[] = []
    for (let index = 0; index < contents.length; index++) {
      const content: ExerciseContent = contents[index]
      const ref: PlanExerciseContentRef = {
        exerciseId: content.exerciseId,
        nameZh: content.nameZh,
        aliases: content.aliases
      }
      refs.push(ref)
    }
    return refs
  }

  private buildDays(plan: PresetPlan, contents: PlanExerciseContentRef[]): GroupDay[] {
    const result: GroupDay[] = []
    for (let dayIndex = 0; dayIndex < plan.days.length; dayIndex++) {
      const day: TrainingDay = plan.days[dayIndex]
      const exercises: GroupExercise[] = []
      for (let exerciseIndex = 0; exerciseIndex < day.exercises.length; exerciseIndex++) {
        const exercise = day.exercises[exerciseIndex]
        exercises.push(createGroupExercise(
          exercise.name,
          exercise.sets,
          exercise.reps,
          resolvePlanExerciseId(exercise.name, contents)
        ))
      }
      result.push(createGroupDay(day.dayLabel, exercises))
    }
    return result
  }

  private openExerciseDetail(exerciseId: string): void {
    if (exerciseId.length === 0) {
      return
    }
    if (this.onOpenDetail !== undefined) {
      this.onOpenDetail(exerciseId)
    }
  }

  private closeExerciseDetail(): void {
    if (this.onCloseDetail !== undefined) {
      this.onCloseDetail()
    }
  }

  private async refreshCurrentState(): Promise<void> {
    const hostContext: Context | undefined = this.getUIContext().getHostContext()
    if (hostContext === undefined) {
      return
    }
    const current: UserPlan | null = await TrainingPlanService.getCurrentPlan(hostContext)
    if (current === null) {
      this.isCurrent = false
      return
    }
    // 按预置身份比较而不是显示名：历史数据里同名的计划副本可能有多份，
    // 用 name 相等会把「已在使用」错标到另一个计划组上（也会误判本组已启用）。
    this.isCurrent = TrainingPlanService.getPresetIdForPlan(current) === this.planId
  }

  private handleBack(): void {
    this.getUIContext().getRouter().back()
  }

  private showToast(message: string): void {
    this.toastMessage = message
    this.toastVisible = true
    if (this.toastTimer >= 0) {
      clearTimeout(this.toastTimer)
    }
    this.toastTimer = setTimeout(() => {
      this.toastVisible = false
    }, 1600)
  }

  private async usePlan(): Promise<void> {
    if (this.notFound || this.enabling || this.isCurrent) {
      return
    }
    const hostContext: Context | undefined = this.getUIContext().getHostContext()
    if (hostContext === undefined) {
      this.showToast('启用失败：缺少运行环境')
      return
    }
    this.enabling = true
    try {
      const enabled: UserPlan | null = await TrainingPlanService.enablePlan(hostContext, this.planId)
      if (enabled === null) {
        this.showToast('启用失败，请稍后重试')
        return
      }
      // 用落盘后的真实状态回填，而不是无条件置 true：
      // 写入失败时按钮不能停在「已启用」，否则用户会以为切换生效了。
      await this.refreshCurrentState()
      if (!this.isCurrent) {
        this.showToast('已启用「' + enabled.name + '」，但保存未完成')
        return
      }
      // 切换成功 → 返回计划组列表：列表页 onPageShow 会重读当前计划，
      // 当前徽标立即反映这次切换，闭环才算走完。
      this.showToast('已切换到「' + enabled.name + '」')
      this.toastTimer = setTimeout(() => {
        this.toastVisible = false
        this.getUIContext().getRouter().back()
      }, 900)
    } finally {
      this.enabling = false
    }
  }

  aboutToDisappear(): void {
    if (this.toastTimer >= 0) {
      clearTimeout(this.toastTimer)
    }
  }

  private selectWeekday(weekdayIndex: number): void {
    if (weekdayIndex < 0 || weekdayIndex >= this.cells.length) {
      return
    }
    const cell: WeekPickerCell = this.cells[weekdayIndex]
    if (cell.isRest) {
      return
    }
    this.selectedWeekday = weekdayIndex
    this.activeDay = cell.dayIndex
    this.showNextLabel = false
  }

  // ── 几何（规格数值以屏幕顶为原点，页面区在状态栏之下故扣 topInsetVp）──

  private specCoverHeight(): number {
    return coverHeightForScreen(this.screenHeight + this.topInsetVp)
  }

  private coverHeight(): number {
    return Math.max(this.specCoverHeight() - this.topInsetVp, 150)
  }

  private drawerTop(): number {
    return this.coverHeight() - 24
  }

  private titleTop(): number {
    // 标题 y196（292 封面）/ y140（232 封面）：距封面底 96/92，统一按底偏移推导。
    return this.specCoverHeight() - 96 - this.topInsetVp
  }

  private metaTop(): number {
    // meta y238（292）/ y182（232）：距封面底 54/50。
    return this.specCoverHeight() - 54 - this.topInsetVp
  }

  private backTop(): number {
    // 展开态返回钮左 16 顶 44（中心 38,66）；收起态在 72 标题条内居中（顶 14）。
    const expanded: number = Math.max(44 - this.topInsetVp, 0)
    return expanded + (14 - expanded) * this.collapseProgress()
  }

  /** 选择器吸顶阈值：选择器顶（抽屉顶+16）滚到标题条下 12 处（72+12=84）。 */
  private stickyThreshold(): number {
    return Math.max(this.drawerTop() + 16 - 84, 1)
  }

  private collapseProgress(): number {
    return clampNumber(this.scrollY / this.stickyThreshold(), 0, 1)
  }

  private isStuck(): boolean {
    return this.scrollY >= this.stickyThreshold()
  }

  private rowHeight(): number {
    return exerciseRowHeightForScreen(this.screenHeight + this.topInsetVp)
  }

  private trainedText(): string {
    if (this.progress.totalSessions <= 0) {
      return ''
    }
    return this.isEnglish
      ? 'Trained ' + this.progress.totalSessions.toString() + ' times'
      : '已练 ' + this.progress.totalSessions.toString() + ' 次'
  }

  private toVp(value: Length): number {
    if (typeof value === 'number') {
      return value
    }
    if (typeof value === 'string') {
      return parseFloat(value as string)
    }
    return 0
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.notFound) {
        this.emptyState()
      } else if (this.days.length > 0) {
        // 层 1：封面（渐变 + 杠铃片 + 标题/meta），滚动时被抽屉覆盖、环与大标题淡出。
        // 滚动驱动量不挂 .animation / animateTo：逐帧跟随滚动，避免动画中断与滞后。
        this.coverLayer()
        // 层 2：滚动抽屉（透明占位露封面 + 抽屉面）。
        this.drawerScroll()
        // 层 3：收起标题条（72）+ 吸顶选择器/标题。
        if (this.collapseProgress() > 0.02) {
          this.collapsedBar()
        }
        if (this.isStuck()) {
          this.stickyHeader()
        }
        // 层 4：返回钮（A 玻璃共享组件，真模糊）+ CTA 固定 + toast。
        BackButton({ onBack: () => { this.handleBack() } })
          .offset({ x: 16, y: this.backTop() })
        this.ctaBar()
        // 层 5：动作详情弹层（与动作库同款；已在计划内故无加入 CTA）。
        // 自带遮罩盖住封面/抽屉/返回钮/CTA，点遮罩或关闭钮关闭。
        if (this.detailVisible) {
          ExerciseDetailSheet({
            exerciseId: this.detailExerciseId,
            showCta: false,
            onClose: () => {
              this.closeExerciseDetail()
            }
          })
        }
      }

      if (this.toastVisible) {
        Row() {
          Row() {
          Text(this.toastMessage)
            .fontFamily('Noto Sans SC')
            .fontSize(13)
            .fontColor(DETAIL_TEXT_PRIMARY)
            .lineHeight(18)
            .textAlign(TextAlign.Center)
          }
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .backgroundColor(DETAIL_DRAWER_FILL)
          .borderRadius(999)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .offset({ x: 0, y: this.screenHeight - 150 })
        .transition(TransitionEffect.OPACITY
          .combine(TransitionEffect.translate({ y: 10 }))
          .animation({ duration: MotionTokens.DURATION_COLOR_BASE, curve: MotionTokens.EASE_MOTION }))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ColorTokens.SURFACE_LEVEL_PAGE)
    .onAreaChange((oldArea: Area, newArea: Area) => {
      const width: number = this.toVp(newArea.width)
      const height: number = this.toVp(newArea.height)
      if (width > 0 && width !== this.screenWidth) {
        this.screenWidth = width
      }
      if (height > 0 && height !== this.screenHeight) {
        this.screenHeight = height
      }
    })
  }

  @Builder
  private emptyState() {
    Column({ space: 10 }) {
      BackButton({ onBack: () => { this.handleBack() } })
      Text($r('app.string.plan_group_not_found'))
        .fontFamily('Noto Sans SC')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(DETAIL_TEXT_PRIMARY)
        .margin({ top: 24 })
      Text($r('app.string.plan_group_not_found_hint'))
        .fontFamily('Noto Sans SC')
        .fontSize(13)
        .fontColor(DETAIL_TEXT_SECONDARY)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: Math.max(44 - this.topInsetVp, 0) })
  }

  @Builder
  private coverLayer() {
    Stack({ alignContent: Alignment.TopStart }) {
      PlanCoverArt({
        coverColor: this.coverColor,
        artHeight: this.coverHeight(),
        ringCenterX: this.screenWidth - 96,
        ringCenterY: 104 - this.topInsetVp,
        ringRadiusOuter: 86,
        ringRadiusMid: 64,
        ringRadiusInner: 44,
        ringStroke: 9,
        ringDotRadius: 13,
        ringOpacity: 1 - this.collapseProgress()
      })
      Text(planNameResource(this.planId))
        .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
        .fontSize(32)
        .fontWeight(FontWeight.Bold)
        .fontColor(DETAIL_TEXT_PRIMARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width(this.screenWidth - 48)
        .accessibilityText(this.planName)
        .opacity(1 - this.collapseProgress())
        .offset({ x: 24, y: this.titleTop() - this.scrollY * 0.3 })
      // meta 只剩 targetAudience + 已练次数（0 次不显示），不展示频率。
      Row({ space: 0 }) {
        Text(audienceResource(this.planId))
          .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
          .fontSize(13)
          .fontColor(DETAIL_TEXT_SOFT)
          .maxLines(1)
        if (this.trainedText().length > 0) {
          Text(' · ' + this.trainedText())
            .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
            .fontSize(13)
            .fontColor(DETAIL_TEXT_SOFT)
            .maxLines(1)
        }
      }
      .width(this.screenWidth - 48)
      .opacity(1 - this.collapseProgress())
      .offset({ x: 24, y: this.metaTop() - this.scrollY * 0.3 })
    }
    .width('100%')
    .height(this.coverHeight())
  }

  @Builder
  private drawerScroll() {
    Scroll(this.scroller) {
      Column() {
        // 透明占位：露出封面，抽屉顶 = 封面高 − 24（重叠 24）。
        Column()
          .width('100%')
          .height(this.drawerTop())
        Column() {
          // 选择器 y = 抽屉顶 + 16；吸顶后此处留同高占位（opacity 0），无跳位。
          Column() {
            PlanDayPicker({
              cells: this.cells,
              selectedWeekday: this.selectedWeekday,
              isEnglish: this.isEnglish,
              screenWidth: this.screenWidth,
              onSelect: (weekdayIndex: number) => { this.selectWeekday(weekdayIndex) }
            })
          }
          .width('100%')
          .padding({ left: pickerMargin(this.screenWidth), right: pickerMargin(this.screenWidth) })
          .opacity(this.isStuck() ? 0 : 1)
          // 列表标题：选择器下 10，标题块高 40（文字中心约选择器底 +30）。
          Column() {
            this.listTitle()
          }
          .width('100%')
          .height(40)
          .justifyContent(FlexAlign.Center)
          .margin({ top: 10 })
          .opacity(this.isStuck() ? 0 : 1)
          this.exerciseRows()
          // 底部留白 100：最后一行不被固定 CTA（52 + 底距 32 + 16）遮挡。
          Column()
            .width('100%')
            .height(100)
        }
        .width('100%')
        .padding({ top: 16 })
        .backgroundColor(ColorTokens.SURFACE_LEVEL_CARD)
        .borderRadius({ topLeft: 28, topRight: 28 })
        // 抽屉最小高保证可滚到吸顶阈值（5 行内容在高屏本可一屏放下）。
        .constraintSize({ minHeight: Math.max(this.screenHeight - 68, 0) })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .onScroll(() => {
      const y: number = this.scroller.currentOffset().yOffset
      if (Math.abs(y - this.scrollY) >= 1) {
        this.scrollY = y
      }
    })
  }

  @Builder
  private collapsedBar() {
    Stack({ alignContent: Alignment.TopStart }) {
      PlanCoverArt({
        coverColor: this.coverColor,
        artHeight: 72,
        ringCenterX: this.screenWidth - 96,
        ringCenterY: 36,
        ringRadiusOuter: 86,
        ringRadiusMid: 64,
        ringRadiusInner: 44,
        ringStroke: 9,
        ringDotRadius: 13,
        ringOpacity: 0
      })
      Row() {
        Text(planNameResource(this.planId))
          .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(DETAIL_TEXT_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.trainedText().length > 0) {
          Text(this.trainedText())
            .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
            .fontSize(12.5)
            .fontColor(DETAIL_TEXT_SOFT)
            .maxLines(1)
        }
      }
      .width('100%')
      .height(72)
      .padding({ left: 76, right: 24 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(72)
    .opacity(this.collapseProgress())
  }

  @Builder
  private stickyHeader() {
    Column() {
      Column() {
        PlanDayPicker({
          cells: this.cells,
          selectedWeekday: this.selectedWeekday,
          isEnglish: this.isEnglish,
          screenWidth: this.screenWidth,
          onSelect: (weekdayIndex: number) => { this.selectWeekday(weekdayIndex) }
        })
      }
      .width('100%')
      .padding({ left: pickerMargin(this.screenWidth), right: pickerMargin(this.screenWidth), top: 12 })
      // 列表标题紧随吸顶块：高 40，底发丝线。
      Column() {
        this.listTitle()
      }
      .width('100%')
      .height(40)
      .justifyContent(FlexAlign.Center)
      .border({ width: { bottom: 1 }, color: DETAIL_CHIP_FILL })
    }
    .width('100%')
    .backgroundColor(ColorTokens.SURFACE_LEVEL_CARD)
    .offset({ x: 0, y: 72 })
  }

  /** 列表标题：「周四 · 腿」/「下个训练日 · 周一 胸 + 三头」，17 bold，左 24。 */
  @Builder
  private listTitle() {
    Row({ space: 0 }) {
      if (this.showNextLabel) {
        Text($r('app.string.plan_group_next_workout'))
          .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(DETAIL_TEXT_PRIMARY)
          .maxLines(1)
        Text(' · ' + (this.isEnglish ? weekdayEn(this.selectedWeekday) : weekdayZh(this.selectedWeekday)) + ' ')
          .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(DETAIL_TEXT_PRIMARY)
          .maxLines(1)
      } else {
        Text((this.isEnglish ? weekdayEn(this.selectedWeekday) : weekdayZh(this.selectedWeekday)) + ' · ')
          .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(DETAIL_TEXT_PRIMARY)
          .maxLines(1)
      }
      Text(dayTitleResource(this.planId, this.activeDay))
        .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(DETAIL_TEXT_PRIMARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 24, right: 24 })
    .alignItems(VerticalAlign.Center)
  }

  /**
   * 动作行：高 58（小高度 54），序号中性 W54、名 15 bold、组次 13 W70，
   * 无肌群小字、发丝线 #262626。可点时（整套全解析，见 PlanExerciseAlias）
   * 带右箭头 + 按压底 #1F1F1F（120ms）+ 读屏按钮语义，与安卓同值；
   * 静态时无箭头、无按压，读屏只报动作名与组次。组次右缘两态同位
   * （右距 16 + 箭头区 36，静态以等宽占位补齐）。
   */
  @Builder
  private exerciseRows() {
    Column() {
      ForEach(this.days[this.activeDay].exercises, (exercise: GroupExercise, index: number) => {
        Column() {
          Row({ space: 0 }) {
            Text(index < 9 ? '0' + (index + 1).toString() : (index + 1).toString())
              .fontFamily('Inter')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(DETAIL_TEXT_SECONDARY)
              .textAlign(TextAlign.Center)
              .width(40)
            Text(exercise.name)
              .fontFamily('Noto Sans SC')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(DETAIL_TEXT_PRIMARY)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ left: 2 })
            Text(exercise.sets.toString() + ' × ' + exercise.reps)
              .fontFamily('Inter')
              .fontSize(13)
              .fontColor(DETAIL_TEXT_MUTED)
              .maxLines(1)
            if (this.allClickable && exercise.exerciseId.length > 0) {
              Image($rawfile('pencil-plan-nav-chevron-right.svg'))
                .width(24)
                .height(24)
                .opacity(0.54)
                .margin({ left: 12 })
            } else {
              Column()
                .width(36)
                .height(1)
            }
          }
          .width('100%')
          .height(this.rowHeight() - 1)
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)
          .backgroundColor(
            this.allClickable && exercise.exerciseId.length > 0 && this.pressedExerciseIndex === index
              ? '#1F1F1F'
              : Color.Transparent
          )
          .animation({ duration: 120, curve: MotionTokens.EASE_MOTION })
          .accessibilityText(
            this.allClickable && exercise.exerciseId.length > 0
              ? exercise.name + '，' + exercise.sets.toString() + ' × ' + exercise.reps + '，' +
                (this.isEnglish ? 'View exercise details' : '查看动作详情')
              : exercise.name + '，' + exercise.sets.toString() + ' × ' + exercise.reps
          )
          .onTouch((event: TouchEvent) => {
            if (!this.allClickable || exercise.exerciseId.length === 0) {
              return
            }
            if (event.type === TouchType.Down) {
              this.pressedExerciseIndex = index
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.pressedExerciseIndex = -1
            }
          })
          .onClick(() => {
            if (this.allClickable && exercise.exerciseId.length > 0) {
              this.openExerciseDetail(exercise.exerciseId)
            }
          })
          if (index < this.days[this.activeDay].exercises.length - 1) {
            Row()
              .height(1)
              .backgroundColor(DETAIL_CHIP_FILL)
              .margin({ left: 58, right: 32 })
          }
        }
        .width('100%')
      }, (exercise: GroupExercise, index: number) => index.toString() + exercise.name)
    }
    .width('100%')
  }

  @Builder
  private ctaBar() {
    Column() {
      Button({ type: ButtonType.Normal }) {
        Text(this.isCurrent
          ? $r('app.string.plan_group_active')
          : (this.enabling ? $r('app.string.plan_group_enabling') : $r('app.string.plan_group_use_this_plan')))
          .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isCurrent ? DETAIL_TEXT_SECONDARY : '#07100B')
          .letterSpacing(0.15)
      }
      .width('100%')
      .height(52)
      .padding(0)
      // 已是当前计划 / 正在落库时置为不可重复点击态，避免重复启用。
      // 已启用底 #1F1F1F（规格），启用中同底防重复点。
      .backgroundColor(this.isCurrent || this.enabling
        ? '#1F1F1F'
        : ButtonPress.face(ButtonVariant.Primary, this.ctaPressed))
      .borderRadius(16)
      .enabled(!this.isCurrent && !this.enabling)
      .scale({
        x: ButtonPress.scale(ButtonVariant.Primary, this.ctaPressed),
        y: ButtonPress.scale(ButtonVariant.Primary, this.ctaPressed)
      })
      .animation({ duration: ButtonPress.DURATION, curve: ButtonPress.EASE })
      .outline({ width: this.ctaFocused ? 2 : 0, color: ColorTokens.BUTTON_FOCUS_RING, radius: 18 })
      .onFocus(() => {
        this.ctaFocused = true
      })
      .onBlur(() => {
        this.ctaFocused = false
      })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.ctaPressed = true
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.ctaPressed = false
        }
      })
      .onClick(() => {
        this.usePlan()
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .offset({ x: 0, y: this.screenHeight - 84 })
  }
}
