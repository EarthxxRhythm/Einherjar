/**
 * ReviewWeightGoalCard —— 回顾页「体重与目标」卡 + 目标体重设置弹窗。
 *
 * 拆自 ReviewContent.ets（:2312 卡片、:2556 目标输入弹窗）。
 * 责任边界：目标值（`goalWeight`，kg 基准）、输入文本、错误态与越界抖动全部留在
 * ReviewContent——本组件是受控展示层，只上抛「打开 / 按键 / 输入 / 取消 / 保存」。
 * 体重折线画布随卡搬入：首帧由 `onReady` 画，之后由父组件 bump `revision`（@Watch）重绘，
 * 与拆分前 `drawWeightChart()` 的调用点一一对应；绘制坐标与量程公式一行未改。
 */
import { LengthMetricsUnit } from '@kit.ArkUI'
import { MotionTokens, ColorTokens } from '../../../../common/styles/DesignTokens'
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'
import { REVIEW_LABEL3, REVIEW_MODAL_SURFACE, REVIEW_INPUT_SURFACE } from './ReviewChartPalette'

/** 体重折线上的一点（绘图区局部坐标，x 12–330、y 16–100）。 */
export interface WeightChartPoint {
  x: number
  y: number
}

/** 目标弹窗遮罩底（原为 `goalModal` 内的裸字面量，值未改，提为命名常量以过 DS-01）。 */
const GOAL_SCRIM_FILL: string = '#9E040608'

@Component
export struct ReviewWeightGoalCard {
  /** 头部按钮文案：已设置 → 「目标 65 kg」，未设置 → 「设置目标」。 */
  @Prop goalLabel: string = ''
  /** 头部按钮按压态（父持有，跨帧一致）。 */
  @Prop goalPressed: boolean = false
  /** 卡底当前体重文本（含单位）。 */
  @Prop currentText: string = ''
  /** 卡底「较上月」文本。 */
  @Prop deltaText: string = ''
  /** 折线点（由真实体重周趋势派生）；空 = 无记录，只画网格底。 */
  @Prop points: WeightChartPoint[] = []
  /** 目标线在绘图区的 y；`-1` = 不画线。 */
  @Prop lineY: number = -1
  /** 重绘信号：父在每次数据装载 / 目标保存后 +1。 */
  @Prop @Watch('onRevisionChanged') revision: number = 0

  /** 点头部按钮：由父打开弹窗（父持有 `showGoalModal` 与输入初值）。 */
  onOpenGoal: () => void = (): void => {}
  /** 按钮按压态变化上抛。 */
  onPressChange: (pressed: boolean) => void = (pressed: boolean): void => {}

