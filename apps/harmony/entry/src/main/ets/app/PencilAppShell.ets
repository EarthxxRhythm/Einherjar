/** PencilAppShell —— 统一持有底部 Tab 与常驻内容视口。功能 #27 */
import { BottomTabBar } from '../components/BottomTabBar'
import { NavMetrics } from '../common/utils/NavBarGeometry'
import { HomeContent } from '../features/pencil/components/HomeContent'
import { PlanContent } from '../features/pencil/components/PlanContent'
import { ReviewContent } from '../features/pencil/components/ReviewContent'
import { ProfileContent } from '../features/pencil/components/ProfileContent'
import { PencilPreviewContent } from '../features/pencil/pages/PencilPreviewPage'
import { WeightRecordDialog } from '../features/pencil/components/WeightRecordDialog'
import { PlanState } from '../features/pencil/components/states/PlanState'
import { ProfileState } from '../features/pencil/components/states/ProfileState'
import { HomeState } from '../features/pencil/components/states/HomeState'
import { AppRoutes } from './AppRoutes'
import { Context } from '@kit.AbilityKit'
import { window } from '@kit.ArkUI'
import TrainingPlanService, { TrainingDay, UserPlan } from '../common/services/TrainingPlanService'
import WorkoutPreviewService, { WorkoutPreviewSummary } from '../shared/services/WorkoutPreviewService'
import FirstWorkoutPlanService from '../shared/services/FirstWorkoutPlanService'
import TelemetryService, { telemetryProp } from '../common/telemetry/TelemetryService'
import { FontTokens, MotionTokens, SpacingTokens, TouchTokens } from '../common/styles/DesignTokens'
import { PrototypeTokens } from '../common/styles/PrototypeTokens'
import SettingsService from '../common/services/SettingsService'
import { NavMotionGuard } from '../common/utils/NavMotionGuard'

/**
 * 「训练进行中」悬浮条底色：沿用训练页 dock 的 rgba(10,13,18,.98)（原型 `.wo-dock`，
 * 见 ActiveContent 同值）。收成命名常量是为了不把裸色值写在 `.backgroundColor()` 实参里
 * （DS-01：内联色值必须走 DesignTokens 或就近命名常量）。
 */
const RESUME_BAR_SURFACE: string = '#FA0A0D12'

/**
 * 壳层持有的全部 Tab key。只用于交叉淡入时重建「正在淡出」集合，
 * 与 `BottomTabBar` 自带的那张同序表相互独立：导航组件排自己的槽位，
 * 壳层只关心哪几页还留在可视层里淡出。
 */
const SHELL_TAB_KEYS: string[] = ['home', 'plan', 'review', 'profile']

enum PencilTabKey {
  HOME = 'home',
  PLAN = 'plan',
  REVIEW = 'review',
  PROFILE = 'profile'
}

