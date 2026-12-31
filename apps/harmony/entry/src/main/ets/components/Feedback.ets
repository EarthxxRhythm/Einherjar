/**
 * Feedback —— 共享反馈组（设计系统 v2 §7）：空态 / 加载 / Toast。
 * 与安卓 `ui/components/FtFeedback.kt` 同构同值。
 */
import { ColorTokens, MotionTokens } from '../common/styles/DesignTokens'
import { PrototypeTokens } from '../common/styles/PrototypeTokens'
import { AppButton } from './AppButton'

/** 空态：居中标题 + 说明 + 可选行动按钮。 */
@Component
export struct EmptyState {
  @Prop title: string = ''
  @Prop subtitle: string = ''
  @Prop actionLabel: string = ''
  onAction?: () => void

  build() {
    Column({ space: 8 }) {
      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(PrototypeTokens.WHITE_A87)
        .textAlign(TextAlign.Center)
      if (this.subtitle.length > 0) {
        Text(this.subtitle)
          .fontSize(13)
          .fontColor(PrototypeTokens.WHITE_A62)
          .textAlign(TextAlign.Center)
      }
      if (this.actionLabel.length > 0) {
        AppButton({
          text: this.actionLabel,
          type: 'secondary',
          buttonSize: 'small',
          onButtonClick: () => {
            if (this.onAction !== undefined) {
              this.onAction()
            }
          }
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 32, right: 32, top: 48, bottom: 48 })
  }
}

/** 加载态：accent 细环 + 可选标签。 */
@Component
export struct LoadingState {
  @Prop label: string = ''

  build() {
    Column({ space: 12 }) {
      LoadingProgress()
        .width(28)
        .height(28)
        .color(ColorTokens.PRIMARY)
      if (this.label.length > 0) {
        Text(this.label)
          .fontSize(13)
          .fontColor(PrototypeTokens.WHITE_A62)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 48, bottom: 48 })
  }
}

/**
 * Toast：底部居中胶囊，浮层级面，180ms fade + 上移 10。
 * message 为空时不渲染；计时由调用方状态机管，只换渲染。
 */
@Component
export struct ToastPill {
  @Prop message: string = ''

  build() {
    if (this.message.length > 0) {
      Row() {
        Text(this.message)
          .fontSize(13)
          .fontColor(PrototypeTokens.WHITE_A87)
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: 288 })
      }
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .backgroundColor(ColorTokens.SURFACE_LEVEL_FLOATING)
      .borderRadius(999)
      .opacity(0.94)
      .transition(TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ y: 10 }))
        .animation({ duration: 180, curve: MotionTokens.EASE_MOTION }))
    }
  }
}
