/**
 * ProfilePrefSection —— 「编辑资料」的偏好区块：体重单位 / 常用健身房。
 *
 * 只渲染与上抛点击；weightUnit 的取值与写盘仍由 ProfileEditContent 负责（字段名走云信封契约）。
 */
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'
import { Field, ProfileFormRow, ProfileSectionTitle } from './ProfileBasicSection'

@Component
export struct ProfilePrefSection {
  /** 体重单位的中文展示值。 */
  @Prop weightUnitLabel: string = ''
  /** 常用健身房（仅本机，不进云快照信封）。 */
  @Prop gymAddress: string = ''
  /** 行点击上抛。 */
  onRowClick: (field: string) => void = (field: string): void => {}

  build() {
    Column() {
      ProfileSectionTitle({ title: '偏好' })
      Column() {
        ProfileFormRow({
          field: Field.WEIGHT_UNIT,
          label: '体重单位',
          value: this.weightUnitLabel,
          placeholder: '千克（kg）',
          first: true,
          onRowClick: (field: string): void => {
            this.onRowClick(field)
          }
        })
        ProfileFormRow({
          field: Field.GYM,
          label: '常用健身房',
          value: this.gymAddress,
          placeholder: '未设置',
          first: false,
          onRowClick: (field: string): void => {
            this.onRowClick(field)
          }
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .backgroundColor(PrototypeTokens.WHITE_A03)
      .borderRadius(22)
      .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
    }
    .width('100%')
  }
}