@Entry
@Component
export struct PencilAppShell {
  @State @Watch('handleTabChanged') currentTab: string = PencilTabKey.HOME
  // 常驻 Tab 的「计划」页状态层：切到该 Tab 或从被压栈的页面返回时置脏，
  // 触发 PlanContent 按需重读当前计划（可能在「计划组」里刚被改过）。
  @State private homeState: HomeState = new HomeState()
  @State private planState: PlanState = new PlanState()
  @State private profileState: ProfileState = new ProfileState()
  /** 切到「回顾」Tab 时 bump——体重/会话更新后回顾页需重读（Tab 常驻同因）。 */
  @State private reviewReloadToken: number = 0
  // 训练预览覆盖层的开关（条件渲染，不是 bindContentCover）。
  @State private showPreview: boolean = false
  // 「开始训练」前置体重记录弹窗（居中，缩放 + 弹簧进场）。与预览同为壳层覆盖层，
  // 放在壳层而非首页内：底栏中央训练键也要走同一个 gate。
  @State private showWeightGate: boolean = false
  /**
   * 底栏收起态（由回顾页滚动写入，对齐安卓 `FtChromeState`）。
   *
   * 任何 Tab 切换 / 从压栈页返回都必须复位：否则在回顾页滚动收起后切到别的 Tab，
   * 底栏会一直藏着，且没有滚动事件能把它拉回来。
   */
  @State private tabBarCollapsed: boolean = false
  /** 胶囊被按下时的收束量（0→1）：只在「点按 → 进训练页」的 110ms 里非 0。 */
  @State private resumeBarSink: number = 0
  /**
   * 「隐私条款已改」的一次性提示是否显示。
   *
   * 政策写明条款变更会在应用内告知，所以这是**必须兑现的承诺**；只显示一次（持久化键带内容
   * 版本号，见 `SettingsService.isPrivacyNoticePending`）。可关闭、不阻断：它只是一条浮条。
   */
  @State private privacyNoticeVisible: boolean = false
  /**
   * 本进程是否已决定过「要不要弹条款提示」。
   *
   * 为什么要这一层：`aboutToAppear` 在重新进入壳层时会再跑一次，而提示要求**进程内只展示一次**；
   * 没有这个标记时，读盘失败（按未看过处理）会在每次进入时都弹一次——多弹不是致命，但会变成骚扰。
   */
  private privacyNoticeDecided: boolean = false
  /**
   * 胶囊计时的每秒节拍（每次 +1，值本身无意义）。
   *
   * 它只承担一件事：让 ArkUI 知道「现在变了」，从而重跑 build 里的
   * `resumeElapsedClock`，秒数再从 `now - homeState.activeDraftStartedAt`
   * 现算。状态里不存已训练秒数——存了就成了一个名像活值、实为装载时快照的字段。
   */
  @State private draftClockTick: number = 0
  /**
   * 胶囊计时的每秒 tick 句柄（-1 = 未运行）。
   *
   * tick 只做一件事：bump `draftClockTick` 触发胶囊时钟重算（墙钟绝对派生，不做累加）；
   * 页面隐藏或无草稿时必须清掉，不留后台空转的常驻 timer。
   */
  private elapsedClockTimer: number = -1
  /** 本页是否在前台（onPageHide 置 false）：被训练页盖住时计时器要停。 */
  private pageVisible: boolean = false
  /**
   * 上一次已渲染的 Tab key。交叉淡入时它就是正在淡出的那一页。
   *
   * 不用 `@Watch` 回调的第二参（oldValue）：它只存在于部分 API 版本，且类型随属性宽度变化；
   * 自己记一个字符串在任何 API 上都不会错。
   */
  private renderedTab: string = PencilTabKey.HOME
  /**
   * 每页各自的透明度目标值（FlClash 口径的纯交叉淡入：220ms easeInOut，
   * 无位移、无缩放，见 `MotionTokens.DURATION_TAB_CROSSFADE`）。
   *
   * 四页常驻在树上、只切 `visibility`，页面状态与滚动位置不因切换重建。
   * 透明度按页拆开而不是挂在视口一层：新旧页要**同时**一淡入一淡出，
   * 且快速连点 / 中途反向时，`animateTo` 以当前呈现值为起点重新定向，
   * 不需要先瞬时跳回起始值（旧实现的位移入场正是靠瞬时置位，必然跳变）。
   * 不用 `.animation()` 隐式动画——它会把子组件里的其它状态变化一起补间，
   * 滚动位置、计时数字都会被拖出拖影。
   */
  @State private tabAlphaHome: number = 1
  @State private tabAlphaPlan: number = 0
  @State private tabAlphaReview: number = 0
  @State private tabAlphaProfile: number = 0
  /**
   * 正在淡出的 Tab key 集合（逗号分隔，如 `'home,plan'`，空串 = 无）。
   *
   * 淡出中的页必须留在可视层（`Visibility.Visible`）直到淡完，否则旧页
   * 瞬间消失、只剩新页单向淡入，不是交叉淡入。快速连点时可能同时有两页
   * 在淡出（A→B→C 时 A、B 都还没淡完），故用集合而不是单个 outgoing key；
   * 它们不参与交互（`HitTestMode.None`），新页恒在最上层。
   * 注意不能用透明度值本身判可见性：`animateTo` 一启动，状态值就已是
   * 目标值（0），呈现值还在半路——可见性只能由这个集合决定。
   */
  @State private fadingTabs: string = ''
  /**
   * 交叉淡入的代次。每次切换 +1，`onFinish` 只认最新一代：
   * 被打断的那段动画即使回调了，也不许把新一段的淡出集合提前清空。
   */
  private tabTransitionSeq: number = 0

  async aboutToAppear(): Promise<void> {
    const hostContext: Context | undefined = this.getUIContext().getHostContext()
    if (hostContext === undefined) {
      return
    }
    const mainWindow: window.Window = await window.getLastWindow(hostContext)
    await mainWindow.setWindowLayoutFullScreen(false)
    // 进程内只问一次；问出来的结果就是本进程的最终展示决定。
    if (!this.privacyNoticeDecided) {
      this.privacyNoticeDecided = true
      this.privacyNoticeVisible = await SettingsService.isPrivacyNoticePending(hostContext)
    }
  }

  /**
   * 关掉条款提示并记下「已看过」。
   *
   * 两个方向必须分开记：**写失败**不重试、不报错（代价只是下次启动再提示一次，可撤回）；
   * **读失败**则按「未看过」展示（漏告知无法事后补）。把两者写成一句话最容易反向。
   */
  private dismissPrivacyNotice(): void {
    this.privacyNoticeVisible = false
    const context: Context | undefined = this.getUIContext().getHostContext()
    if (context !== undefined) {
      SettingsService.markPrivacyNoticeShown(context)
    }
  }

