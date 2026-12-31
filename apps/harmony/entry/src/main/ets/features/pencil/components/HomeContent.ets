/** HomeContent - 首页 Tab 界面体（供 PencilAppShell 与独立注册页复用）。 */
import { DOCK_INSET } from '../../../common/utils/NavBarGeometry'
import { ColorTokens, MotionTokens, RingTokens } from '../../../common/styles/DesignTokens'
import { Context } from '@kit.AbilityKit'
import { window } from '@kit.ArkUI'
import { HomeState, HomeWeekDayItem } from './states/HomeState'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'
import {
  FIRST_WORKOUT_MINUTES,
  FIRST_WORKOUT_MINUTES_UNIT,
  FIRST_WORKOUT_NOTE,
  FIRST_WORKOUT_STATUS,
  FIRST_WORKOUT_STATUS_COMPACT,
  FIRST_WORKOUT_TITLE,
  FirstWorkoutItem
} from '../../../shared/services/FirstWorkoutPlanService'
import { ButtonPress, ButtonVariant } from '../../../common/styles/ButtonPress'

/**
 * 首练卡切「紧凑态」的卡片宽度阈值（vp）。
 *
 * 卡片内宽 = 卡宽 − 左右 padding 36；设计稿的触发条件是「屏宽 < 360」，即内宽 < 328。
 * 这里直接量卡片实宽：336 − 36 = 300，与 320 屏（内宽 252）与 390 屏（内宽 322）
 * 两侧都留足余量，不会在阈值附近抖动。
 */
const FIRST_WORKOUT_COMPACT_WIDTH: number = 336

@Component
export struct HomeContent {
  // 由 PencilAppShell 传入：打开训练预览全模态。
  // 独立注册页 PencilHomePage 是立即 replaceUrl 到 AppShell 的薄壳，不传此回调。
  onOpenPreview?: () => void
  // 由 PencilAppShell 传入：「开始训练」先过体重记录 gate，确认后才开预览。
  // 与 onOpenPreview 分开，是因为「查看预览」不走 gate（语义是看，不是练）。
  onStartWorkout?: () => void
  // 由 PencilAppShell 传入：「继续训练」直接进训练页（不过预览、不过体重 gate）。
  // gate 的语义是「开始新一场前先记账」，续练不需要再记一次体重。
  onResumeWorkout?: () => void
  // 由 PencilAppShell 传入：首练卡主 CTA。与 onStartWorkout 分开是因为它不走体重 gate、
  // 也不开预览——语义是「现在就练」，直接进训练页（静默启用计划也由壳层在那里做）。
  onStartFirstWorkout?: () => void
  // 状态层：由 PencilAppShell 传入。数据态与装载已迁入 HomeState，此处只留 UI 交互态。
  @ObjectLink state: HomeState
  private static readonly CHINESE_FONT_FAMILY: string = 'Noto Sans SC'
  private static readonly NUMBER_FONT_FAMILY: string = 'Inter'
  /**
   * 主 CTA 的前景色（强调底上的深字）。
   *
   * 与安卓 `FtColor.onAccent2` 同值（#08110D）：两端主按钮的文字色必须是同一个值，
   * 否则同一颗按钮在两端会差一档亮度。收成命名常量是为了不在 `.fontColor()` 里写裸色值（DS-01）。
   */
  private static readonly CTA_TEXT_ON_ACCENT: string = '#08110D'
  @State private primaryPressed: boolean = false
  // 次操作（查看预览）按下态：6% 白面，不缩放（docs/ui/buttons.md §2）。
  @State private previewPressed: boolean = false
  @State private primaryFocused: boolean = false
  @State private previewFocused: boolean = false
  /** 首练卡实测宽度（vp，含卡片左右 padding）；0 = 尚未量到，按宽屏渲染。 */
  @State private firstWorkoutWidth: number = 0
  @State private topInsetVp: number = 0
  // 入场错峰：三块分别在 0 / 40 / 80ms 启动，各 320ms 上浮淡入。
  // 与 Android `HomeScreen.kt:114-135` 的 DURATION_ENTER / DURATION_STAGGER 同节奏。
  @State private headIn: number = 0
  @State private todayIn: number = 0
  @State private weekIn: number = 0
  // 环形进度补间的缓动值（0→1）。存「缓动后的完成度」而不是「缓动后的百分比」：
  // 目标百分比会随 state 刷新变化，显示值 = ringEased × 当前目标，动画结束后自动跟随最新数据。
  // 环是自绘 Canvas，内容不会随状态自动重画，故用 @Watch 把每帧的缓动值变化接到重绘上。
  @State @Watch('onRingTick') private ringEased: number = 0
  private ringTimer: number = -1
  private ringCtx: CanvasRenderingContext2D =
    new CanvasRenderingContext2D(new RenderingContextSettings(true))

  async aboutToAppear(): Promise<void> {
    await this.resolveTopInset()
    const context: Context | null = this.contextOrNull()
    if (context !== null) {
      await this.state.refresh(context)
    }
    this.playEntrance()
    this.playRingFill()
  }

