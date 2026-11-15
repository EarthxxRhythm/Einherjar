/**
 * ProfileBodySection —— 「编辑资料」的身体档案区块：身高 / 出生年份 / 训练经验。
 *
 * 只渲染与上抛点击；heightCm / birthYear / experience 的取值与写盘仍由 ProfileEditContent 负责，
 * 字段名以云信封契约（heightCm / gender / birthYear / experience）为准，此处不改名。
 */
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'
import { Field, ProfileFormRow, ProfileSectionTitle } from './ProfileBasicSection'

@Component
export struct ProfileBodySection {
  /** 身高的输入文本（空串表示未填写）。 */
  @Prop heightText: string = ''
  /** 出生年份的输入文本（空串表示未填写）。 */
  @Prop birthYearText: string = ''
  /** 训练经验的中文展示值（空串表示未填写）。 */
  @Prop experienceLabel: string = ''
  /** 行点击上抛。 */
  onRowClick: (field: string) => void = (field: string): void => {}

  build() {
    Column() {
      ProfileSectionTitle({ title: '身体档案' })
      Column() {
        ProfileFormRow({
          field: Field.HEIGHT,
          label: '身高',
          value: this.heightText.length > 0 ? this.heightText + ' cm' : '',
          placeholder: '未填写',
          first: true,
          onRowClick: (field: string): void => {
            this.onRowClick(field)
          }
        })
        ProfileFormRow({
          field: Field.BIRTH_YEAR,
          label: '出生年份',
          value: this.birthYearText,
          placeholder: '未填写',
          first: false,
          onRowClick: (field: string): void => {
            this.onRowClick(field)
          }
        })
        ProfileFormRow({
          field: Field.EXPERIENCE,
          label: '训练经验',
          value: this.experienceLabel,
          placeholder: '未填写',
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