  // 从「计划组」列表/详情、身体数据、设置等被压栈页面返回时重新显示本页——若当前停在该 Tab，
  // 需重读数据，否则压栈页里的改动不会反映回来。
  //
  // 这里必须「置脏 + 立即重读」，不能只 invalidate：返回时 Tab 内容一直可见，`visibility` 没变化，
  // 不会触发 `*Content` 的 `onVisibleAreaChange`，只置脏就再没有消费者（脏标记会一直挂着）。
  onPageShow(): void {
    const context: Context | undefined = this.getUIContext().getHostContext()
    if (context === undefined) {
      return
    }
    this.pageVisible = true
    // 与安卓 `FtApp` 的「任何帧切换都 chrome.updateCollapsed(false)」同构。
    this.tabBarCollapsed = false
    // 「首页」和「计划」两个 Tab 都读 getCurrentPlan（计划组里切换后必须一起刷新）。
    // 旧实现按 currentTab 只刷一个：用户从「计划组」切完计划回到另一个 Tab 时，
    // 那个 Tab 仍是旧计划，看起来就像「切换没生效」。
    this.homeState.invalidate()
    this.planState.invalidate()
    this.refreshHome(context)
    this.planState.refresh(context)
    if (this.currentTab === PencilTabKey.REVIEW) {
      this.reviewReloadToken += 1
      return
    }
    if (this.currentTab === PencilTabKey.PROFILE) {
      this.profileState.invalidate()
      this.profileState.refresh(context)
    }
  }

  /**
   * 页面被压栈页盖住（典型：进训练页）时停掉每秒计时器：
   * 胶囊此刻不可见，后台空转只会白耗一帧性重绘；onPageShow 回来时再按需拉起。
   */
  onPageHide(): void {
    this.pageVisible = false
    this.stopElapsedClockTimer()
  }

  aboutToDisappear(): void {
    this.pageVisible = false
    this.stopElapsedClockTimer()
  }

  // 训练预览覆盖层打开时，系统返回键先关闭它，不退出页面。
  // 体重 gate 叠在更上层，故先于预览处理。
  onBackPress(): boolean {
    if (this.showWeightGate) {
      this.showWeightGate = false
      return true
    }
    if (this.showPreview) {
      this.showPreview = false
      return true
    }
    return false
  }

  private isFading(key: string): boolean {
    return (',' + this.fadingTabs + ',').indexOf(',' + key + ',') >= 0
  }

  /** 当前页与淡出中的页都可见；其余页 Hidden（常驻不销毁，状态/滚动保留）。 */
  private isVisible(key: string): Visibility {
    return this.currentTab === key || this.isFading(key) ? Visibility.Visible : Visibility.Hidden
  }

  /** 新页恒在最上层（2），淡出页在其下（1），隐藏页垫底（0）。 */
  private layer(key: string): number {
    if (this.currentTab === key) {
      return 2
    }
    return this.isFading(key) ? 1 : 0
  }

  /** 只有当前页可交互：淡出页在淡完前留在树上，但不许吃触摸。 */
  private tabHitTest(key: string): HitTestMode {
    return this.currentTab === key ? HitTestMode.Default : HitTestMode.None
  }

  private tabAlpha(key: string): number {
    if (key === PencilTabKey.PLAN) {
      return this.tabAlphaPlan
    }
    if (key === PencilTabKey.REVIEW) {
      return this.tabAlphaReview
    }
    if (key === PencilTabKey.PROFILE) {
      return this.tabAlphaProfile
    }
    return this.tabAlphaHome
  }

  private setTabAlpha(key: string, alpha: number): void {
    if (key === PencilTabKey.PLAN) {
      this.tabAlphaPlan = alpha
      return
    }
    if (key === PencilTabKey.REVIEW) {
      this.tabAlphaReview = alpha
      return
    }
    if (key === PencilTabKey.PROFILE) {
      this.tabAlphaProfile = alpha
      return
    }
    this.tabAlphaHome = alpha
  }

  private addFading(key: string): void {
    if (this.isFading(key)) {
      return
    }
    this.fadingTabs = this.fadingTabs.length > 0 ? this.fadingTabs + ',' + key : key
  }

  private removeFading(key: string): void {
    if (!this.isFading(key)) {
      return
    }
    let next: string = ''
    for (let i = 0; i < SHELL_TAB_KEYS.length; i++) {
      const candidate: string = SHELL_TAB_KEYS[i]
      if (candidate !== key && this.isFading(candidate)) {
        next = next.length > 0 ? next + ',' + candidate : candidate
      }
    }
    this.fadingTabs = next
  }

  // Tab 切换：内容区纯交叉淡入（FlClash 口径），导航滑块本身由 BottomTabBar 负责。
  private handleTabChanged(): void {
    const context: Context | undefined = this.getUIContext().getHostContext()
    const previousTab: string = this.renderedTab
    this.renderedTab = this.currentTab
    // Tab 间切换一律复位底栏收起态（同安卓 `FtApp.kt:91-99`）。
    this.tabBarCollapsed = false
    if (this.currentTab === PencilTabKey.HOME) {
      this.homeState.invalidate()
      if (context !== undefined) {
        this.refreshHome(context)
      }
    }
    if (this.currentTab === PencilTabKey.PLAN) {
      // 只 invalidate 不 refresh 时，脏标记只能等 *Content 的 onVisibleAreaChange 触发；
      // 从常驻 Tab 切回来并不总会抛该回调，计划就会停在旧值。这里直接置脏 + 立即重读。
      this.planState.invalidate()
      if (context !== undefined) {
        this.planState.refresh(context)
      }
    }
    if (this.currentTab === PencilTabKey.REVIEW) {
      this.reviewReloadToken += 1
    }
    if (this.currentTab === PencilTabKey.PROFILE) {
      this.profileState.invalidate()
      if (context !== undefined) {
        this.profileState.refresh(context)
      }
    }
    this.playTabCrossFade(previousTab, this.currentTab)
  }

