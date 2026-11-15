/**
 * ProfileAvatarSection —— 「编辑资料」的头像区块：头像缩略图 + 头像选择面板。
 *
 * 颜色三元组（fill / border / text）一律经 AvatarTint.avatarTintOf 取用：那是双端契约色，
 * 值由 check-parity 守护，此处只消费、不复制、不改写。
 */
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'
import { AVATAR_KEYS, avatarTintOf, avatarInitialOf } from '../AvatarTint'

/** 头像缩略图：有图显示图，无图回落色键 + 首字。 */
@Component
export struct ProfileAvatarBadge {
  @Prop avatarSize: number = 0
  @Prop radius: number = 0
  @Prop avatarImagePath: string = ''
  @Prop avatarKey: string = ''
  @Prop initial: string = ''

  build() {
    Stack() {
      if (this.avatarImagePath.length > 0) {
        Image(this.avatarImagePath)
          .width(this.avatarSize)
          .height(this.avatarSize)
          .borderRadius(this.radius)
          .objectFit(ImageFit.Cover)
      } else {
        Column()
          .width(this.avatarSize)
          .height(this.avatarSize)
          .borderRadius(this.radius)
          .backgroundColor(avatarTintOf(this.avatarKey).fill)
          .border({ width: 1, color: avatarTintOf(this.avatarKey).border })
        Text(avatarInitialOf(this.initial))
          .fontFamily('Inter')
          .fontSize(Math.round(this.avatarSize * 0.42))
          .fontWeight(FontWeight.Bold)
          .fontColor(avatarTintOf(this.avatarKey).text)
      }
    }
    .width(this.avatarSize)
    .height(this.avatarSize)
  }
}

/** 头像选择面板（底部面板的 AVATAR 形态）：大预览 + 色键列表 + 相册选择 / 移除。 */
@Component
export struct ProfileAvatarPicker {
  @Prop avatarImagePath: string = ''
  @Prop avatarKey: string = ''
  @Prop picking: boolean = false
  @Prop initial: string = ''
  /** 选中某个色键。 */
  onSelectKey: (key: string) => void = (key: string): void => {}
  /** 从相册选择。 */
  onPick: () => void = (): void => {}
  /** 移除头像。 */
  onRemove: () => void = (): void => {}

  build() {
    Column({ space: 16 }) {
      ProfileAvatarBadge({
        avatarSize: 88,
        radius: 44,
        avatarImagePath: this.avatarImagePath,
        avatarKey: this.avatarKey,
        initial: this.initial
      })

      Row({ space: 10 }) {
        ForEach(AVATAR_KEYS, (key: string) => {
          Column() {
            Column()
              .width(26)
              .height(26)
              .borderRadius(13)
              .backgroundColor(avatarTintOf(key).fill)
              .border({
                width: this.avatarKey === key ? 2 : 1,
                color: this.avatarKey === key ? avatarTintOf(key).text : avatarTintOf(key).border
              })
          }
          .width(38)
          .height(38)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .onClick(() => {
            this.onSelectKey(key)
          })
        }, (key: string) => 'sheet-avatar-key-' + key)
      }

      Button(this.picking ? '读取中…' : '从相册选择')
        .width('100%')
        .height(46)
        .fontFamily('Noto Sans SC')
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(PrototypeTokens.TEXT_ON_ACCENT)
        .backgroundColor(PrototypeTokens.ACCENT)
        .borderRadius(14)
        .enabled(!this.picking)
        .opacity(this.picking ? 0.6 : 1)
        .onClick(() => {
          this.onPick()
        })

      if (this.avatarImagePath.length > 0) {
        Button('移除头像')
          .width('100%')
          .height(46)
          .fontFamily('Noto Sans SC')
          .fontSize(14)
          .fontColor(PrototypeTokens.WHITE_A70)
          .backgroundColor(PrototypeTokens.WHITE_A06)
          .border({ width: 1, color: PrototypeTokens.WHITE_A08 })
          .borderRadius(14)
          .onClick(() => {
            this.onRemove()
          })
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8 })
    .alignItems(HorizontalAlign.Center)
  }
}