  /**
   * 三块错峰上浮淡入。
   *
   * 用 `animateTo` 自带的 `delay` 而不是 `setTimeout`——后者要额外维护 timer 的生命周期
   * （项目约定「销毁时清理 timer/listener」），延迟进场这种一次性动效没必要引入清理负担。
   */
  private playEntrance(): void {
    const enter: number = MotionTokens.DURATION_ENTER
    const stagger: number = MotionTokens.DURATION_STAGGER
    // EASE_ENTER 是 CSS cubic-bezier 字符串（MotionTokens 底部的 string 版），animateTo 直接接受
    this.getUIContext().animateTo({ duration: enter, delay: 0, curve: MotionTokens.EASE_ENTER }, () => {
      this.headIn = 1
    })
    this.getUIContext().animateTo({ duration: enter, delay: stagger, curve: MotionTokens.EASE_ENTER }, () => {
      this.todayIn = 1
    })
    this.getUIContext().animateTo({ duration: enter, delay: stagger * 2, curve: MotionTokens.EASE_ENTER }, () => {
      this.weekIn = 1
    })
  }

  /**
   * 今日卡环形进度：环与中心数字用同一条曲线（EASE_ENTER）在 1200ms 内从 0 走到目标比例。
   *
   * 为什么不用 `animateTo`：`Progress.value` / `Text` 的内容是数据驱动的重绘属性，
   * 不参与属性动画插值（`animateTo` 只会把闭包前后的状态当两个离散快照）。
   * 因此这里逐帧求缓动值——环与数字读同一个 `ringEased`，「同步」由结构保证，而非两条动画的巧合。
   * 节奏与 Android `TodayRing` 的 `animateFloatAsState(DURATION_RING_FILL, EASE_ENTER)` 同值。
   */
  private playRingFill(): void {
    this.stopRingFill()
    const target: number = this.state.weeklyProgressPercent
    if (target <= 0) {
      // 无进度可画：直接置完成态（显示值仍是 0），不必空跑 1.2s 计时器。
      this.ringEased = 1
      return
    }
    const duration: number = MotionTokens.DURATION_RING_FILL
    // 与卡片入场同一错峰：等今日卡开始落位后再起画，避免环在卡片还透明时就画完。
    const delay: number = MotionTokens.DURATION_STAGGER
    const curve: ICurve = MotionTokens.EASE_ENTER_CURVE
    const startedAt: number = Date.now()
    this.ringEased = 0
    this.ringTimer = setInterval(() => {
      const elapsed: number = Date.now() - startedAt - delay
      if (elapsed <= 0) {
        return
      }
      const progress: number = elapsed >= duration ? 1 : elapsed / duration
      this.ringEased = curve.interpolate(progress)
      if (progress >= 1) {
        this.stopRingFill()
      }
    }, 16)
  }

  private stopRingFill(): void {
    if (this.ringTimer !== -1) {
      clearInterval(this.ringTimer)
      this.ringTimer = -1
    }
  }

  /** 环的每帧重绘入口：`ringEased` 变化即重画（Canvas 内容不会随状态自动更新）。 */
  private onRingTick(): void {
    this.drawRing()
  }

  /**
   * 环的分层绘制：玻璃包边 → 轨道 → 远晕 → 近晕 → 主弧。
   *
   * 全部读同一个 `fill`（`ringEased × 目标 / 100`），与中心数字同源——
   * 圆头弧的扫过角度与数字因此天然对应，不依赖两套动画的状态对齐。
   * 光晕用两层更宽的半透明圆弧衰减，而不是 blur：无 GPU 滤镜依赖，安卓侧可同构。
   */
  private drawRing(): void {
    const ctx: CanvasRenderingContext2D = this.ringCtx
    const size: number = RingTokens.SIZE
    const strokeW: number = RingTokens.STROKE
    const c: number = size / 2
    const r: number = (size - strokeW) / 2
    const raw: number = this.ringEased * this.state.weeklyProgressPercent / 100
    const fill: number = raw > 1 ? 1 : raw
    const done: boolean = fill >= RingTokens.DONE_ARC
    const start: number = -Math.PI / 2
    const full: number = Math.PI * 2
    ctx.clearRect(0, 0, size, size)
    ctx.lineCap = 'round'
    // 玻璃包边：环带内外各 1vp 极淡轮廓
    ctx.beginPath()
    ctx.arc(c, c, r, 0, full)
    ctx.lineWidth = RingTokens.GLASS_WIDTH
    ctx.strokeStyle = RingTokens.GLASS
    ctx.stroke()
    // 未完成轨道；达成后淡出，让闭环本身更亮
    ctx.beginPath()
    ctx.arc(c, c, r, 0, full)
    ctx.lineWidth = strokeW
    ctx.strokeStyle = done ? RingTokens.TRACK_DONE : RingTokens.TRACK
    ctx.stroke()
    if (fill < RingTokens.MIN_ARC) {
      // 圆头端帽在 0 附近会留下一个孤立圆点，低于阈值不画弧也不画光晕
      return
    }
    const end: number = start + full * fill
    ctx.beginPath()
    ctx.arc(c, c, r, start, end)
    ctx.lineWidth = RingTokens.GLOW_FAR_WIDTH
    ctx.strokeStyle = done ? RingTokens.GLOW_FAR_DONE : RingTokens.GLOW_FAR
    ctx.stroke()
    ctx.beginPath()
    ctx.arc(c, c, r, start, end)
    ctx.lineWidth = RingTokens.GLOW_NEAR_WIDTH
    ctx.strokeStyle = done ? RingTokens.GLOW_NEAR_DONE : RingTokens.GLOW_NEAR
    ctx.stroke()
    ctx.beginPath()
    ctx.arc(c, c, r, start, end)
    ctx.lineWidth = strokeW
    ctx.strokeStyle = PrototypeTokens.ACCENT
    ctx.stroke()
  }