  /**
   * Tab 内容交叉淡入（FlClash 口径）：新页 0→1、旧页 1→0 同时进行，
   * 220ms easeInOut，无位移、无缩放（token 见 `MotionTokens`）。
   *
   * 可打断不跳变靠两点：
   * 1. 不瞬时置位——透明度目标值直接交给 `animateTo`，中途反向
   *    （A→B 未淡完又点回 A）时新动画以当前呈现值为起点重新定向；
   * 2. 只重定向本次的旧页与新页。更早开始淡出的页（如 A→B→C 里的 A）
   *    不被这次 `animateTo` 触碰，沿原时间线淡完，不会因连点被反复
   *    拉长或闪回；它留在 `fadingTabs` 里直到最新一代动画结束才隐藏
   *    （此时它早已全透明，隐藏无视觉跳变）。
   *
   * 减动效（`NavMotionGuard.reduceMotion`，与底栏同一开关）下直接落位：
   * 透明度瞬时到位、淡出集合清空，不留半透明中间态。
   */
  private playTabCrossFade(fromKey: string, toKey: string): void {
    if (fromKey === toKey) {
      return
    }
    this.tabTransitionSeq += 1
    if (NavMotionGuard.reduceMotion) {
      for (let i = 0; i < SHELL_TAB_KEYS.length; i++) {
        const key: string = SHELL_TAB_KEYS[i]
        this.setTabAlpha(key, key === toKey ? 1 : 0)
      }
      this.fadingTabs = ''
      return
    }
    // 新页若正在淡出（中途反向点回），先把它移出淡出集合：
    // 它马上是当前页，可见性与层级都按当前页走，不再按淡出页走。
    this.removeFading(toKey)
    this.addFading(fromKey)
    const seq: number = this.tabTransitionSeq
    this.getUIContext().animateTo({
      duration: MotionTokens.DURATION_TAB_CROSSFADE,
      curve: MotionTokens.EASE_TAB_CROSSFADE,
      onFinish: () => {
        // 只认最新一代：被打断的旧动画回调时，淡出集合属于新一段，不许清。
        if (seq === this.tabTransitionSeq) {
          this.fadingTabs = ''
        }
      }
    }, () => {
      this.setTabAlpha(toKey, 1)
      this.setTabAlpha(fromKey, 0)
    })
  }

  private selectTab(key: string): void {
    if (key !== this.currentTab) {
      this.currentTab = key
    }
  }

  /** 续练：不带 preview 参数进训练页，由训练页自己从草稿恢复进度与计时。 */
  private openActiveWorkout(): void {
    this.showPreview = false
    this.getUIContext().getRouter().pushUrl({ url: AppRoutes.ACTIVE_WORKOUT })
  }

  /**
   * 首练卡主 CTA：**进训练页，但此刻不落盘任何计划**（PRD D5）。
   *
   * 启用时点在「首次落草稿且有进度」（见 `FirstWorkoutPlanService.enableOnDraftPersist`，
   * 由训练页退出时调用）：点开看一眼、一组未录就退出，不得凭空产生一份计划。
   *
   * 这里只组一份**内存里**的首练计划，用它的 planId 建预览——planId 必须与之后真正落盘的那份
   * 一致（`enablePlan` 用同一 id），否则首练那场会话的 planId 与启用后的当前计划对不上，
   * 首页周进度就数不到它。
   */
  private async enterFirstWorkout(): Promise<void> {
    TelemetryService.report('workout_started', [telemetryProp('entry', 'first_workout')])
    const plan: UserPlan | null = FirstWorkoutPlanService.createPlan(FirstWorkoutPlanService.generatePlanId())
    if (plan === null || plan.days.length === 0) {
      // 内容库对不上（解析不足 3 个动作）：不拦用户，让训练页自己走草稿 / 空态兜底。
      this.openActiveWorkout()
      return
    }
    const day: TrainingDay = plan.days[0]
    // 与预览页 / 首页同一条派生链路：动作、dayId（current_plan_day_N）、组次都出自这里，
    // 不在壳层另拼一份 preview，否则训练页的动作与计划卡会漂移。
    const preview: WorkoutPreviewSummary = WorkoutPreviewService.createPreviewForCurrentPlan(
      plan,
      '',
      TrainingPlanService.getTodayLabel(),
      day
    )
    this.showPreview = false
    this.getUIContext().getRouter().pushUrl({ url: AppRoutes.ACTIVE_WORKOUT, params: { preview: preview } })
  }

  /**
   * 底栏当前占位高度（收起 / 体重 gate 时为 0，与 build() 里的高度表达式同源）。
   *
   * v3 起底栏内容高由训练键决定（63 > 轨道 54），不再是 `TAB_BAR_HEIGHT_HOME`(56)：
   * 占位少了 7vp，内容底部会被压住。故直接取 `NavMetrics`。
   */
  private tabBarHeight(): number {
    if (this.tabBarCollapsed || this.showWeightGate) {
      return 0
    }
    return NavMetrics.WORKOUT_SIZE + SpacingTokens.SM * 2
  }

