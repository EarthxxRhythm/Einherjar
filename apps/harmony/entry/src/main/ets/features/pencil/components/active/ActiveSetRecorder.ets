/**
 * ActiveSetRecorder - 「记录本组」弹层（组录入面板）。
 *
 * 从 ActiveContent 拆出：只承担组次录入的展示与按压态，值由调用方经 @Prop 传入、
 * 动作经回调上抛。草稿生命周期、训练状态机一律不进入本组件。
 *
 * 按压态（closePressed / completePressed / minusPressed / plusPressed）原为父组件的
 * @State，但只在弹层内部读写，故内移为本组件 @State——视觉与行为逐值不变。
 */
import { FontTokens, MotionTokens } from '../../../../common/styles/DesignTokens'
import { MotionIntent } from '../../../../common/styles/MotionIntent'
import { DuTokens } from '../../../../common/styles/DuTokens'
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'
import { WeightUnit } from '../../../../common/services/UserProfileService'
import { weightUnitLabel } from '../../../../common/utils/WeightUtils'

/** 弹层遮罩底色（原实现的内联值，视觉不动）。 */
const SCRIM_MODAL: string = '#030606B8'
/**
 * 弹层面板底色。
 *
 * 对齐首页「本周节奏」卡：那张卡是「页底 #0B0F13 + 3.1% 白(#08FFFFFF)」叠出的中性玻璃面，
 * 等效合成色即 #13161A。此处直接用该不透明色——弹窗底下是半透明蒙层，若照搬半透明白会把
 * 下页内容透进面板（已实测）。
 */
const PANEL_SOLID: string = '#13161A'

@Component
export struct ActiveSetRecorder {
  /** 当前动作名（标题第二行与副标题共用）。 */
  @Prop exerciseLabel: string = ''
  /** 本组组号（动作内 1 起）。 */
  @Prop setNumber: number = 1
  /** 展示单位；重量输入步进与单位标签按它换算。 */
  @Prop displayUnit: WeightUnit
  /** 当前输入重量的展示值（已按单位换算、取整）。 */
  @Prop weightDisplay: number = 0
  /** 当前输入次数。 */
  @Prop reps: number = 0

  /** 关闭弹层（× 或点遮罩）。 */
  onClose: () => void = (): void => {}
  /** 完成本组。 */
  onComplete: () => void = (): void => {}
  /** 重量步进（显示单位下 ±1）。 */
  onWeightDelta: (delta: number) => void = (delta: number): void => {}
  /** 次数步进 ±1。 */
  onRepsDelta: (delta: number) => void = (delta: number): void => {}

  @State private closePressed: boolean = false
  @State private completePressed: boolean = false
  @State private minusPressed: boolean = false
  @State private plusPressed: boolean = false

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(SCRIM_MODAL)
        .transition(TransitionEffect.OPACITY.animation({ duration: MotionIntent.scrimDuration(), curve: MotionIntent.scrimCurve() }))

