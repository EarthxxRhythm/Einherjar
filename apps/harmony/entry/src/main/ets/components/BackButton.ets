/**
 * BackButton —— 压栈页统一返回按钮（双端同值规格，安卓同名组件同规格）。
 *
 * 规格（2026-12-29 X 式左箭头，用户反馈太大了同日缩小）：无底、无边、
 * 无容器、无真模糊，只有一枚左箭头 ←。箭头长 17vp（点位相对 44 触控盒
 * 中心：杆 (+8.5, 0) → 尖 (-8.5, 0)，箭头头 (-2.4, -6.1) → (-8.5, 0) →
 * (-2.4, +6.1)），描边 2.0vp 圆头圆角，纯白。彩色封面上靠柔投影保对比：
 * 同字形下移 1vp 先画三层黑色描边衰减（线宽 4.6/3.3/2.0、黑 12%/18%/35%）；
 * 深色页上黑投影融进底色、不可见，故双背景共用同一画法、不做场景分支。
 * 安卓侧同参数 Canvas 重绘。
 * 触控盒 44×44 不变；按下内收 MotionTokens.PRESS_BACK（0.94）、
 * MotionTokens.DURATION_PRESS（120ms）；accessibilityText 统一「返回」。
 *
 * 只抽按钮、不抽顶栏：各页顶栏布局/标题居中不一，布局仍归页面，返回行为经
 * onBack 回调原样注入（handleBack / leavePage / goBack 零触碰）。
 * 例外不走本组件：Active 收起（chevron-down）、Preview 右上 × 关闭、弹窗关闭钮。
 *
 * 箭头用 Canvas 按规格几何自绘（同 PencilSplashPage 环标 Canvas 先例）。
 */
import { MotionTokens } from '../common/styles/DesignTokens'

@Component
export struct BackButton {
  onBack?: () => void
  @State private pressed: boolean = false
  private arrowSettings: RenderingContextSettings = new RenderingContextSettings(true)
  private arrowContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.arrowSettings)

  private drawArrow(): void {
    const ctx: CanvasRenderingContext2D = this.arrowContext
    const cx: number = 22
    const cy: number = 22
    const halfLen: number = 8.5
    const head: number = 6.1
    ctx.clearRect(0, 0, 44, 44)
    ctx.lineCap = 'round'
    ctx.lineJoin = 'round'
    // 柔投影（封面保对比）：下移 1vp、三层黑描边衰减近似模糊，与安卓同值。
    const shadowLayers: number[][] = [[4.6, 0.12], [3.3, 0.18], [2.0, 0.35]]
    for (let i: number = 0; i < shadowLayers.length; i++) {
      ctx.beginPath()
      ctx.moveTo(cx + halfLen, cy + 1)
      ctx.lineTo(cx - halfLen, cy + 1)
      ctx.lineTo(cx - halfLen + head, cy - head + 1)
      ctx.moveTo(cx - halfLen, cy + 1)
      ctx.lineTo(cx - halfLen + head, cy + head + 1)
      ctx.strokeStyle = `rgba(0,0,0,${shadowLayers[i][1]})`
      ctx.lineWidth = shadowLayers[i][0]
      ctx.stroke()
    }
    ctx.beginPath()
    ctx.moveTo(cx + halfLen, cy)
    ctx.lineTo(cx - halfLen, cy)
    ctx.lineTo(cx - halfLen + head, cy - head)
    ctx.moveTo(cx - halfLen, cy)
    ctx.lineTo(cx - halfLen + head, cy + head)
    ctx.strokeStyle = '#FFFFFF'
    ctx.lineWidth = 2.0
    ctx.stroke()
  }

  build() {
    Canvas(this.arrowContext)
      .width(44)
      .height(44)
      .onReady((): void => {
        this.drawArrow()
      })
      .scale({
        x: this.pressed ? MotionTokens.PRESS_BACK : 1,
        y: this.pressed ? MotionTokens.PRESS_BACK : 1
      })
      .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
      .accessibilityText('返回')
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressed = true
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressed = false
        }
      })
      .onClick(() => {
        this.onBack?.()
      })
  }
}