  /**
   * 是否显示「训练进行中」悬浮条。
   *
   * 判据只有一条：首页状态层从草稿读出的完成组数 > 0。预览/体重 gate 打开时隐藏——
   * 那两层是覆盖式流程，悬浮条压在上面会遮住它们的底部按钮。
   */
  private hasActiveDraft(): boolean {
    return this.homeState.activeDraftCompletedSets > 0 && !this.showPreview && !this.showWeightGate
  }

  private navigate(route: string): void {
    if (route === AppRoutes.HOME) {
      this.selectTab(PencilTabKey.HOME)
      return
    }
    if (route === AppRoutes.TRAINING_PLAN_DETAIL) {
      this.selectTab(PencilTabKey.PLAN)
      return
    }
    if (route === AppRoutes.REVIEW_HOME) {
      this.selectTab(PencilTabKey.REVIEW)
      return
    }
    if (route === AppRoutes.PROFILE) {
      this.selectTab(PencilTabKey.PROFILE)
      return
    }
    this.getUIContext().getRouter().pushUrl({ url: route })
  }

  /**
   * 「训练进行中」悬浮胶囊。
   *
   * 三栏，从左到右回答三个问题：
   *   左 · 我在练什么、这一动作第几组（动作名 + 2 / 4）
   *   中 · 练了多久（00:40，与训练页右上角同一 mm:ss 口径）
   *   右 · 整场做到哪儿了（环给比例，环内 3/12 给精确值）
   *
   * 环放在右端而不是左端：左边是读数的起点，从动作名开始；整场进度是收口，落在终点。
   * 三栏宽按内容分配——左栏 flex 吃掉剩余宽度，中栏固定 88、右栏固定 46；
   * 动作名超长时只压左栏，计时与环不跟着漂。
   *
   * 形态：贴底栏上沿、左右各 18 留白；用 Stack 覆盖不参与布局，切 Tab 时不挤内容区。
   * 底色 RESUME_BAR_SURFACE 不透明——半透明会让下面的 Tab 内容透上来，在深色页上读成脏色。
   */
  /**
   * 隐私条款变更的一次性告知浮条。
   *
   * 文案只说「新增可选的匿名使用数据统计，默认关闭」——不展开、不诱导开启（那是设置页的事）。
   * 与训练悬浮条同一视觉语汇：同色底、同圆角、同描边，不新增第二种浮层样式。
   */
  @Builder
  private privacyNoticeBar() {
    Row({ space: 10 }) {
      Text('新增可选的匿名使用数据统计，默认关闭')
        .fontFamily('Noto Sans SC')
        .fontSize(12)
        .lineHeight(17)
        .fontColor(PrototypeTokens.WHITE_A70)
        .layoutWeight(1)
      Text('知道了')
        .fontFamily('Noto Sans SC')
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(PrototypeTokens.ACCENT)
        .padding({ left: 10, right: 6, top: 6, bottom: 6 })
        .onClick(() => {
          this.dismissPrivacyNotice()
        })
    }
    .width('100%')
    .padding({ left: 14, right: 8, top: 10, bottom: 10 })
    .backgroundColor(RESUME_BAR_SURFACE)
    .borderRadius(16)
    .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
  }

