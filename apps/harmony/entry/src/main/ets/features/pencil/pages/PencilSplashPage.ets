/** PencilSplashPage —— FitTracker Splash 原型页。功能 #27 */
import { AppRoutes } from '../../../app/AppRoutes'
import { ColorTokens } from '../../../common/styles/DesignTokens'
import { StartupDecision } from '../../../app/AppState'
import LaunchRequestStore from '../../../app/LaunchRequestStore'
import SessionManager from '../../../common/services/SessionManager'
import GoalRepository from '../../../shared/services/GoalRepository'
import { bundleManager, Context } from '@kit.AbilityKit'
import { AnimatorResult, window } from '@kit.ArkUI'
import { text } from '@kit.ArkGraphics2D'
import DeviceSeedService from '../../../shared/services/DeviceSeedService'
import CloudEnvironment from '../../../common/services/CloudEnvironment'
import { NavMotionGuard } from '../../../common/utils/NavMotionGuard'
import { SplashFrame, SplashRingGeometry, SplashRingTimeline } from './SplashRingTimeline'

@Entry
@Component
struct PencilSplashPage {

  /** 品名淡入不透明度（animator 逐帧驱动，终帧为 1，与静态版一致）。 */
  @State nameOpacity: number = 0
  @State subOpacity: number = 0

