/**
 * AppButton —— 通用按钮组件
 * 功能 #26
 *
 * ── 平面按压（2026-12-05 起）──────────────────────────────────
 * 规格见 `docs/ui/buttons.md`。按钮不再是 Duolingo 硬边厚底，全部变体共用一套平面反馈：
 *   主操作：常态 #50ECA7 面 / #07100B 字；按下 #45C9A1 面 + scale .99；
 *   次操作：常态 3% 白面 + 1px 10% 白描边；按下 6% 白面（不缩放）；
 *   文字：  常态 62% 白字；按下 92% 白字（不缩放）。
 * 三变体过渡时长统一 120ms（`MotionTokens.DURATION_PRESS` + `EASE_MOTION`）。
 *
 * **为什么废弃厚底**：厚底要在每个手写 CTA 里各写一份 `.border({ width: { bottom } })`
 * + `.translate()`（全仓 15 处），漏改一处就会同屏出现两种按钮语汇；且 4vp 硬边会在
 * 小尺寸按钮（40 高）上挤压文字行高。色阶 + 1% 缩放的反馈在小尺寸下同样可读。
 *
 * 按压语义的唯一实现真源是 `common/styles/ButtonPress.ets`，本组件与所有手写 CTA
 * 共用它，不要在调用点重抄色值。
 */
import {
  ColorTokens,
  FontTokens,
  MotionTokens,
  RadiusTokens,
  ShadowConfig,
  ShadowTokens,
  SpacingTokens,
  TouchTokens
} from '../common/styles/DesignTokens'
import { ButtonPress, ButtonVariant } from '../common/styles/ButtonPress'

@Component
export struct AppButton {
  @Prop text: string = ''
  @Prop type: 'primary' | 'secondary' | 'ghost' | 'quiet' = 'primary'
  @Prop buttonSize: 'hero' | 'large' | 'medium' | 'small' = 'medium'
  @Prop disabled: boolean = false
  @Prop loading: boolean = false
  @Prop block: boolean = false
  onButtonClick?: () => void
  @State private pressed: boolean = false
  /** 键盘/TV 焦点（触屏不触发）。见 docs/ui/buttons.md §2 获焦列。 */
  @State private focused: boolean = false

  private getHeight(): number {
    if (this.buttonSize === 'hero') {
      return TouchTokens.BUTTON_HEIGHT_HERO
    }
    if (this.buttonSize === 'large') {
      return TouchTokens.BUTTON_HEIGHT_LARGE
    }
    if (this.buttonSize === 'small') {
      return TouchTokens.BUTTON_HEIGHT_SMALL
    }
    return TouchTokens.BUTTON_HEIGHT_DEFAULT
  }

  private getHorizontalPadding(): number {
    if (this.buttonSize === 'hero') {
      return SpacingTokens.LG
    }
    if (this.buttonSize === 'small') {
      return SpacingTokens.MD
    }
    if (this.buttonSize === 'large') {
      return SpacingTokens.LG
    }
    return SpacingTokens.MD
  }

  private getFontSize(): number {
    if (this.buttonSize === 'hero') {
      return FontTokens.TITLE_SIZE
    }
    if (this.buttonSize === 'large') {
      return FontTokens.TITLE_SIZE
    }
    if (this.buttonSize === 'small') {
      return FontTokens.CAPTION_SIZE
    }
    return FontTokens.BODY_SIZE
  }

  /** 按钮语义变体。`quiet` 是历史别名，视觉归并到次操作。 */
  private variant(): ButtonVariant {
    if (this.type === 'primary') {
      return ButtonVariant.Primary
    }
    if (this.type === 'ghost') {
      return ButtonVariant.Text
    }
    return ButtonVariant.Secondary
  }

  private isInteractive(): boolean {
    return !this.disabled && !this.loading
  }

  private getTextColor(): string {
    if (this.variant() === ButtonVariant.Primary) {
      return ButtonPress.label(ButtonVariant.Primary, false, this.isInteractive())
    }
    return ButtonPress.label(this.variant(), this.isInteractive() && this.pressed, this.isInteractive())
  }