      Column() {
        Row() {
          Column() {
            Text('RECORD SET')
              .fontFamily('Geist Mono')
              .fontSize(10)
              .letterSpacing(0.8)
              .fontColor(PrototypeTokens.ACCENT)
              .margin({ bottom: 6 })
            Text('记录本组')
              .fontFamily('Noto Sans SC')
              .fontSize(22)
              // 视觉审查 P1：限制系统字号放大（弹层宽 342 固定，标题放大后与关闭键争宽）
              .maxFontScale(FontTokens.MAX_SCALE)
              .fontWeight(FontWeight.Bold)
              .fontColor(PrototypeTokens.TEXT_HI)
            Text(this.exerciseLabel + ' · 第 ' + this.setNumber.toString() + ' 组')
              .fontFamily('Noto Sans SC')
              .fontSize(13)
              .fontColor(PrototypeTokens.WHITE_A60)
              .margin({ top: 4 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Text('×')
            .fontFamily('HarmonyOS Sans')
            .fontSize(20)
            .lineHeight(36)
            .fontColor(PrototypeTokens.WHITE_A70)
            .width(36)
            .height(36)
            .textAlign(TextAlign.Center)
            .backgroundColor(PrototypeTokens.WHITE_A03)
            .borderRadius(18)
            .border({ width: 1, color: PrototypeTokens.WHITE_A08 })
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) {
                this.closePressed = true
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.closePressed = false
              }
            })
            .scale({ x: this.closePressed ? MotionTokens.PRESS_ICON : 1, y: this.closePressed ? MotionTokens.PRESS_ICON : 1 })
            .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
            .onClick(() => {
              this.onClose()
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        Row({ space: 12 }) {
          this.inputBox('重量', weightUnitLabel(this.displayUnit).toUpperCase(), this.weightDisplay, true)
          this.inputBox('次数', '8–10', this.reps, false)
        }
        .width('100%')
        .margin({ top: 18 })

        Button('完成本组')
          .width('100%')
          .height(50)
          .padding(0)
          .margin({ top: 16 })
          .fontFamily('Noto Sans SC')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_ON_ACCENT)
          .backgroundColor(PrototypeTokens.ACCENT)
          .borderRadius(16)
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.completePressed = true
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.completePressed = false
            }
          })
          // Duolingo 硬边厚底：完成本组是全页最高频操作，用物理厚度强化反馈
          .border({
            width: { bottom: this.completePressed ? 0 : DuTokens.PRESS_DEPTH },
            color: { bottom: PrototypeTokens.ACCENT_DEEP }
          })
          .translate({ y: this.completePressed ? DuTokens.PRESS_SHIFT : 0 })
          .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
          .onClick(() => {
            this.onComplete()
          })
      }
      .width(342)
      .padding(20)
      // 底色对齐首页「本周节奏」卡：那张卡是「页底 #0B0F13 + 3.1% 白(#08FFFFFF)」叠出的中性玻璃面，
      // 等效合成色即 #13161A，此处直接用该不透明色——弹窗底下是半透明蒙层，若照搬半透明白会把
      // 下页内容透进面板（已实测）。描边 #1AFFFFFF 与首页卡一致，未改动。
      .backgroundColor(PANEL_SOLID)
      .borderRadius(28)
      .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
      .shadow({ radius: 60, color: '#80000000', offsetX: 0, offsetY: 28 })
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 12 })).combine(TransitionEffect.scale({ x: 0.98, y: 0.98 })).animation({ duration: MotionTokens.DURATION_OVERLAY, curve: MotionTokens.EASE_MOTION }))
    }
    .width('100%')
    .height('100%')
    .onClick(() => {
      this.onClose()
    })
  }

  @Builder
  private inputBox(label: string, unit: string, value: number, isWeight: boolean) {
    Column({ space: 8 }) {
      Row() {
        Text(label)
          .fontFamily('Noto Sans SC')
          .fontSize(12)
          .fontColor(PrototypeTokens.WHITE_A60)
        Text(unit)
          .fontFamily('Geist Mono')
          .fontSize(10)
          .fontColor(PrototypeTokens.ACCENT)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Row() {
        Text('−')
          .fontFamily('HarmonyOS Sans')
          .fontSize(16)
          .fontColor(PrototypeTokens.WHITE_A60)
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .backgroundColor(PrototypeTokens.WHITE_A03)
          .borderRadius(10)
          .border({ width: 1, color: PrototypeTokens.WHITE_A06 })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.minusPressed = true
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.minusPressed = false
            }
          })
          .scale({ x: this.minusPressed ? MotionTokens.PRESS_ICON : 1, y: this.minusPressed ? MotionTokens.PRESS_ICON : 1 })
          .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
          .onClick(() => {
            if (isWeight) {
              this.onWeightDelta(-1)
            } else {
              this.onRepsDelta(-1)
            }
          })
        Text(value.toString())
          .fontFamily('Geist Mono')
          .fontSize(24)
          // 视觉审查 P1：限制系统字号放大（输入行高固定，数字放大后±键被挤小）
          .maxFontScale(FontTokens.MAX_SCALE)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('+')
          .fontFamily('HarmonyOS Sans')
          .fontSize(16)
          .fontColor(PrototypeTokens.WHITE_A60)
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .backgroundColor(PrototypeTokens.WHITE_A03)
          .borderRadius(10)
          .border({ width: 1, color: PrototypeTokens.WHITE_A06 })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.plusPressed = true
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.plusPressed = false
            }
          })
          .scale({ x: this.plusPressed ? MotionTokens.PRESS_ICON : 1, y: this.plusPressed ? MotionTokens.PRESS_ICON : 1 })
          .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
          .onClick(() => {
            if (isWeight) {
              this.onWeightDelta(1)
            } else {
              this.onRepsDelta(1)
            }
          })
      }
      .width('100%')
    }
    .layoutWeight(1)
    .padding(12)
    .backgroundColor(PrototypeTokens.WHITE_A06)
    .borderRadius(17)
    .border({ width: 1, color: PrototypeTokens.WHITE_A06 })
  }
}