  @Builder
  private resumeWorkoutBar() {
    Column() {
      Row({ space: 12 }) {
        // 左：我在练什么 + 这一动作做到第几组
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            // 与训练页顶栏计时点同一个绿点（静态版，不呼吸——为一条装饰动画挂常驻 timer
            // 不划算）：一眼看出这条是「正在进行的训练」，不是一条历史记录。
            Row()
              .width(6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(PrototypeTokens.ACCENT)
            Text(this.resumeExerciseName())
              .fontFamily('Noto Sans SC')
              .fontSize(14)
              // 视觉审查 P1：限制系统字号放大（胶囊高 68 固定，动作名放大后会挤走右侧计时）
              .maxFontScale(FontTokens.MAX_SCALE)
              .fontWeight(FontWeight.Bold)
              .fontColor(PrototypeTokens.TEXT_HI)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          // 组数降到中性色：accent 只留给「时间在走」和「整场进度」，
          // 三个数字同色会互相抢注意力（信息有主次，层才立得住）。
          Text(this.resumeSetProgress())
            .fontFamily('Geist Mono')
            .fontSize(12)
            // 视觉审查 P1：限制系统字号放大（同一条胶囊的固定高度）
            .maxFontScale(FontTokens.MAX_SCALE)
            .fontWeight(FontWeight.Bold)
            .fontColor(PrototypeTokens.WHITE_A70)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        // 中：已经练了多久（训练页右上角同口径 mm:ss）。
        // 固定宽度 + 居中：秒数每跳一次不会把左右两栏推来推去。
        Text(this.resumeElapsedClock())
          .fontFamily('Geist Mono')
          .fontSize(22)
          // 视觉审查 P1：限制系统字号放大（宽度钉死 88，mm:ss 放大即被裁）
          .maxFontScale(FontTokens.MAX_SCALE)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.ACCENT)
          .maxLines(1)
          .textAlign(TextAlign.Center)
          .width(88)

        // 右：整场还剩多少（环给比例、环内数字给精确值）
        this.resumeRing()
      }
      .width('100%')
      .height(68)
      .padding({ left: 14, right: 14 })
      // 顶部一层极淡的品牌色微光过渡到卡面纯色：让这条浮起来，而不是一块平的中性色块。
      // 用 accent 的低透明度叠在 surface 上，不引入新色值（#AARRGGBB，0x14 ≈ 8%）。
      .linearGradient({ angle: 180, colors: [['#1450ECA7', 0], [RESUME_BAR_SURFACE, 0.6]] })
      .borderRadius(20)
      .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
      .shadow({ radius: 24, color: '#7A000000', offsetX: 0, offsetY: 10 })
      .accessibilityText('继续上次训练：' + this.resumeExerciseName() + '，' +
        this.resumeSetProgress() + '，已训练 ' + this.resumeElapsedClock())
      // 点按收束：胶囊压扁下沉淡出，与随后的页面推入连成一拍。
      // 不是「按了没反应突然换屏」——110ms 足够让眼睛把两次变化接成一次。
      .scale({ x: 1 - 0.03 * this.resumeBarSink, y: 1 - 0.08 * this.resumeBarSink })
      .opacity(1 - 0.55 * this.resumeBarSink)
      .translate({ y: 6 * this.resumeBarSink })
      .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
      .onClick(() => {
        this.sinkResumeBarAndOpen()
      })
    }
    .width('100%')
    .padding({ left: 18, right: 18, bottom: 10 })
    // 出现/消失：自底栏方向上浮 28 + 缩放回弹 + 淡入。
    // 从训练页收起回来时，胶囊「长」出来而不是硬切上来，接住上一个动作的注意力。
    .transition(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ y: 28 }))
        .combine(TransitionEffect.scale({ x: 0.92, y: 0.92, centerX: '50%', centerY: '100%' }))
        .animation({ duration: MotionTokens.DURATION_ENTER, curve: MotionTokens.EASE_ENTER_CURVE })
    )
  }

  /** 右端环形全场进度：环角度 = 完成比例，环内给精确数字（3/12 单行）。 */
  @Builder
  private resumeRing() {
    Stack({ alignContent: Alignment.Center }) {
      Progress({
        value: this.homeState.activeDraftCompletedSets,
        total: this.resumeRingTotal(),
        type: ProgressType.Ring
      })
        .width(46)
        .height(46)
        .color(PrototypeTokens.ACCENT)
        .backgroundColor(PrototypeTokens.WHITE_A08)
        .style({ strokeWidth: 3 })
      Text(this.homeState.activeDraftCompletedSets.toString() + '/' +
        this.homeState.activeDraftTotalSets.toString())
        .fontFamily('Geist Mono')
        .fontSize(10)
        .fontWeight(FontWeight.Bold)
        .fontColor(PrototypeTokens.ACCENT)
        // 视觉审查 P1：限制系统字号放大（环径 46 固定，环内数字放大即溢出环外）
        .maxFontScale(FontTokens.MAX_SCALE)
    }
    .width(46)
    .height(46)
  }

  /** Progress 的 total 不能为 0：无草稿总组数时给 1，环退化为空环而不是报错。 */
  private resumeRingTotal(): number {
    return this.homeState.activeDraftTotalSets > 0 ? this.homeState.activeDraftTotalSets : 1
  }

  private resumeExerciseName(): string {
    return this.homeState.activeDraftExerciseName.length > 0
      ? this.homeState.activeDraftExerciseName
      : '训练进行中'
  }

  /** 左栏第二行：「2 / 4」——第几组 / 本动作共几组；练满时停在 4 / 4。 */
  private resumeSetProgress(): string {
    const completed: number = this.homeState.activeDraftExerciseCompleted
    const target: number = this.homeState.activeDraftExerciseTarget
    if (target <= 0) {
      // 旧草稿拿不到动作组数：退回全局计数，不显示一个假的 x / 0
      return '已做 ' + this.homeState.activeDraftCompletedSets.toString() + ' 组'
    }
    const currentSet: number = completed >= target ? target : completed + 1
    return currentSet.toString() + ' / ' + target.toString()
  }

  /**
   * 中栏：已训练时长，与训练页右上角同一格式（mm:ss）。
   *
   * 数值每次 build 时从 homeState.activeDraftStartedAt 墙钟派生（不存秒数快照），
   * 与训练页 `elapsed += 1` 的增量计数**同源不同机制**：两边都锚定草稿 startedAt，
   * 但增量会随 1s delay 抖动累积、后台挂起时冻结，墙钟派生不会。
   * 因此长时间后台挂起后两处读数会短暂分歧，回到训练页时以训练页自身计数为准。
   */
  private resumeElapsedClock(): string {
    return this.formatElapsedClock(this.elapsedSecondsNow(this.draftClockTick))
  }

  /**
   * 从 startedAt 墙钟派生已训练秒数。
   *
   * [clockTick] 不参与算术，只作为「现在变了」的显式依赖传进来——`draftClockTick`
   * 每跳一次都会让 build 重跑，本方法随之重新求值，秒数因此自己走。
   * `startedAt <= 0`（旧草稿/异常写入）退化为 0：宁可显示 00:00，也不显示 (now - 0) 的天文数字。
   */
  private elapsedSecondsNow(clockTick: number): number {
    const startedAt: number = this.homeState.activeDraftStartedAt
    if (startedAt <= 0 || clockTick < 0) {
      return 0
    }
    const seconds: number = Math.floor((Date.now() - startedAt) / 1000)
    return seconds > 0 ? seconds : 0
  }

  /** 首页重读：草稿是否存在只有读完后才知道，所以完成后同步计时器。 */
  private refreshHome(context: Context): void {
    this.homeState.refresh(context).then(() => {
      this.syncElapsedClockTimer()
    })
  }

  /**
   * 按当前状态启停每秒计时器（幂等）：只有「页面在前台 + 首页读到有效 startedAt」才运行，
   * 其余情况一律清掉——不能让一个不存在的胶囊留一条常驻 timer。
   */
  private syncElapsedClockTimer(): void {
    const needed: boolean = this.pageVisible && this.homeState.activeDraftStartedAt > 0
    if (!needed) {
      this.stopElapsedClockTimer()
      return
    }
    if (this.elapsedClockTimer !== -1) {
      return
    }
    this.elapsedClockTimer = setInterval(() => {
      if (!this.pageVisible || this.homeState.activeDraftStartedAt <= 0) {
        // 兜底自清理：草稿在两次 sync 之间被清空（如训练完成/写盘）时不必等外部再调一次。
        this.stopElapsedClockTimer()
        return
      }
      // 只 bump 节拍：秒数由 build 期的 resumeElapsedClock 从 startedAt 现算。
      this.draftClockTick = this.draftClockTick + 1
    }, 1000)
  }

  private stopElapsedClockTimer(): void {
    if (this.elapsedClockTimer !== -1) {
      clearInterval(this.elapsedClockTimer)
      this.elapsedClockTimer = -1
    }
  }

  /** 与训练页顶栏同一格式：mm:ss，两位补零（总时长超过 99 分钟时分钟位自然变宽）。 */
  private formatElapsedClock(totalSeconds: number): string {
    const minutes: number = Math.floor(totalSeconds / 60)
    const seconds: number = totalSeconds % 60
    const mm: string = minutes < 10 ? '0' + minutes.toString() : minutes.toString()
    const ss: string = seconds < 10 ? '0' + seconds.toString() : seconds.toString()
    return mm + ':' + ss
  }

  /** 点按胶囊：先收束 110ms 再进训练页，让「按下」与「换页」连成一拍。 */
  private sinkResumeBarAndOpen(): void {
    this.getUIContext().animateTo({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION }, () => {
      this.resumeBarSink = 1
    })
    setTimeout(() => {
      this.resumeBarSink = 0
      this.openActiveWorkout()
    }, MotionTokens.DURATION_PRESS)
  }

  @Builder
  private contentViewport() {
    Stack() {
      Column() {
        HomeContent({
          state: this.homeState,
          onStartWorkout: () => {
            this.showWeightGate = true
          },
          // 续练：不带 preview 参数进训练页，训练页会自己从草稿恢复进度与计时。
          // 与「开始训练」分开是因为它不该过体重 gate——gate 是开新一场前的记账。
          onResumeWorkout: () => {
            this.openActiveWorkout()
          },
          // 首练卡主 CTA：不走体重 gate、不开预览，直接进训练页（进页即静默启用计划）。
          onStartFirstWorkout: () => {
            this.enterFirstWorkout()
          },
          onOpenPreview: () => {
            this.showPreview = true
          }
        })
      }
      .width('100%')
      .height('100%')
      .visibility(this.isVisible(PencilTabKey.HOME))
      .zIndex(this.layer(PencilTabKey.HOME))
      .opacity(this.tabAlpha(PencilTabKey.HOME))
      .hitTestBehavior(this.tabHitTest(PencilTabKey.HOME))

      Column() {
        PlanContent({ state: this.planState })
      }
      .width('100%')
      .height('100%')
      .visibility(this.isVisible(PencilTabKey.PLAN))
      .zIndex(this.layer(PencilTabKey.PLAN))
      .opacity(this.tabAlpha(PencilTabKey.PLAN))
      .hitTestBehavior(this.tabHitTest(PencilTabKey.PLAN))

      Column() {
        ReviewContent({
          reloadToken: this.reviewReloadToken,
          onChromeCollapsed: (collapsed: boolean) => {
            this.tabBarCollapsed = collapsed
          }
        })
      }
      .width('100%')
      .height('100%')
      .visibility(this.isVisible(PencilTabKey.REVIEW))
      .zIndex(this.layer(PencilTabKey.REVIEW))
      .opacity(this.tabAlpha(PencilTabKey.REVIEW))
      .hitTestBehavior(this.tabHitTest(PencilTabKey.REVIEW))

      Column() {
        ProfileContent({ state: this.profileState })
      }
      .width('100%')
      .height('100%')
      .visibility(this.isVisible(PencilTabKey.PROFILE))
      .zIndex(this.layer(PencilTabKey.PROFILE))
      .opacity(this.tabAlpha(PencilTabKey.PROFILE))
      .hitTestBehavior(this.tabHitTest(PencilTabKey.PROFILE))
    }
    .width('100%')
    .height('100%')
    // Tab 换页的交叉淡入只作用在各页自己的 opacity 上（见 playTabCrossFade），
    // 视口这一层不做位移/缩放/透明度变换；底栏与悬浮条不跟着动——
    // 导航是“常驻的”，不该跟着内容一起淡。
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // v5：内容铺满整屏，**穿到胶囊下方**（与安卓 `FtApp` 同构）。
      // 旧写法把底栏当同列兄弟 + contentViewport 用 layoutWeight(1)，内容区被提前缩短，
      // 胶囊上方会留一条永远到不了的死区。底部留白改由各内容组件按 `DOCK_INSET` 自补。
      Column() {
        this.contentViewport()
      }
      .width('100%')
      .height('100%')

      // 底栏 scrim（2026-12-27 可见性反馈，与安卓 FtApp 同几何同色阶）：
      // 内容滚入底栏区先被页面底色渐变压暗（高 132、透明 → 页色 45% → 页色 88%），
      // 胶囊（不透明度已提 0.82）再浮在其上。纯装饰不拦截触摸，与底栏同收起。
      Column()
        .width('100%')
        .height((this.tabBarCollapsed || this.showWeightGate) ? 0 : 132)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['rgba(15,15,15,0)', 0],
            ['rgba(15,15,15,0.45)', 0.55],
            ['rgba(15,15,15,0.88)', 1]
          ]
        })
        .hitTestBehavior(HitTestMode.Transparent)
        .animation({ duration: MotionTokens.DURATION_OVERLAY, curve: MotionTokens.EASE_PANEL })

      // 底栏：浮层贴底，收起时高度归零 + 裁剪（等价于旧版「整列缩掉」的观感）。
      Column() {
        BottomTabBar({
          currentKey: $currentTab,
          workoutAction: () => {
            // 中央训练键与首页「开始训练」同一入口语义：先记体重再进预览。
            this.showWeightGate = true
          }
        })
      }
      .width('100%')
      // 体重 gate 打开时收起主导航栏：面板贴底，底栏必须让位
      .height((this.tabBarCollapsed || this.showWeightGate) ? 0 : NavMetrics.WORKOUT_SIZE + NavMetrics.BOTTOM_INSET + SpacingTokens.SM)
      .clip(true)
      .animation({ duration: MotionTokens.DURATION_OVERLAY, curve: MotionTokens.EASE_PANEL })

      // 训练进行中的悬浮入口：贴在底栏上方，跨 Tab 常驻。
      // 与首页卡片内的「继续训练」CTA 不冲突：那个随内容滚动会移出视口，
      // 而「有一场没做完的训练」是需要持续可见的状态，不能滚走就消失。
      // 底栏上沿的浮层：条款提示在上、训练悬浮条在下，两者可同时出现（互不重叠）。
      if (this.privacyNoticeVisible || this.hasActiveDraft()) {
        Column() {
          if (this.privacyNoticeVisible) {
            Column() {
              this.privacyNoticeBar()
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
            Row()
              .height(10)
          }
          if (this.hasActiveDraft()) {
            this.resumeWorkoutBar()
          }
          Row()
            .height(this.tabBarHeight() + 10)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        // 空白区域不拦截触摸：否则整屏内容（含底栏与 Tab 内容）都点不动
        .hitTestBehavior(HitTestMode.Transparent)
      }

      // 体重记录 gate：压在预览覆盖层之下（先记体重，确认后才开预览）。
      if (this.showWeightGate) {
        WeightRecordDialog({
          onCancel: () => {
            this.showWeightGate = false
          },
          onConfirmed: () => {
            this.showWeightGate = false
            this.showPreview = true
          }
        })
      }

      if (this.showPreview) {
        // 训练预览「缩放弹出」：遮罩淡入 + 内容 0.92 → 1 缩放淡入（关闭时反向）。
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#000000')
          .opacity(0.6)
          .transition(TransitionEffect.OPACITY.animation({
            duration: MotionTokens.DURATION_MODAL_SCRIM,
            curve: MotionTokens.EASE_MOTION
          }))

        Column() {
          PencilPreviewContent({
            onRequestClose: () => {
              this.showPreview = false
            }
          })
        }
        .width('100%')
        .height('100%')
        .transition(
          // 缩放锚点钉在底边中点：贴底的「开始训练」按钮在转场全程位置不动，
          // 只有面板上半部向内收拢——旧的中心锚点会让按钮从内缩位置跳到落定位。
          TransitionEffect.scale({
            x: MotionTokens.MODAL_POP_SCALE,
            y: MotionTokens.MODAL_POP_SCALE,
            centerX: '50%',
            centerY: '100%'
          })
            .combine(TransitionEffect.OPACITY)
            .animation({ duration: MotionTokens.DURATION_MODAL_POP, curve: MotionTokens.EASE_PANEL })
        )
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PrototypeTokens.BG_INK)
  }
}