  private wgSettings: RenderingContextSettings = new RenderingContextSettings(true)
  private wgContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wgSettings, LengthMetricsUnit.PX)

  onRevisionChanged(): void {
    this.drawWeightChart()
  }

  private drawWeightChart(): void {
    const ctx: CanvasRenderingContext2D = this.wgContext
    // ctx 以 LengthMetricsUnit.PX 构造：ctx.width/height 与绘制坐标同为物理像素。
    const width: number = ctx.width
    const height: number = ctx.height
    if (width <= 0 || height <= 0) {
      return
    }
    ctx.clearRect(0, 0, width, height)
    const scaleX: number = width / 342
    const scaleY: number = height / 132
    ctx.save()
    ctx.scale(scaleX, scaleY)
    // 四条网格线先画，且不受「有无数据」影响：安卓同款——空态图卡保留坐标系，
    // 否则整块区域是纯空白，看起来像渲染失败。
    ctx.strokeStyle = 'rgba(255,255,255,0.06)'
    ctx.lineWidth = 1
    const gridRows: number[] = [16, 44, 72, 100]
    for (let index = 0; index < gridRows.length; index++) {
      ctx.beginPath()
      ctx.moveTo(12, gridRows[index])
      ctx.lineTo(330, gridRows[index])
      ctx.stroke()
    }
    // 无体重记录 → 只画网格底，不画折线（不再展示原型样例曲线）。
    const points: WeightChartPoint[] = this.points
    if (points.length === 0) {
      // 提前返回前必须 restore，否则 save/restore 栈每次重绘都多压一层。
      ctx.restore()
      return
    }
    // 目标线：仅在「已设置目标且在折线量程内」时绘制（由父组件的 goalLineY 判定）。
    const goalY: number = this.lineY
    if (goalY >= 0) {
      ctx.strokeStyle = 'rgba(255,255,255,0.32)'
      ctx.setLineDash([4, 4])
      ctx.beginPath()
      ctx.moveTo(12, goalY)
      ctx.lineTo(330, goalY)
      ctx.stroke()
      ctx.setLineDash([])
    }
    ctx.fillStyle = 'rgba(80,236,167,0.12)'
    ctx.beginPath()
    ctx.moveTo(12, 120)
    for (let index = 0; index < points.length; index++) {
      ctx.lineTo(points[index].x, points[index].y)
    }
    ctx.lineTo(330, 120)
    ctx.closePath()
    ctx.fill()
    ctx.strokeStyle = PrototypeTokens.ACCENT
    ctx.lineWidth = 2.5
    ctx.lineCap = 'round'
    ctx.lineJoin = 'round'
    ctx.beginPath()
    ctx.moveTo(points[0].x, points[0].y)
    for (let index = 1; index < points.length; index++) {
      ctx.lineTo(points[index].x, points[index].y)
    }
    ctx.stroke()
    ctx.fillStyle = PrototypeTokens.ACCENT
    for (let index = 0; index < points.length; index++) {
      ctx.beginPath()
      ctx.arc(points[index].x, points[index].y, 3, 0, Math.PI * 2)
      ctx.fill()
    }
    ctx.restore()
  }

  build() {
    Column() {
      Row() {
        Text('体重与目标')
          .fontFamily('Noto Sans SC')
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
        Text(this.goalLabel)
          .fontFamily('Inter')
          .fontSize(13)
          // 与安卓 `.wg-goal` 一致：`natural(13f, 600)` + `letterSpacing 0.13`（原型 .01em × 13px）。
          .fontWeight(600)
          .letterSpacing(0.13)
          .fontColor(PrototypeTokens.ACCENT)
          .height(36)
          .padding({ left: 14, right: 14 })
          .backgroundColor(PrototypeTokens.ACCENT_A10)
          .borderRadius(999)
          .border({ width: 1, color: '#6150ECA7' })
          .onClick(() => {
            this.onOpenGoal()
          })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.onPressChange(true)
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.onPressChange(false)
            }
          })
          .scale({
            x: this.goalPressed ? MotionTokens.PRESS_SEGMENT : 1,
            y: this.goalPressed ? MotionTokens.PRESS_SEGMENT : 1
          })
          .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      // 与安卓对齐：标题到曲线总间距 6（原为标题底距 14 + Canvas 上距 6 = 20）。
      .margin({ bottom: 0 })

      Canvas(this.wgContext)
        .width('100%')
        .aspectRatio(342 / 132)
        .onReady(() => {
          this.drawWeightChart()
        })
        .margin({ top: 6 })

      Row() {
        Row() {
          Text('当前')
            .fontFamily('Noto Sans SC')
            .fontSize(12)
            .fontColor(REVIEW_LABEL3)
          Text(this.currentText)
            .fontFamily('Noto Sans SC')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(PrototypeTokens.TEXT_HI)
            .margin({ left: 4 })
        }
        Text(this.deltaText)
          .fontFamily('Inter')
          .fontSize(12)
          .fontColor(REVIEW_LABEL3)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Bottom)
      .margin({ top: 8 })
    }
    .width('100%')
    .padding(16.3)
    .backgroundColor(PrototypeTokens.WHITE_A03)
    .borderRadius(25.4)
    .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
  }
}

/**
 * 目标体重输入弹窗（全屏遮罩 + 居中面板）。
 *
 * 输入文本 / 错误提示 / 抖动偏移都是父的 @State，经 props 下发、经回调回写——
 * 本 SDK 的 ArkTS 编译器不认 `$` 双向绑定语法（实测 `Cannot find name '$this'`），
 * 故用受控写法，理由与 `bindSheet` 那处一致。
 */
@Component
export struct ReviewWeightGoalModal {
  @Prop inputText: string = ''
  @Prop errorText: string = ''
  @Prop shakeOffset: number = 0
  /** 当前显示单位标签（kg / lb）。 */
  @Prop unitLabel: string = ''

