/**
 * BodyWeightPanel —— 体重记录区。
 *
 * 两段界面：
 *   1. `BodyWeightSummaryCard`：页面里的「当前体重」卡（数值 + 较上周差值 + 目标进度）。
 *   2. `BodyWeightPanel`：记录弹窗里 `sheetTab = 'weight'` 的录入行（体重输入 + 单位）。
 *
 * 数据与落盘全在 `BodyDataContent`：本文件只画，不持有业务状态。
 * 换算口径不变——基准值始终是 kg，展示与输入按 `displayUnit` 走 formatWeight / weightUnitLabel。
 */
import { ColorTokens, MotionTokens } from '../../../common/styles/DesignTokens'
import { WeightUnit } from '../../../common/services/UserProfileService'
import { formatWeight, weightUnitLabel } from '../../../common/utils/WeightUtils'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'

/** 当前体重卡：数值由父组件传入（kg 基准 + 展示单位），本卡不做换算以外的派生。 */
@Component
export struct BodyWeightSummaryCard {
  @Prop hasWeight: boolean
  @Prop currentWeightKg: number
  @Prop displayUnit: WeightUnit
  /** 父组件用 deltaText 格式化好的「较上周」差值文本（含符号与单位）。 */
  @Prop weekDeltaText: string
  /** 是否显示「较上周」胶囊（父组件口径：有体重且有周区间文案）。 */
  @Prop hasWeekDelta: boolean

  build() {
    Column() {
      Row() {
        Text('当前体重')
          .fontFamily('Noto Sans SC')
          .fontSize(12)
          .fontColor(PrototypeTokens.WHITE_A62)
        Text('今日 · 更新于 07:40')
          .fontFamily('Inter')
          .fontSize(11)
          .fontColor(PrototypeTokens.WHITE_A54)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Row({ space: 7 }) {
        Text(this.hasWeight ? formatWeight(this.currentWeightKg, this.displayUnit) : '--')
          .fontFamily('Inter')
          .fontSize(56)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
          .letterSpacing(-1.1)
          .margin({ top: 10 })
        if (this.hasWeight) {
          Text(weightUnitLabel(this.displayUnit))
            .fontFamily('Inter')
            .fontSize(16)
            .fontColor(PrototypeTokens.WHITE_A62)
            .margin({ top: 10 })
        }
      }
      .width('100%')

      if (this.hasWeekDelta) {
        Row({ space: 5 }) {
          Image($rawfile('pencil-body-arrow-down.svg'))
            .width(15)
            .height(15)
          Text('较上周 ' + this.weekDeltaText)
            .fontFamily('Noto Sans SC')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(PrototypeTokens.ACCENT)
        }
        .padding({ left: 11, right: 11, top: 5, bottom: 5 })
        .backgroundColor(PrototypeTokens.ACCENT_A10)
        .borderRadius(999)
        .margin({ top: 12 })
      }

      Row()
        .width('100%')
        .height(1)
        .backgroundColor(PrototypeTokens.WHITE_A06)
        .margin({ top: 16 })

      Row() {
        Text('增肌目标 ' + formatWeight(74.0, this.displayUnit) + ' ' + weightUnitLabel(this.displayUnit))
          .fontFamily('Noto Sans SC')
          .fontSize(12)
          .fontColor(PrototypeTokens.WHITE_A62)
        Text('还差 ' + formatWeight(1.5, this.displayUnit) + ' ' + weightUnitLabel(this.displayUnit))
          .fontFamily('Inter')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(PrototypeTokens.TEXT_HI)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .margin({ top: 15 })

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(7)
          .backgroundColor(PrototypeTokens.WHITE_A08)
          .borderRadius(999)
        Row()
          .width('98%')
          .height(7)
          .backgroundColor(PrototypeTokens.ACCENT)
          .borderRadius(999)
          .animation({ duration: MotionTokens.DURATION_PROGRESS, curve: MotionTokens.EASE_PANEL })
      }
      .width('100%')
      .height(7)
      .margin({ top: 10 })
    }
    .width('100%')
    .padding(18)
    .backgroundColor(PrototypeTokens.ACCENT_A06)
    .border({ width: 1, color: PrototypeTokens.ACCENT_A22 })
    .borderRadius(26)
    .shadow({ radius: 40, color: PrototypeTokens.BLACK_A22, offsetX: 0, offsetY: 20 })
  }
}

/** 记录弹窗 · 体重档：大号体重输入 + 展示单位。校验错误态由父组件的 sheetHint 驱动。 */
@Component
export struct BodyWeightPanel {
  @Link weightInput: string
  @Link sheetHint: string
  @Link shakeOffset: number
  @Prop displayUnit: WeightUnit

  build() {
    Row({ space: 8 }) {
      TextInput({ text: this.weightInput, placeholder: '—' })
        .type(InputType.NUMBER_DECIMAL)
        .fontFamily('Inter')
        .fontSize(40)
        .fontWeight(FontWeight.Bold)
        .fontColor(PrototypeTokens.TEXT_HI)
        .placeholderColor(PrototypeTokens.WHITE_A32)
        .backgroundColor(this.sheetHint.length > 0 ? ColorTokens.FIELD_ERROR_FILL : PrototypeTokens.WHITE_A06)
        .border({ width: 1, color: this.sheetHint.length > 0 ? ColorTokens.FIELD_ERROR_BORDER : PrototypeTokens.WHITE_A08 })
        .borderRadius(18)
        .width(140)
        .padding({ left: 14, right: 14, top: 8, bottom: 8 })
        .textAlign(TextAlign.Center)
        .translate({ x: this.shakeOffset })
        .onChange((value: string) => {
          this.weightInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        })
      Text(weightUnitLabel(this.displayUnit))
        .fontFamily('Inter')
        .fontSize(16)
        .fontColor(PrototypeTokens.WHITE_A62)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .margin({ top: 20 })
  }
}
