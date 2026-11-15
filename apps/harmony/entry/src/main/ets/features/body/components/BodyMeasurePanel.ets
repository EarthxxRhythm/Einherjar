/**
 * BodyMeasurePanel —— 测量区：记录弹窗里 `sheetTab = 'measure'` 的录入面板。
 *
 * 五围（胸/腰/臀/臂/大腿）+ 三项体成分（体脂率 / 骨骼肌 / 身体水分）。
 * 留空的项本次不记录——父组件把空串解析为 MEASUREMENT_UNSET（-1），本文件不参与判定。
 * 「围度记录卡」与「体成分四指标卡」的展示在 BodyDataContent：这里只管录入。
 */
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'

/**
 * 单行录入项：标签 + 数值输入 + 单位。
 *
 * 围度档与档案档（身高/出生年份）共用同一份样式，避免两处各写一份。
 * 输入内容不在组件内保存：`value` 由调用方的状态给出，改动通过 `onValueChange` 请求。
 */
@Component
export struct MeasureFieldRow {
  @Prop label: string = ''
  @Prop value: string = ''
  @Prop unit: string = ''
  onValueChange?: (value: string) => void

  build() {
    Row() {
      Text(this.label)
        .fontFamily('Noto Sans SC')
        .fontSize(13)
        .fontColor(PrototypeTokens.WHITE_A70)
      Blank()
      TextInput({ text: this.value, placeholder: '—' })
        .type(InputType.NUMBER_DECIMAL)
        .fontFamily('Inter')
        .fontSize(15)
        .fontColor(PrototypeTokens.TEXT_HI)
        .placeholderColor(PrototypeTokens.WHITE_A32)
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .width(96)
        .padding(0)
        .textAlign(TextAlign.End)
        .onChange((next: string) => {
          if (this.onValueChange !== undefined) {
            this.onValueChange(next)
          }
        })
      Text(this.unit)
        .fontFamily('Inter')
        .fontSize(12)
        .fontColor(PrototypeTokens.WHITE_A62)
        .width(24)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .height(48)
    .padding({ left: 14, right: 14 })
    .backgroundColor(PrototypeTokens.WHITE_A06)
    .border({ width: 1, color: PrototypeTokens.WHITE_A08 })
    .borderRadius(14)
  }
}

@Component
export struct BodyMeasurePanel {
  @Link chestInput: string
  @Link waistInput: string
  @Link hipInput: string
  @Link armInput: string
  @Link thighInput: string
  @Link fatInput: string
  @Link muscleInput: string
  @Link waterInput: string
  @Link sheetHint: string

  build() {
    Column({ space: 10 }) {
      MeasureFieldRow({
        label: '胸围',
        value: this.chestInput,
        unit: 'cm',
        onValueChange: (value: string) => {
          this.chestInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        }
      })
      MeasureFieldRow({
        label: '腰围',
        value: this.waistInput,
        unit: 'cm',
        onValueChange: (value: string) => {
          this.waistInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        }
      })
      MeasureFieldRow({
        label: '臀围',
        value: this.hipInput,
        unit: 'cm',
        onValueChange: (value: string) => {
          this.hipInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        }
      })
      MeasureFieldRow({
        label: '臂围',
        value: this.armInput,
        unit: 'cm',
        onValueChange: (value: string) => {
          this.armInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        }
      })
      MeasureFieldRow({
        label: '大腿围',
        value: this.thighInput,
        unit: 'cm',
        onValueChange: (value: string) => {
          this.thighInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        }
      })
      MeasureFieldRow({
        label: '体脂率',
        value: this.fatInput,
        unit: '%',
        onValueChange: (value: string) => {
          this.fatInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        }
      })
      MeasureFieldRow({
        label: '骨骼肌',
        value: this.muscleInput,
        unit: 'kg',
        onValueChange: (value: string) => {
          this.muscleInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        }
      })
      MeasureFieldRow({
        label: '身体水分',
        value: this.waterInput,
        unit: '%',
        onValueChange: (value: string) => {
          this.waterInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        }
      })
    }
    .width('100%')
    .margin({ top: 18 })
  }
}