  onInputChange: (value: string) => void = (value: string): void => {}
  onCancel: () => void = (): void => {}
  onSave: () => void = (): void => {}

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(GOAL_SCRIM_FILL)
        .transition(
          TransitionEffect.OPACITY
            .animation({ duration: MotionTokens.DURATION_MODAL_SCRIM, curve: MotionTokens.EASE_MOTION })
        )
        .onClick(() => {
          this.onCancel()
        })
      Column() {
        Text('设置体重目标')
          .fontFamily('Noto Sans SC')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
          .width('100%')
        Text('输入你的目标体重，更新曲线上的目标线。')
          .fontFamily('Noto Sans SC')
          .fontSize(12)
          .fontColor(PrototypeTokens.WHITE_A54)
          .margin({ top: 6 })
          .width('100%')
        Row({ space: 10 }) {
          TextInput({ text: this.inputText, placeholder: '例 65' })
            .type(InputType.NUMBER_DECIMAL)
            .fontFamily('Inter')
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(PrototypeTokens.TEXT_HI)
            .placeholderColor('#4DFFFFFF')
            .placeholderFont({ size: 20, weight: FontWeight.Medium })
            .backgroundColor(PrototypeTokens.TRANSPARENT)
            .layoutWeight(1)
            .height(40)
            .onChange((value: string) => {
              this.onInputChange(value)
            })
          Text(this.unitLabel)
            .fontFamily('Noto Sans SC')
            .fontSize(13)
            .fontColor(PrototypeTokens.WHITE_A54)
        }
        .margin({ top: 16 })
        // 与安卓对齐：输入行净高 48（安卓是 24 行高 + 上下 12 内边距）。
        // 这里 TextInput 已固定 40，故再补 4+4。
        .padding({ left: 14, right: 14, top: 4, bottom: 4 })
        .backgroundColor(this.errorText.length > 0 ? ColorTokens.FIELD_ERROR_FILL : REVIEW_INPUT_SURFACE)
        .borderRadius(14)
        .border({ width: 1, color: this.errorText.length > 0 ? ColorTokens.FIELD_ERROR_BORDER : PrototypeTokens.WHITE_A10 })
        .translate({ x: this.shakeOffset })
        if (this.errorText.length > 0) {
          Text(this.errorText)
            .fontFamily('Noto Sans SC')
            .fontSize(12)
            .fontColor(ColorTokens.FIELD_ERROR_TEXT)
            .width('100%')
            .margin({ top: 8 })
        }
        Row({ space: 10 }) {
          Text('取消')
            .fontFamily('Noto Sans SC')
            .fontSize(13)
            // 与安卓 `ModalButton` 一致：`FtType.natural(13f, 600)`，不是 500。
            .fontWeight(600)
            .fontColor(PrototypeTokens.WHITE_A70)
            .height(40)
            .padding({ left: 16, right: 16 })
            .backgroundColor(PrototypeTokens.WHITE_A06)
            .borderRadius(999)
            .onClick(() => {
              this.onCancel()
            })
          Text('保存')
            .fontFamily('Noto Sans SC')
            .fontSize(13)
            // 与安卓 `ModalButton` 一致：`FtType.natural(13f, 600)`，不是 500。
            .fontWeight(600)
            .fontColor(PrototypeTokens.TEXT_ON_ACCENT)
            .height(40)
            .padding({ left: 16, right: 16 })
            .backgroundColor(PrototypeTokens.ACCENT)
            .borderRadius(999)
            .onClick(() => {
              this.onSave()
            })
        }
        .justifyContent(FlexAlign.End)
        .margin({ top: 18 })
        .width('100%')
      }
      // 与安卓对齐：可视面板宽 272 = `widthIn(max 320)` 再内缩左右 24。
      // 安卓那 24 是画在 `clip/background` 之前的 Modifier padding；ArkUI 的 padding
      // 不会缩进背景，所以直接把换算结果写成 maxWidth，避免多套一层容器。
      .width('100%')
      .constraintSize({ maxWidth: 272 })
      .padding(20)
      .backgroundColor(REVIEW_MODAL_SURFACE)
      .borderRadius(22)
      .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
      // 弹层进场：遮罩先淡入（160ms），卡片 200ms 从 0.96 缩放到 1 落位。
      // 此前这里是条件挂载的硬切——打开/关闭都是瞬间出现与消失。
      .transition(
        TransitionEffect.OPACITY
          .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
          .animation({ duration: MotionTokens.DURATION_MODAL_POP, curve: MotionTokens.EASE_PANEL })
      )
    }
    .width('100%')
    .height('100%')
  }
}
