/**
 * ReviewOneRepMaxCard —— 回顾页「估算 1RM」卡：前 4 项按最佳有效组换算后的列表。
 *
 * 拆自 ReviewContent.ets（:2485）。行的派生（`PersonalRecordService.createRecordDetails` 取前 4）
 * 仍在 ReviewContent 的 `loadPersonalRecords`——本组件只做单位换算与渲染，
 * `oneRmDisplayText` 逐字复制自原文件，口径未改。
 */
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'
import { WeightUnit } from '../../../../common/services/UserProfileService'
import { kgToDisplay, weightUnitLabel } from '../../../../common/utils/WeightUtils'
import { REVIEW_LABEL3 } from './ReviewChartPalette'

/** 1RM 列表的一行（值以 kg 基准字符串保存，渲染时按当前单位换算）。 */
export interface OneRmRowItem {
  name: string
  source: string
  value: string
}

@Component
export struct ReviewOneRepMaxCard {
  @Prop rows: OneRmRowItem[] = []
  /** 展示单位（来自「设置 · 体重单位」）。 */
  @Prop displayUnit: WeightUnit = 'kg'

  /** 原型样例 1RM（kg 基准字符串）→ 当前单位下的展示文本。 */
  private oneRmDisplayText(kgText: string): string {
    const kg: number = Number(kgText)
    if (Number.isNaN(kg)) {
      return kgText
    }
    const value: number = kgToDisplay(kg, this.displayUnit)
    return Math.round(value * 10) % 10 === 0 ? Math.round(value).toString() : value.toFixed(1)
  }

  build() {
    Column() {
      Row() {
        Text('估算 1RM')
          .fontFamily('Noto Sans SC')
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
        Text('来自最佳有效组')
          .fontFamily('Noto Sans SC')
          .fontSize(10.9)
          .fontColor(REVIEW_LABEL3)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Bottom)
      .margin({ bottom: 14 })

      ForEach(this.rows, (item: OneRmRowItem, index: number) => {
        Row({ space: 10 }) {
          Text(item.name)
            .fontFamily('Noto Sans SC')
            .fontSize(15)
            .fontColor(PrototypeTokens.TEXT_HI)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(item.source)
            .fontFamily('Noto Sans SC')
            .fontSize(11)
            .fontColor(REVIEW_LABEL3)
          Row() {
            Text(this.oneRmDisplayText(item.value))
              .fontFamily('Inter')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(PrototypeTokens.TEXT_HI)
              .letterSpacing(-0.34) // 与安卓对齐：17px 的 −.02em
            Text(weightUnitLabel(this.displayUnit))
              .fontFamily('Noto Sans SC')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(PrototypeTokens.ACCENT)
              .margin({ left: 2 })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ top: 10, bottom: 10 })
        .border({ width: { bottom: index === this.rows.length - 1 ? 0 : 1 }, color: PrototypeTokens.WHITE_A06 })
      }, (item: OneRmRowItem) => item.name)
    }
    .width('100%')
    .padding(16.3)
    .backgroundColor(PrototypeTokens.WHITE_A03)
    .borderRadius(25.4)
    .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
  }
}