  private getIndicatorColor(): string {
    if (this.variant() === ButtonVariant.Primary) {
      return ColorTokens.BUTTON_ON_PRIMARY
    }
    return ColorTokens.PRIMARY
  }

  private getBackgroundColor(): string {
    if (this.variant() === ButtonVariant.Text) {
      return 'rgba(0,0,0,0)'
    }
    if (this.disabled && this.variant() === ButtonVariant.Primary) {
      return ColorTokens.SURFACE_DISABLED
    }
    return ButtonPress.face(this.variant(), this.isInteractive() && this.pressed, this.isInteractive())
  }

  private getBorderWidth(): number {
    if (this.variant() === ButtonVariant.Text) {
      return 0
    }
    return 1
  }

  private getBorderColor(): string {
    return ButtonPress.border(this.variant(), this.focused, this.isInteractive())
  }

  private getRadius(): number {
    return this.buttonSize === 'hero' ? RadiusTokens.CONTROL : RadiusTokens.MD
  }

  private getShadow(): ShadowConfig {
    // 平面按钮不再需要厚底抵消阴影，但主操作仍保持零阴影（与旧版一致，避免新增深度线索）。
    if (this.variant() === ButtonVariant.Primary) {
      return ShadowTokens.NONE
    }
    if ((this.type === 'quiet' || this.type === 'secondary') && !this.disabled) {
      return ShadowTokens.SM
    }
    return ShadowTokens.NONE
  }

  build() {
    Button({ type: ButtonType.Normal }) {
      if (this.loading) {
        LoadingProgress()
          .width(20)
          .height(20)
          .color(this.getIndicatorColor())
      } else {
        Text(this.text)
          .fontSize(this.getFontSize())
          .fontColor(this.getTextColor())
          .fontWeight(this.type === 'primary' ? FontWeight.Bold : FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width(this.block ? '100%' : 'auto')
    .height(this.getHeight())
    .padding({ left: this.getHorizontalPadding(), right: this.getHorizontalPadding() })
    .backgroundColor(this.getBackgroundColor())
    .border({
      width: {
        top: this.getBorderWidth(),
        right: this.getBorderWidth(),
        bottom: this.getBorderWidth(),
        left: this.getBorderWidth()
      },
      color: {
        top: this.getBorderColor(),
        right: this.getBorderColor(),
        bottom: this.getBorderColor(),
        left: this.getBorderColor()
      }
    })
    .borderRadius(this.getRadius())
    .shadow(this.getShadow())
    .constraintSize({ minHeight: TouchTokens.MIN_TARGET })
    .scale({
      x: ButtonPress.swellScaleX(
        this.variant(), this.pressed, this.isInteractive(), this.getHeight()),
      y: ButtonPress.swellScaleY(
        this.variant(), this.pressed, this.isInteractive(), this.getHeight())
    })
    .animation({ curve: MotionTokens.SPRING_SWELL })
    // 获焦：2vp 外圈 accent 30%（描边换色见 getBorderColor）。触屏不触发，键盘/TV 生效。
    .outline({
      width: this.focused ? ButtonPress.FOCUS_RING_WIDTH : 0,
      color: ColorTokens.BUTTON_FOCUS_RING,
      radius: this.getRadius() + ButtonPress.FOCUS_RING_WIDTH
    })
    .focusable(true)
    .onFocus(() => {
      this.focused = true
    })
    .onBlur(() => {
      this.focused = false
    })
    .onTouch((event: TouchEvent) => {
      if (!this.isInteractive()) {
        return
      }
      if (event.type === TouchType.Down) {
        this.pressed = true
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false
      }
    })
    .opacity(this.disabled ? 0.72 : 1)
    .enabled(!this.disabled && !this.loading)
    .onClick(() => {
      if (!this.disabled && !this.loading) {
        this.onButtonClick?.()
      }
    })
  }
}
