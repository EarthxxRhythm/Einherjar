/**
 * BodyProfilePanel —— 档案区：记录弹窗里 `sheetTab = 'profile'` 的录入面板。
 *
 * 身高 / 出生年份 / 性别三项。保存后由父组件写 UserProfileService 并重新派生
 * BMI 与基础代谢（四项指标卡的装配仍在 BodyDataContent，口径与 `createMetricTile` 一致）。
 */
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'
import { Gender } from '../../../common/services/UserProfileService'
import { MeasureFieldRow } from './BodyMeasurePanel'

@Component
export struct BodyProfilePanel {
  @Link heightInput: string
  @Link birthYearInput: string
  @Link genderSelect: Gender
  @Link sheetHint: string

  @Builder
  private genderButton(label: string, value: Gender) {
    Button(label)
      .height(30)
      .padding({ left: 16, right: 16 })
      .fontFamily('Noto Sans SC')
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.genderSelect === value ? PrototypeTokens.TEXT_ON_ACCENT : PrototypeTokens.WHITE_A70)
      .backgroundColor(this.genderSelect === value ? PrototypeTokens.ACCENT : PrototypeTokens.WHITE_A06)
      .border({ width: 1, color: this.genderSelect === value ? PrototypeTokens.ACCENT : PrototypeTokens.WHITE_A08 })
      .borderRadius(10)
      .onClick(() => {
        this.genderSelect = value
      })
  }

  build() {
    Column({ space: 10 }) {
      MeasureFieldRow({
        label: '身高',
        value: this.heightInput,
        unit: 'cm',
        onValueChange: (value: string) => {
          this.heightInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        }
      })
      MeasureFieldRow({
        label: '出生年份',
        value: this.birthYearInput,
        unit: '',
        onValueChange: (value: string) => {
          this.birthYearInput = value
          if (this.sheetHint.length > 0) {
            this.sheetHint = ''
          }
        }
      })
      Row() {
        Text('性别')
          .fontFamily('Noto Sans SC')
          .fontSize(13)
          .fontColor(PrototypeTokens.WHITE_A70)
        Blank()
        Row({ space: 8 }) {
          this.genderButton('男', 'male')
          this.genderButton('女', 'female')
        }
      }
      .width('100%')
      .height(48)
      .padding({ left: 14, right: 14 })
      .backgroundColor(PrototypeTokens.WHITE_A06)
      .border({ width: 1, color: PrototypeTokens.WHITE_A08 })
      .borderRadius(14)
    }
    .width('100%')
    .margin({ top: 18 })
  }
}