  /** 中心数字的整数部分：与环共用同一个缓动值，取整显示。 */
  private ringIntegerText(): string {
    return Math.round(this.ringEased * this.state.weeklyProgressPercent).toString()
  }

  aboutToDisappear(): void {
    this.stopRingFill()
  }

  private contextOrNull(): Context | null {
    const host = this.getUIContext().getHostContext()
    return host === undefined || host === null ? null : host as Context
  }

  /** 打开训练预览全模态（由 PencilAppShell 提供）。未注入时静默不响应。 */
  private openPreview(): void {
    if (this.onOpenPreview !== undefined) {
      this.onOpenPreview()
    }
  }

  /** 开始训练：交给壳层的体重 gate。未注入 onStartWorkout 时回落为直接开预览。 */
  private startWorkout(): void {
    if (this.onStartWorkout !== undefined) {
      this.onStartWorkout()
      return
    }
    this.openPreview()
  }

  /** 继续上次未完成的训练：直接进训练页，由训练页自己从草稿恢复。 */
  private resumeWorkout(): void {
    if (this.onResumeWorkout !== undefined) {
      this.onResumeWorkout()
    }
  }

  /** 首练卡主 CTA：进训练页（静默启用计划由壳层在进入时做，不在首页写盘）。 */
  private startFirstWorkout(): void {
    if (this.onStartFirstWorkout !== undefined) {
      this.onStartFirstWorkout()
    }
  }

  /** 首练卡是否用紧凑态（时长并入状态行）。未量到宽度时按宽屏渲染。 */
  private isFirstWorkoutCompact(): boolean {
    return this.firstWorkoutWidth > 0 && this.firstWorkoutWidth < FIRST_WORKOUT_COMPACT_WIDTH
  }

