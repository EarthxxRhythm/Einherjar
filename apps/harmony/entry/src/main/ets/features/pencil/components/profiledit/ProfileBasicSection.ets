/**
 * ProfileBasicSection —— 「编辑资料」的基本资料区块：「个人资料」卡片（头像 / 名字 / 性别 / 地区 / 手机号）
 * 与「名片」卡片（档案号 / 拍一拍 / 个性签名）。
 *
 * 本文件同时导出区块渲染的三件基础件（行标识 Field / 区块标题 / 通用行），供其余区块复用：
 * 同一段视觉只留一份实现，避免它在四个文件里各写一遍后各自漂移（文案、字号、间距会悄悄分叉）。
 * 本组件只负责渲染与点击上抛，字段值与写盘仍由 ProfileEditContent 持有。
 */
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'
import { ProfileAvatarBadge } from './ProfileAvatarSection'

/** 行标识（点击分发用，各区块与页面共用同一份）。 */
export class Field {
  static readonly AVATAR: string = 'avatar'
  static readonly NAME: string = 'name'
  static readonly GENDER: string = 'gender'
  static readonly REGION: string = 'region'
  static readonly PHONE: string = 'phone'
  static readonly ACCOUNT: string = 'account'
  static readonly TICKLE: string = 'tickle'
  static readonly WHATS_UP: string = 'whatsUp'
  static readonly WEIGHT_UNIT: string = 'weightUnit'
  static readonly GYM: string = 'gym'
  static readonly HEIGHT: string = 'height'
  static readonly BIRTH_YEAR: string = 'birthYear'
  static readonly EXPERIENCE: string = 'experience'
}

/** 区块标题行。 */
@Component
export struct ProfileSectionTitle {
  @Prop title: string = ''

  build() {
    Text(this.title)
      .fontFamily('Noto Sans SC')
      .fontSize(12)
      .fontWeight(FontWeight.Bold)
      .fontColor(PrototypeTokens.WHITE_A54)
      .width('100%')
      .padding({ left: 18, bottom: 8 })
  }
}

/** 通用行：左标签 + 右值（空值显示占位）+ chevron；行间用 WHITE_A06 顶边分隔。 */
@Component
export struct ProfileFormRow {
  /** 行标识：点击时原样上抛给页面分发。 */
  @Prop field: string = ''
  @Prop label: string = ''
  @Prop value: string = ''
  @Prop placeholder: string = ''
  /** 是否为本组首行：首行不画顶边。 */
  @Prop first: boolean = false
  /** 行点击上抛。 */
  onRowClick: (field: string) => void = (field: string): void => {}
  /** 当前是否按下（按下高亮用）。 */
  @State private pressed: boolean = false

  build() {
    Row() {
      Text(this.label)
        .fontFamily('Noto Sans SC')
        .fontSize(14)
        .fontColor(PrototypeTokens.WHITE_A82)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      if (this.value.length > 0) {
        Text(this.value)
          .fontFamily('Noto Sans SC')
          .fontSize(13.5)
          .fontColor(PrototypeTokens.WHITE_A65)
          .maxLines(1)
          .textAlign(TextAlign.End)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 200 })
          .margin({ left: 12 })
      } else {
        Text(this.placeholder)
          .fontFamily('Noto Sans SC')
          .fontSize(13.5)
          .fontColor(PrototypeTokens.WHITE_A32)
          .maxLines(1)
          .margin({ left: 12 })
      }

      Text('›')
        .fontFamily('Noto Sans SC')
        .fontSize(16)
        .fontColor(PrototypeTokens.WHITE_A32)
        .margin({ left: 8 })
    }
    .width('100%')
    .padding({ top: 14, bottom: 14, left: 2, right: 2 })
    .backgroundColor(this.pressed ? PrototypeTokens.WHITE_A05 : PrototypeTokens.WHITE_A00)
    .border({ width: { top: this.first ? 0 : 1 }, color: PrototypeTokens.WHITE_A06 })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false
      }
    })
    .onClick(() => {
      this.pressed = false
      this.onRowClick(this.field)
    })
  }
}

@Component
export struct ProfileBasicSection {
  @Prop nickname: string = ''
  @Prop genderLabel: string = ''
  @Prop region: string = ''
  @Prop phoneText: string = ''
  @Prop accountId: string = ''
  @Prop tickle: string = ''
  @Prop whatsUp: string = ''
  @Prop avatarKey: string = ''
  @Prop avatarImagePath: string = ''
  @Prop initial: string = ''
  /** 行点击上抛（含头像行）。 */
  onRowClick: (field: string) => void = (field: string): void => {}
  /** 头像行是否按下（按下高亮用）。 */
  @State private avatarPressed: boolean = false

  /** 头像行：右侧圆形缩略图（与个人页头像同口径：圆 + 色键 + 首字）。 */
  @Builder
  private buildAvatarRow() {
    Row() {
      Text('头像')
        .fontFamily('Noto Sans SC')
        .fontSize(14)
        .fontColor(PrototypeTokens.WHITE_A82)
        .layoutWeight(1)

      ProfileAvatarBadge({
        avatarSize: 56,
        radius: 28,
        avatarImagePath: this.avatarImagePath,
        avatarKey: this.avatarKey,
        initial: this.initial
      })

      Text('›')
        .fontFamily('Noto Sans SC')
        .fontSize(16)
        .fontColor(PrototypeTokens.WHITE_A32)
        .margin({ left: 8 })
    }
    .width('100%')
    .padding({ top: 12, bottom: 12, left: 2, right: 2 })
    .backgroundColor(this.avatarPressed ? PrototypeTokens.WHITE_A05 : PrototypeTokens.WHITE_A00)
    .border({ width: { bottom: 1 }, color: PrototypeTokens.WHITE_A06 })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.avatarPressed = true
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.avatarPressed = false
      }
    })
    .onClick(() => {
      this.avatarPressed = false
      this.onRowClick(Field.AVATAR)
    })
  }

  build() {
    Column({ space: 12 }) {
      Column() {
        ProfileSectionTitle({ title: '个人资料' })
        Column() {
          this.buildAvatarRow()
          ProfileFormRow({
            field: Field.NAME,
            label: '名字',
            value: this.nickname,
            placeholder: '未设置',
            first: false,
            onRowClick: (field: string): void => {
              this.onRowClick(field)
            }
          })
          ProfileFormRow({
            field: Field.GENDER,
            label: '性别',
            value: this.genderLabel,
            placeholder: '未设置',
            first: false,
            onRowClick: (field: string): void => {
              this.onRowClick(field)
            }
          })
          ProfileFormRow({
            field: Field.REGION,
            label: '地区',
            value: this.region,
            placeholder: '未设置',
            first: false,
            onRowClick: (field: string): void => {
              this.onRowClick(field)
            }
          })
          ProfileFormRow({
            field: Field.PHONE,
            label: '手机号',
            value: this.phoneText,
            placeholder: '未绑定',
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

      Column() {
        ProfileSectionTitle({ title: '名片' })
        Column() {
          ProfileFormRow({
            field: Field.ACCOUNT,
            label: '档案号',
            value: this.accountId,
            placeholder: '未生成',
            first: true,
            onRowClick: (field: string): void => {
              this.onRowClick(field)
            }
          })
          ProfileFormRow({
            field: Field.TICKLE,
            label: '拍一拍',
            value: this.tickle,
            placeholder: '未设置',
            first: false,
            onRowClick: (field: string): void => {
              this.onRowClick(field)
            }
          })
          ProfileFormRow({
            field: Field.WHATS_UP,
            label: '个性签名',
            value: this.whatsUp,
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
    .width('100%')
  }
}