  private ringSettings: RenderingContextSettings = new RenderingContextSettings(true)
  private ringContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.ringSettings)
  private animator: AnimatorResult | null = null
  private canvasReady: boolean = false
  private reduceMotion: boolean = false
  /** animator 创建失败时置 true：直接终帧且不强制等待，启动链不被动效拖住。 */
  private animationWaived: boolean = false
  private startedAtMs: number = 0
  private currentFrame: SplashFrame = SplashRingTimeline.frameAt(0, false)

  private contextOrNull(): Context | null {
    const host = this.getUIContext().getHostContext()
    return host === undefined || host === null ? null : host as Context
  }

  private loadDesignFonts(): void {
    const fontCollection: text.FontCollection = text.FontCollection.getGlobalInstance()
    fontCollection.loadFontSync('Noto Sans SC', $rawfile('fonts/NotoSansSC-Variable.ttf'))
    fontCollection.loadFontSync('Inter', $rawfile('fonts/Inter-Variable.ttf'))
    fontCollection.loadFontSync('Geist Mono', $rawfile('fonts/GeistMono-Variable.ttf'))
  }

  private async useSafeWindowLayout(context: Context): Promise<void> {
    const mainWindow: window.Window = await window.getLastWindow(context)
    await mainWindow.setWindowLayoutFullScreen(false)
  }

  /** 测试模式门禁：仅 debug 构建（appInfo.debug=true）的包接受测试启动参数；release 包忽略。 */
  private isDebuggablePackage(): boolean {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION)
      return info.appInfo.debug
    } catch (e) {
      return false
    }
  }

  /**
   * 启动环标描绘动效（与 session/goal 检查并行，互不阻塞）。
   * 减动效沿用仓库既有判定 NavMotionGuard.reduceMotion（HarmonyOS 无系统
   * 「减少动画」公开读取接口，见该文件注释）：直接终帧、不启动 animator。
   */
  private startRingAnimation(): void {
    this.reduceMotion = NavMotionGuard.reduceMotion
    this.startedAtMs = Date.now()
    this.applyFrame(0)
    if (this.reduceMotion) {
      return
    }
    try {
      const animator: AnimatorResult = this.getUIContext().createAnimator({
        duration: SplashRingTimeline.TOTAL_MS,
        easing: 'linear',
        delay: 0,
        fill: 'forwards',
        direction: 'normal',
        iterations: 1,
        begin: 0,
        end: SplashRingTimeline.TOTAL_MS
      })
      animator.onFrame = (value: number): void => {
        this.applyFrame(value)
      }
      animator.onFinish = (): void => {
        this.applyFrame(SplashRingTimeline.TOTAL_MS)
      }
      this.animator = animator
      animator.play()
    } catch (error) {
      // 动效只是装饰：创建失败就停在终帧并豁免最短展示，绝不挡启动链。
      this.animationWaived = true
      this.applyFrame(SplashRingTimeline.TOTAL_MS)
    }
  }

  /** 把 elapsedMs 时刻的帧参数落到品名不透明度与 Canvas。 */
  private applyFrame(elapsedMs: number): void {
    const frame: SplashFrame = SplashRingTimeline.frameAt(elapsedMs, this.reduceMotion)
    this.currentFrame = frame
    this.nameOpacity = frame.nameOpacity
    this.subOpacity = frame.subOpacity
    this.drawRing()
  }

  /**
   * 按 SVG 几何重绘环标（参数见 SplashRingGeometry 与 fittracker-logo-ring.svg 对照）：
   * -45° 起顺时针描绘 ringSweepDeg（终帧 270°），圆头线帽；圆点在弧顶按 dotScale 缩放。
   */
  private drawRing(): void {
    if (!this.canvasReady) {
      return
    }
    const ctx: CanvasRenderingContext2D = this.ringContext
    const frame: SplashFrame = this.currentFrame
    ctx.clearRect(0, 0, SplashRingGeometry.CANVAS_SIZE, SplashRingGeometry.CANVAS_SIZE)
    if (frame.ringSweepDeg > 0) {
      ctx.beginPath()
      ctx.arc(
        SplashRingGeometry.CENTER,
        SplashRingGeometry.CENTER,
        SplashRingGeometry.ARC_RADIUS,
        SplashRingGeometry.START_ANGLE_RAD,
        SplashRingGeometry.START_ANGLE_RAD + frame.ringSweepDeg * Math.PI / 180,
        false
      )
      ctx.strokeStyle = SplashRingGeometry.COLOR
      ctx.lineWidth = SplashRingGeometry.STROKE_WIDTH
      ctx.lineCap = 'round'
      ctx.stroke()
    }
    if (frame.dotScale > 0) {
      ctx.beginPath()
      ctx.arc(
        SplashRingGeometry.CENTER,
        SplashRingGeometry.DOT_CENTER_Y,
        SplashRingGeometry.DOT_RADIUS * frame.dotScale,
        0,
        Math.PI * 2,
        false
      )
      ctx.fillStyle = SplashRingGeometry.COLOR
      ctx.fill()
    }
  }

  private sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout((): void => {
        resolve()
      }, ms)
    })
  }

  /**
   * 跳转门控：检查与动画并行，跳转取较晚者（最短展示 750ms 封顶）。
   * 检查慢于动画时 remaining 为 0，页面停在终帧不循环、立即跳转；
   * 减动效不强制等待。isFallback 为 context 为空兜底分支：
   * 原有 700ms 延迟与最短展示取较晚者，不叠加。
   */
  private async waitBeforeNavigate(isFallback: boolean): Promise<void> {
    const elapsedMs: number = Date.now() - this.startedAtMs
    let waitMs: number = 0
    if (this.animationWaived) {
      waitMs = isFallback ? Math.max(0, SplashRingTimeline.FALLBACK_MS - elapsedMs) : 0
    } else if (isFallback) {
      waitMs = SplashRingTimeline.fallbackWaitMs(elapsedMs, this.reduceMotion)
    } else {
      waitMs = SplashRingTimeline.remainingWaitMs(elapsedMs, this.reduceMotion)
    }
    if (waitMs > 0) {
      await this.sleep(waitMs)
    }
  }

  @Builder
  private buildBrandMark() {
    // A 极简环标：环外径 108。Canvas 边长 117.82（108 * 24 / 22，与静态版
    // Image 尺寸一致），占位 Stack 按 108 外径计，Canvas 以 -4.91 偏移使
    // 环外缘与占位盒重合、中心对齐；终帧与静态 SVG 版逐值一致。
    Stack({ alignContent: Alignment.TopStart }) {
      Canvas(this.ringContext)
        .width(SplashRingGeometry.CANVAS_SIZE)
        .height(SplashRingGeometry.CANVAS_SIZE)
        .position({
          x: -SplashRingGeometry.CANVAS_OFFSET,
          y: -SplashRingGeometry.CANVAS_OFFSET
        })
        .onReady((): void => {
          this.canvasReady = true
          this.drawRing()
        })
    }
    .width(108)
    .height(108)
  }

  async aboutToAppear(): Promise<void> {
    // 动效先行启动，与下面的 session/goal 检查并行；跳转由 waitBeforeNavigate 门控。
    this.startRingAnimation()
    this.loadDesignFonts()
    const context = this.contextOrNull()
    try {
      if (context !== null) {
        // 测试模式（`--ps testMode=sandbox`，仅 debug 包）：跳过真实登录验证，整体切沙盒模式
        const testMode: string = await LaunchRequestStore.consumePendingTestMode(context)
        if (testMode === 'sandbox' && this.isDebuggablePackage()) {
          CloudEnvironment.setModeForTesting(testMode)
        }
        const seedKey: string = await LaunchRequestStore.consumePendingDebugSeedKey(context)
        if (seedKey.length > 0) {
          await DeviceSeedService.applyNamedSeed(context, seedKey)
        }
      }
      // 强制登录门槛（PRD 3.1）：未登录 → 登录页；已登录按目标状态分流主壳/目标设置。
      if (context !== null) {
        await this.useSafeWindowLayout(context)
        const hasValidSession: boolean = await SessionManager.isLoggedIn(context)
        const hasGoal: boolean = hasValidSession ? await GoalRepository.hasSavedGoal(context) : false
        const route: string = StartupDecision.getInitialRoute(hasValidSession, hasGoal)
        await this.waitBeforeNavigate(false)
        this.getUIContext().getRouter().replaceUrl({
          url: route
        })
        return
      }
      // context 为空兜底：原有 700ms 后去 Welcome，与最短展示取较晚者（不叠加）。
      await this.waitBeforeNavigate(true)
      this.getUIContext().getRouter().replaceUrl({ url: AppRoutes.WELCOME })
    } catch (error) {
      // 启动链任一环节失败都必须完成一次路由，否则启动页会永久停留（白屏）。
      // 登录态无法确认时按「未登录」处理落到登录页：登录页的 aboutToAppear 会重新初始化
      // 云环境、并按需续跑被中断的第三方登录（resumeThirdPartyIfPending）。
      await this.waitBeforeNavigate(false)
      this.getUIContext().getRouter().replaceUrl({ url: AppRoutes.LOGIN })
    }
  }

  aboutToDisappear(): void {
    const animator: AnimatorResult | null = this.animator
    if (animator !== null) {
      animator.cancel()
      this.animator = null
    }
  }

  build() {
    // A 极简环标（390x844 候选）：纯色底 #0F0F0F，环标外径 108，
    // 下方 30 到「菲特」36 Bold #F5F7FA（lineHeight 43），
    // 其下 7 到「FITTRACKER」11、字距 3.2、#6F7C87。
    // 候选（390x844）环心 y=368；整体垂直居中时环心 y=375.5，故品牌块整体上移 7.5：
    // Column 底部 padding 15 使居中内容区高减 15、居中点上移 7.5（等效 translate y=-7.5）。
    // 动效（750ms 封顶）：环 0→270° 描绘、圆点弹出、品名淡入，终帧与静态版一致；
    // 无标语/副标语/页脚/CTA/光晕/同心圆。
    Column() {
      this.buildBrandMark()

      Text('菲特')
        .fontFamily('Noto Sans SC')
        .fontSize(36)
        .fontWeight(FontWeight.Bold)
        .lineHeight(43)
        .fontColor('#F5F7FA')
        .textAlign(TextAlign.Center)
        .opacity(this.nameOpacity)
        .margin({ top: 30 })

      Text('FITTRACKER')
        .fontFamily('Noto Sans SC')
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .lineHeight(13)
        .letterSpacing(3.2)
        .fontColor('#6F7C87')
        .textAlign(TextAlign.Center)
        .opacity(this.subOpacity)
        // letterSpacing 对行尾字符也生效，左补偿一个字距使字形视觉居中
        .margin({ top: 7, left: 3.2 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ bottom: 15 })
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ColorTokens.SURFACE_LEVEL_PAGE)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