  private async resolveTopInset(): Promise<void> {
    // 原型 .home-content 以屏幕顶为坐标原点（padding-top 53 已把状态栏含在内）；设备侧页面区域
    // 本身就落在状态栏之下，故须从 53 中扣掉状态栏高度，内容才会落在与原型相同的 53vp。
    const context: Context | null = this.contextOrNull()
    if (context === null) {
      return
    }
    try {
      const mainWindow: window.Window = await window.getLastWindow(context)
      const avoidArea: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
      this.topInsetVp = this.getUIContext().px2vp(avoidArea.topRect.height)
    } catch (e) {
      // 取不到安全区时按 0 处理，顶距回退为原型的 53vp
      this.topInsetVp = 0
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(PrototypeTokens.BG_INK)
      Column() {
        // 内容区必须可滚动：320vp 窄屏下首练卡比视口高，没有滚动时主 CTA 会永久压在
        // 浮层底栏后面（实测 320×533vp：CTA 在 1451–1571px，底栏顶边约 1285px，且页面
        // 完全不可滚动——不是「差一屏」，是点不到）。393vp 参考屏内容本来就放得下，
        // 加 Scroll 不改变它的观感。
        Scroll() {
          Column() {
            Column({ space: 5.4 }) {
              Text(this.state.currentDateText)
                .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
                .fontSize(12.7)
                .fontColor(PrototypeTokens.WHITE_A70)
                .fontWeight(FontWeight.Medium)
                .letterSpacing(0.127)
                .width('100%')
              Text(this.state.greetingText)
                .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
                .fontSize(36.3)
                .lineHeight(43.56)
                .fontWeight(FontWeight.Bold)
                .fontColor(PrototypeTokens.TEXT_HI)
                .width('100%')
            }
            .width('100%')
            .opacity(this.headIn)
            .translate({ y: (1 - this.headIn) * 8 })
            Row()
              .height(19)
            Column() {
              if (this.state.firstWorkoutVisible) {
                this.firstWorkoutCard()
              } else {
                this.todayCard()
              }
            }
            .width('100%')
            .opacity(this.todayIn)
            .translate({ y: (1 - this.todayIn) * 8 })
            Row()
              .height(16)
            Column() {
              this.weekPanel()
            }
            .width('100%')
            .opacity(this.weekIn)
            .translate({ y: (1 - this.weekIn) * 8 })
          }
          .width('100%')
          .padding({
            left: 16,
            right: 16,
            top: Math.max(53 - this.topInsetVp, 0),
            // 底栏是浮层（v5）：留白随内容滚动，最后一张卡片要能滚到胶囊上方。
            // 36 是人给的视觉留白，DOCK_INSET 让内容能掠过浮层（底栏实高 + 安全余量）。
            bottom: 36 + DOCK_INSET
          })
        }
        .layoutWeight(1)
        .width('100%')
        // 不画滚动条、不做边缘回弹：首页不是列表，滚动只是为了让窄屏能够到底。
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
      }
      .width('100%')
      .height('100%')
      .onVisibleAreaChange([0.0, 1.0], (isVisible: boolean, currentRatio: number) => {
        if (isVisible) {
          const ctx: Context | undefined = this.getUIContext().getHostContext()
          if (ctx !== undefined) {
            this.state.refresh(ctx)
          }
        }
      })
    }
    .width('100%')
    .height('100%')
  }
  @Builder
  private todayCard() {
    Column() {
      // 受光玻璃：原型 .today 的 `box-shadow: 0 1px 0 rgba(255,255,255,.05) inset` 是紧贴上边框
      // 内侧的那 1vp 高光。ArkUI 的 .shadow() 不支持 inset，故用一条 1vp 高光行来画。它必须落在
      // 外层 padding 之外才贴得住边框——只放进内容流会被推到 card_top+19vp（设备实测那里有一条
      // 原型没有的横线，而 card_top+1 处缺高光）。用 offset 把它上移 18vp 到边框内侧：布局位置
      // 不变（后续内容仍从 card_top+20vp 起），只改绘制位置。左右沿用 padding 的 18vp 避开圆角。
      Row()
        .width('100%')
        .height(1)
        .backgroundColor(PrototypeTokens.WHITE_A05_ALT)
        .offset({ x: 0, y: -18 })
      Row({ space: 14 }) {
        Column({ space: 8 }) {
          Text('\u4eca\u65e5\u8bad\u7ec3')
            .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
            .fontSize(12.7)
            .lineHeight(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(PrototypeTokens.ACCENT)
            .letterSpacing(0.762)
          Row({ space: 8 }) {
            Text(this.state.todayTitle)
              .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
              .fontSize(22)
              .lineHeight(24.64)
              .fontWeight(FontWeight.Bold)
              .fontColor(PrototypeTokens.TEXT_HI)
            Text('\u63a8\u8350')
              .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
              .fontSize(9)
              .lineHeight(10.8)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(0.18)
              .fontColor(PrototypeTokens.ACCENT)
              .backgroundColor(PrototypeTokens.ACCENT_A12)
              .border({ width: 1, color: '#2B50ECA7' })
              .borderRadius(999)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          }
          Text(this.state.todayMuscleText)
            .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
            .fontSize(12.7)
            .lineHeight(19)
            .fontColor(PrototypeTokens.WHITE_A62)
          Row({ space: 7 }) {
            Stack({ alignContent: Alignment.Center }) {
              Circle({ width: 12, height: 12 })
                .fill(PrototypeTokens.ACCENT_A12)
              Circle({ width: 6, height: 6 })
                .fill(PrototypeTokens.ACCENT)
            }
            .width(12)
            .height(12)
            Text(this.state.todayStatusText)
              .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
              .fontSize(10.9)
              .lineHeight(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(PrototypeTokens.WHITE_A54)
          }
          // 原型 .today-id .day 是 margin-top:9px，而 .label/.title-row/.muscle 都是 8px；
          // 外层 Column space:8 统一了间距，这里补回这 1vp。
          .margin({ top: 1 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Stack({ alignContent: Alignment.Center }) {
          // 原型 .today-ring .outer 的 `filter: drop-shadow(...)` 在浏览器实测渲染不出可见光晕
          // （环外沿起 12vp 内像素恒等于卡片底色），而 ArkUI `.shadow()` 会沿 96×96 矩形铺出方形光框——
          // 两者都不做，光晕改由自绘的双层半透明圆弧表达。
          // 环为自绘 Canvas：`ProgressType.Ring` 的 style 不含 `strokeRadius`（圆头端帽），
          // 平切端头正是这个环原先最显眼的廉价感来源；自绘后包边 / 光晕 / 圆头弧都由同一个 fill 求出。
          // Canvas 内容不随状态自动重画：首帧由 onReady 画，之后由 `@Watch('onRingTick')` 逐帧重绘。
          Canvas(this.ringCtx)
            .width(RingTokens.SIZE)
            .height(RingTokens.SIZE)
            .onReady(() => {
              this.drawRing()
            })
          Column()
            .width(78)
            .height(78)
            .borderRadius(39)
            // 受光玻璃：原型 .today-ring .inner 的 `radial-gradient(120% 120% at 50% 0%, rgba(255,255,255,.06), transparent 52%), var(--ring-inner)`——
            // 内圈顶部受光。小圆内用纵向线性渐变近似该径向顶光。
            .linearGradient({
              angle: 180,
              colors: [
                [PrototypeTokens.WHITE_A06, 0],
                ['#000D1117', 0.52],
                [PrototypeTokens.BG_RING_INNER, 1]
              ]
            })
            .border({ width: 1, color: RingTokens.INNER_BORDER })
            .shadow({ radius: 16, color: 'rgba(0,0,0,0.32)', offsetX: 0, offsetY: 6 })
          Column({ space: 2 }) {
            // 读数分两级：整数保持 19sp Bold 承担读数，`%` 降到 11sp 半透明，不再和数字抢同一层级
            Row({ space: 1 }) {
              Text(this.ringIntegerText())
                .fontFamily(HomeContent.NUMBER_FONT_FAMILY)
                .fontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor(PrototypeTokens.TEXT_HI)
                .letterSpacing(-0.38)
              Text('%')
                .fontFamily(HomeContent.NUMBER_FONT_FAMILY)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(PrototypeTokens.TEXT_HI)
                .opacity(0.72)
                .margin({ bottom: 1.5 })
            }
            .alignItems(VerticalAlign.Bottom)
            Text('\u672c\u5468\u8fdb\u5ea6')
              .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
              .fontSize(9.5)
              .fontColor(PrototypeTokens.WHITE_A54)
          }
          .alignItems(HorizontalAlign.Center)
        }
        .width(96)
        .height(96)
        .margin({ top: 4 })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Top)
      Row()
        .height(18)
      Row()
        .width('100%')
        .height(1)
        .linearGradient({ angle: 90, colors: [[PrototypeTokens.WHITE_A00, 0], ['#21FFFFFF', 0.5], [PrototypeTokens.WHITE_A00, 1]] })
      Row()
        .height(16)
      Row({ space: 10 }) {
        this.metric('dumbbell', '\u52a8\u4f5c\u6570', '\u4e2a\u52a8\u4f5c')
        this.metric('clock-3', '\u9884\u8ba1\u7528\u65f6', '\u5206\u949f')
        this.metric('target', '\u76ee\u6807\u808c\u7fa4', '\u4e2a\u808c\u7fa4')
      }
      .width('100%')
      Row()
        .height(16)
      // 接续态：收起训练后回到首页，主 CTA 换成「继续训练」+ 一行进度说明。
      // 用的是同一颗按钮（同样的 accent 底与平面按压），不新增第二个视觉语汇。
      if (this.state.activeDraftCompletedSets > 0) {
        // 只报组数：时长由底栏上方的悬浮胶囊承载（那里用训练页同款 mm:ss），
        // CTA 在一张卡片里，重复一份时长只会挤掉组数。
        Text('未完成 · 已做 ' + this.state.activeDraftCompletedSets.toString() + '/' +
          this.state.activeDraftTotalSets.toString() + ' 组')
          .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
          .fontSize(11)
          .fontColor(PrototypeTokens.ACCENT)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ bottom: 6 })
      }
      Button(this.state.activeDraftCompletedSets > 0 ? '继续训练' : '\u5f00\u59cb\u8bad\u7ec3')
        .width('100%')
        .height(40)
        .fontSize(13.6)
        .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
        .fontWeight(FontWeight.Bold)
        .fontColor(HomeContent.CTA_TEXT_ON_ACCENT)
        .backgroundColor(ButtonPress.face(ButtonVariant.Primary, this.primaryPressed))
        .borderRadius(20)
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.primaryPressed = true
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.primaryPressed = false
          }
        })
        // 平面按压（docs/ui/buttons.md）：按下换 #45C9A1 面 + scale .99
        .scale({
          x: ButtonPress.swellScaleX(ButtonVariant.Primary, this.primaryPressed, true, 40),
          y: ButtonPress.swellScaleY(ButtonVariant.Primary, this.primaryPressed, true, 40)
        })
        .animation({ duration: ButtonPress.DURATION, curve: ButtonPress.EASE })
        // 获焦：2vp 外圈 accent 30%（触屏不触发，键盘/TV 生效）
        .outline({ width: this.primaryFocused ? 2 : 0, color: ColorTokens.BUTTON_FOCUS_RING, radius: 22 })
        .onFocus(() => {
          this.primaryFocused = true
        })
        .onBlur(() => {
          this.primaryFocused = false
        })
        .padding(0)
        .onClick(() => {
          if (this.state.activeDraftCompletedSets > 0) {
            this.resumeWorkout()
          } else {
            this.startWorkout()
          }
        })
      Row()
        .height(8)
      Button('\u67e5\u770b\u9884\u89c8')
        .width('100%')
        .height(40)
        .fontSize(13.6)
        .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
        .fontWeight(FontWeight.Medium)
        .fontColor(ButtonPress.label(ButtonVariant.Secondary, false))
        .backgroundColor(ButtonPress.face(ButtonVariant.Secondary, this.previewPressed))
        .borderRadius(20)
        .padding(0)
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.previewPressed = true
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.previewPressed = false
          }
        })
        .animation({ duration: ButtonPress.DURATION, curve: ButtonPress.EASE })
        // 获焦：2vp 外圈 accent 30%（触屏不触发，键盘/TV 生效）
        .outline({ width: this.previewFocused ? 2 : 0, color: ColorTokens.BUTTON_FOCUS_RING, radius: 22 })
        .onFocus(() => {
          this.previewFocused = true
        })
        .onBlur(() => {
          this.previewFocused = false
        })
        .onClick(() => {
          this.openPreview()
        })
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 19, bottom: 18 })
    .backgroundColor(ColorTokens.SURFACE_LEVEL_CARD)
    .borderRadius(26)
    .shadow({ radius: 44, color: 'rgba(0,0,0,0.24)', offsetX: 0, offsetY: 22 })
  }

  /**
   * 首练空态卡（新账号首屏）：4 个徒手动作为主、主 CTA 直接进训练页。
   *
   * 与 `todayCard()` 同卡位、同容器样式（padding 19/18/18/18、WHITE_A03 底、radius 26、
   * WHITE_A10 1px 边、shadow 22/44/24%），只有卡内结构不同：
   * 三格指标位换成动作表，环形进度位换成「20 / 分钟」。
   *
   * 只实现设计稿的「全新用户」一态：另一个「有草稿」态在当前实现下不可达——
   * `HomeState.applyEmptyState()` 会清草稿展示态，而且按 D5 进训练页时就静默启用计划，
   * 回到首页已经不是空态了。写了就是死代码。
   */
  @Builder
  private firstWorkoutCard() {
    Column() {
      Row()
        .width('100%')
        .height(1)
        .backgroundColor(PrototypeTokens.WHITE_A05_ALT)
        .offset({ x: 0, y: -18 })
      Row({ space: 12 }) {
        Column({ space: 8 }) {
          Text('\u4eca\u65e5\u8bad\u7ec3')
            .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
            .fontSize(12.7)
            .lineHeight(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(PrototypeTokens.ACCENT)
            .letterSpacing(0.762)
          // 标题必须单行：320 / 1.3× 下「今天练这个」+ 徽章共 ~191vp，卡内宽 252vp 仍有余量。
          Row({ space: 8 }) {
            Text(FIRST_WORKOUT_TITLE)
              .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
              .fontSize(22)
              .lineHeight(24.64)
              .fontWeight(FontWeight.Bold)
              .fontColor(PrototypeTokens.TEXT_HI)
              .maxLines(1)
            Text('\u63a8\u8350')
              .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
              .fontSize(9)
              .lineHeight(10.8)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(0.18)
              .fontColor(PrototypeTokens.ACCENT)
              .backgroundColor(PrototypeTokens.ACCENT_A12)
              .border({ width: 1, color: '#2B50ECA7' })
              .borderRadius(999)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          }
          Text(this.state.firstWorkoutMuscleText)
            .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
            .fontSize(12.7)
            .lineHeight(19)
            .fontColor(PrototypeTokens.WHITE_A62)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row({ space: 7 }) {
            Stack({ alignContent: Alignment.Center }) {
              Circle({ width: 12, height: 12 })
                .fill(PrototypeTokens.ACCENT_A12)
              Circle({ width: 6, height: 6 })
                .fill(PrototypeTokens.ACCENT)
            }
            .width(12)
            .height(12)
            // 窄屏 / 大字号时时长并入本行；不强写 maxLines —— 宁可折成两行也不截断。
            Text(this.isFirstWorkoutCompact() ? FIRST_WORKOUT_STATUS_COMPACT : FIRST_WORKOUT_STATUS)
              .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
              .fontSize(10.9)
              .lineHeight(16)
              .fontWeight(FontWeight.Medium)
              // 对比度：WHITE_A54（5.0:1）。不得降回 WHITE_A40（3.2:1）。
              .fontColor(PrototypeTokens.WHITE_A54)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          // 原型 .today-id .day 是 margin-top:9px，其余为 8px：补回这 1vp。
          .margin({ top: 1 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (!this.isFirstWorkoutCompact()) {
          Column() {
            Text(FIRST_WORKOUT_MINUTES)
              .fontFamily(HomeContent.NUMBER_FONT_FAMILY)
              .fontSize(26)
              .lineHeight(28)
              .fontWeight(FontWeight.Bold)
              .fontColor(PrototypeTokens.TEXT_HI)
            Text(FIRST_WORKOUT_MINUTES_UNIT)
              .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
              .fontSize(9.5)
              .lineHeight(13)
              .fontColor(PrototypeTokens.WHITE_A54)
          }
          .alignItems(HorizontalAlign.End)
          .margin({ top: 2 })
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Top)
      Row()
        .height(14)
      // 动作表：名称 / 组数 / 肌群。名称列 layoutWeight(1) + 单行，肌群右对齐——
      // 不写死「肌群列 86vp」：该宽度是 390 下的排版值，在 320 / 1.3× 下会把名称挤掉，
      // 而「无截断」是硬判据。右对齐已足够让四行的肌群对齐。
      ForEach(this.state.firstWorkoutItems, (item: FirstWorkoutItem, index: number) => {
        this.firstWorkoutRow(item, index)
      }, (item: FirstWorkoutItem) => item.name)
      Row()
        .height(12)
      Text(FIRST_WORKOUT_NOTE)
        .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
        .fontSize(10.9)
        .lineHeight(16)
        // 对比度：WHITE_A54（5.0:1），与 docs/visual-audit-2026-11.md 的 P1 口径一致。
        .fontColor(PrototypeTokens.WHITE_A54)
        .width('100%')
      Row()
        .height(14)
      Button('\u5f00\u59cb\u8bad\u7ec3')
        .width('100%')
        .height(40)
        .fontSize(13.6)
        .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
        .fontWeight(FontWeight.Bold)
        .fontColor(HomeContent.CTA_TEXT_ON_ACCENT)
        .backgroundColor(ButtonPress.face(ButtonVariant.Primary, this.primaryPressed))
        .borderRadius(20)
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.primaryPressed = true
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.primaryPressed = false
          }
        })
        // 平面按压（docs/ui/buttons.md）：按下换 #45C9A1 面 + scale .99
        .scale({
          x: ButtonPress.swellScaleX(ButtonVariant.Primary, this.primaryPressed, true, 40),
          y: ButtonPress.swellScaleY(ButtonVariant.Primary, this.primaryPressed, true, 40)
        })
        .animation({ duration: ButtonPress.DURATION, curve: ButtonPress.EASE })
        // 获焦：2vp 外圈 accent 30%（触屏不触发，键盘/TV 生效）
        .outline({ width: this.primaryFocused ? 2 : 0, color: ColorTokens.BUTTON_FOCUS_RING, radius: 22 })
        .onFocus(() => {
          this.primaryFocused = true
        })
        .onBlur(() => {
          this.primaryFocused = false
        })
        .padding(0)
        .onClick(() => {
          this.startFirstWorkout()
        })
      Row()
        .height(8)
      Button('\u67e5\u770b\u9884\u89c8')
        .width('100%')
        .height(40)
        .fontSize(13.6)
        .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
        .fontWeight(FontWeight.Medium)
        .fontColor(ButtonPress.label(ButtonVariant.Secondary, false))
        .backgroundColor(ButtonPress.face(ButtonVariant.Secondary, this.previewPressed))
        .borderRadius(20)
        .padding(0)
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.previewPressed = true
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.previewPressed = false
          }
        })
        .animation({ duration: ButtonPress.DURATION, curve: ButtonPress.EASE })
        // 获焦：2vp 外圈 accent 30%（触屏不触发，键盘/TV 生效）
        .outline({ width: this.previewFocused ? 2 : 0, color: ColorTokens.BUTTON_FOCUS_RING, radius: 22 })
        .onFocus(() => {
          this.previewFocused = true
        })
        .onBlur(() => {
          this.previewFocused = false
        })
        .onClick(() => {
          this.openPreview()
        })
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 19, bottom: 18 })
    .backgroundColor(ColorTokens.SURFACE_LEVEL_CARD)
    .borderRadius(26)
    .shadow({ radius: 44, color: 'rgba(0,0,0,0.24)', offsetX: 0, offsetY: 22 })
    // 量宽度算紧凑态：阈值见 FIRST_WORKOUT_COMPACT_WIDTH 的注释。
    .onAreaChange((oldArea: Area, newArea: Area) => {
      const width: number = Number(newArea.width)
      if (width > 0 && Math.abs(width - this.firstWorkoutWidth) > 0.5) {
        this.firstWorkoutWidth = width
      }
    })
  }

  /** 首练卡动作表的一行：名称（单行）/ 组数 / 肌群（右对齐），行高 30，行间 6% 白分隔线。 */
  @Builder
  private firstWorkoutRow(item: FirstWorkoutItem, index: number) {
    Column() {
      if (index > 0) {
        Row()
          .width('100%')
          .height(1)
          .backgroundColor(PrototypeTokens.WHITE_A06)
      }
      Row({ space: 8 }) {
        Text(item.name)
          .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
          .fontSize(13.6)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
          .maxLines(1)
          .layoutWeight(1)
        Text(item.setsText)
          .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.ACCENT)
          .maxLines(1)
        Text(item.muscleText)
          .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
          .fontSize(11)
          .fontColor(PrototypeTokens.WHITE_A54)
          .maxLines(1)
          .textAlign(TextAlign.End)
          .width(56)
      }
      .width('100%')
      .height(30)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }


  @Builder
  private weekPanel() {
    Column() {
      Row() {
        Column({ space: 2 }) {
          Text('\u672c\u5468\u8282\u594f')
            .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
            .fontSize(14.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(PrototypeTokens.TEXT_HI)
            .height(22)
          Text('\u5468\u4e00\u2014\u5468\u65e5')
            .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
            .fontSize(10)
            .fontColor(PrototypeTokens.WHITE_A40)
            .height(16)
        }
        Text(this.state.weeklyTrainedCount.toString() + ' / ' + this.state.weeklyPlannedDays.toString() + ' 次')
          .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.ACCENT)
          .height(20)
          .translate({ y: 2 })
      }
      .width('100%')
      .height(40)
      .justifyContent(FlexAlign.SpaceBetween)
      Row()
        .height(18)
      Row({ space: 7 }) {
        ForEach(this.state.weekDays, (item: HomeWeekDayItem) => {
          this.weekDay(item.label, item.dateText, item.isTrained)
        }, (item: HomeWeekDayItem) => item.dateText + '_' + item.label)
      }
      .width('100%')
      .height(78)
    }
    .width('100%')
    .height(168)
    .padding(16)
    .backgroundColor(ColorTokens.SURFACE_LEVEL_CARD)
    .borderRadius(28)
    .shadow({ radius: 36, color: '#24000000', offsetX: 0, offsetY: 18 })
  }

  @Builder
  private metric(iconName: string, label: string, note: string) {
    Column({ space: 5 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (iconName === 'dumbbell') {
          // 原型 <symbol id="i-dumbbell">：5 条 1.8 描边的杠铃线段。
          // 不能用 .fillColor()——它连填充一起改成强调色，未显式 fill="none" 的 path 会被填成实心色块。
          Image($rawfile('pencil-home-metric-dumbbell.svg'))
            .width(20)
            .height(20)
        } else if (iconName === 'clock-3') {
          // 原型 <symbol id="i-clock">：r=8.5 描边圆 + 指针。
          Image($rawfile('pencil-home-metric-clock-3.svg'))
            .width(20)
            .height(20)
        } else {
          // 原型 <symbol id="i-target">：r=8.5 / 4.6 / 1.2 三同心圆，描边 1.8。
          // 24 viewBox 显示到 20vp → 外径 14.17vp、中径 7.67vp、线宽 1.5vp。
          Stack({ alignContent: Alignment.Center }) {
            Circle({ width: 14.17, height: 14.17 })
              .fill(Color.Transparent)
              .stroke(PrototypeTokens.ACCENT)
              .strokeWidth(1.5)
            Circle({ width: 7.67, height: 7.67 })
              .fill(Color.Transparent)
              .stroke(PrototypeTokens.ACCENT)
              .strokeWidth(1.5)
            Circle({ width: 2, height: 2 })
              .fill(PrototypeTokens.ACCENT)
          }
          .width(20)
          .height(20)
        }
      }
      .width(38)
      .height(38)
      .borderRadius(12)
      .backgroundColor(PrototypeTokens.ACCENT_A07)
      .border({ width: 1, color: PrototypeTokens.ACCENT_A12 })
      .margin({ bottom: 2 })
      Text(label)
        .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
        .fontSize(9.8)
        .fontColor(PrototypeTokens.WHITE_A62)
        .width('100%')
        .height(15)
        .textAlign(TextAlign.Center)
      // 数值必须在这里直接读 @State：若放到调用点的实参表达式里
      // （this.metric(a, b, this.todayXxx.toString(), c)），ArkUI 不会把该实参表达式登记为依赖，
      // 这三个数字会永远停在首次渲染的值（设备实测：state 已是 5/3/45，界面长期显示 0）。
      Text(this.state.metricValue(iconName))
        .fontFamily(HomeContent.NUMBER_FONT_FAMILY)
        .fontSize(26)
        .lineHeight(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(PrototypeTokens.TEXT_HI)
        .letterSpacing(-0.52)
        .width('100%')
        .height(26)
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(note)
        .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
        .fontSize(8.8)
        .fontColor(PrototypeTokens.WHITE_A54)
        .width('100%')
        .height(15)
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private weekDay(day: string, date: string, active: boolean) {
    Column({ space: 8 }) {
      Text(day)
        .fontFamily(HomeContent.CHINESE_FONT_FAMILY)
        .fontSize(10)
        .fontWeight(600)
        .fontColor(active ? PrototypeTokens.TEXT_HI : PrototypeTokens.WHITE_A62)
        .height(14)
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(34)
          .height(34)
          .borderRadius(17)
          .backgroundColor(active ? PrototypeTokens.ACCENT : PrototypeTokens.WHITE_A06)
          .border({ width: 1, color: active ? PrototypeTokens.ACCENT : PrototypeTokens.WHITE_A08 })
          // 受光玻璃：原型 .week-day.active .dot 第一层 `0 0 0 4px var(--accent-12)` 外圈光晕
          .shadow({ radius: active ? 4 : 0, color: active ? PrototypeTokens.ACCENT_A12 : 'rgba(0,0,0,0)', offsetX: 0, offsetY: 0 })
          // 原型 .dot 的 `transition: background/border-color/box-shadow .18s ease`
          .animation({ duration: MotionTokens.DURATION_COLOR_BASE, curve: MotionTokens.EASE_MOTION })
        if (active) {
          // 原型 .dot::after：11×6 的 border-left+border-bottom 旋转 -45° 的对勾（2px 描边）。
          // 不用 ArkUI Path——其 commands 坐标此处按物理像素解释（width/height 却是 vp），
          // 在 3.38 密度下对勾只有 17×13px 且偏向左上、退化成黑块；改用 SVG 资源，尺寸随 vp 正确缩放。
          Image($rawfile('pencil-home-check.svg'))
            .width(13)
            .height(9)
        }
      }
      .width(34)
      .height(34)
      // 受光玻璃：原型 .week-day.active .dot 第二层 `0 5px 12px rgba(0,0,0,.24)` 下缘投影
      .shadow({
        radius: active ? 12 : 0,
        color: active ? PrototypeTokens.BLACK_A24 : 'rgba(0,0,0,0)',
        offsetX: 0,
        offsetY: active ? 5 : 0
      })
      Text(date)
        .fontFamily(HomeContent.NUMBER_FONT_FAMILY)
        .fontSize(10)
        .fontWeight(600)
        .fontColor(active ? PrototypeTokens.ACCENT : PrototypeTokens.WHITE_A54)
        .height(14)
    }
    .layoutWeight(1)
    .height(78)
    .alignItems(HorizontalAlign.Center)
  }
}

