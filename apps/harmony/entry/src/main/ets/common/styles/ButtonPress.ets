import { ColorTokens, MotionTokens } from './DesignTokens'

/**
 * 按钮三变体 + 四态的**唯一实现真源**（规格见 `docs/ui/buttons.md`）。
 *
 * ── 为什么需要这一层 ─────────────────────────────────────────────
 * 2026-12-05 前，主操作按钮走「4vp 硬边厚底 + 按下收平 + 下沉 2vp」的 Duolingo 3D 语汇，
 * 厚底要在每个手写 CTA 里用 `.border({ width: { bottom: … } })` + `.translate()` 各写一遍，
 * 全仓 15 处副本。改反馈形态时漏改一处就会在同一屏里出现「一个 3D 一个平面」。
 * 现在按压语义只在这里定义，手写 CTA 只引用本类；共享组件 `AppButton` 也引用它。
 *
 * ── 规格（三变体，2026-12-05 设计侧二次校准）─────────────────────
 * 主操作：面 #50ECA7 / 字 #07100B；按下 面 #45C9A1 + scale .99；获焦 外圈 2vp accent 30%
 * 次操作：面 6% 白 / 1px 22% 白 / 字 TEXT_HI；按下 面 10% 白（不缩放）；
 *        禁用 面 2% 白 / 描边 8% 白 / 字 32% 白；获焦 描边换 accent 60% + 外圈 2vp accent 30%
 * 文字：  字 62% 白；按下 字 92% 白（不缩放）；禁用 32% 白；获焦 外圈 2vp accent 30%
 * 全部 120ms（`MotionTokens.DURATION_PRESS` + `EASE_MOTION`）。
 *
 * 次操作从 3%→6% 上调为 6%→10%：3% 面在弹窗面 1.07:1、卡片面 1.35:1，两种面上都
 * 接近不可见；22% 描边把识别度提到 2.01 / 2.28。不追 3:1 是刻意的——那要 ≈34% 描边，
 * 深色界面上会变成视觉噪音；可访问性由文字承担（13:1）。
 *
 * ── 边界 ──────────────────────────────────────────────────────
 * 只定义「面 / 字 / 边 / 缩放」四个维度，不接管尺寸、圆角与排版——那些由调用点
 * 或 `AppButton` 的 `buttonSize` 决定，规格要求本次不得改动。
 */
export enum ButtonVariant {
  Primary = 'primary',
  Secondary = 'secondary',
  Text = 'text'
}

export class ButtonPress {
  /** 主操作按下缩放：平面按压只内收 1%，与 Android `FtMotion.PRESS_CTA_SCALE` 同值。 */
  static readonly SCALE: number = MotionTokens.PRESS_CTA_SCALE

  /** 按压过渡时长（ms）。 */
  static readonly DURATION: number = MotionTokens.DURATION_PRESS

  /** 按压过渡曲线。 */
  static readonly EASE: ICurve = MotionTokens.EASE_MOTION

  /** 获焦外圈宽度（vp）。 */
  static readonly FOCUS_RING_WIDTH: number = 2

  /** 按钮面颜色。`enabled=false` 时走禁用语汇。 */
  static face(variant: ButtonVariant, pressed: boolean, enabled: boolean = true): string {
    if (variant === ButtonVariant.Primary) {
      return pressed ? ColorTokens.PRIMARY_PRESSED : ColorTokens.PRIMARY
    }
    if (variant === ButtonVariant.Secondary) {
      if (!enabled) {
        return ColorTokens.BUTTON_SECONDARY_BG_DISABLED
      }
      return pressed ? ColorTokens.BUTTON_SECONDARY_BG_PRESSED : ColorTokens.BUTTON_SECONDARY_BG
    }
    return 'rgba(0,0,0,0)'
  }

  /** 文字颜色。`enabled=false` 时次/文字变体统一 32% 白。 */
  static label(variant: ButtonVariant, pressed: boolean, enabled: boolean = true): string {
    if (variant === ButtonVariant.Primary) {
      return enabled ? ColorTokens.BUTTON_ON_PRIMARY : ColorTokens.TEXT_DISABLED
    }
    if (!enabled) {
      return ColorTokens.BUTTON_SECONDARY_LABEL_DISABLED
    }
    if (variant === ButtonVariant.Secondary) {
      return ColorTokens.BUTTON_SECONDARY_LABEL
    }
    return pressed ? ColorTokens.BUTTON_TEXT_PRESSED : ColorTokens.BUTTON_TEXT
  }

  /** 描边颜色（主操作无描边；文字按钮无描边；次操作获焦换 accent 60%）。 */
  static border(variant: ButtonVariant, focused: boolean = false, enabled: boolean = true): string {
    if (variant !== ButtonVariant.Secondary) {
      return 'rgba(0,0,0,0)'
    }
    if (!enabled) {
      return ColorTokens.BUTTON_SECONDARY_BORDER_DISABLED
    }
    return focused ? ColorTokens.BUTTON_FOCUS_BORDER : ColorTokens.BUTTON_SECONDARY_BORDER
  }

  /** 按下缩放（旧内收口径，保留给未迁移的手写 CTA；新组件用 swellScale*）。 */
  static scale(variant: ButtonVariant, pressed: boolean, enabled: boolean = true): number {
    return variant === ButtonVariant.Primary && pressed && enabled ? ButtonPress.SCALE : 1
  }

  /**
   * 按下膨胀纵向 scale（设计系统 v2）：主/次按钮膨胀，文字按钮不变。
   * 与安卓 FtButton 同公式：min(1.25, 1 + 6/height)。
   */
  static swellScaleY(
    variant: ButtonVariant, pressed: boolean, enabled: boolean, height: number
  ): number {
    if (variant === ButtonVariant.Text || !pressed || !enabled || height <= 0) {
      return 1
    }
    return Math.min(MotionTokens.SWELL_MAX_SCALE, 1 + 6 / height)
  }

  /** 膨胀横向 scale：只取纵向增量的 1/4，全宽按钮不溢出。 */
  static swellScaleX(
    variant: ButtonVariant, pressed: boolean, enabled: boolean, height: number
  ): number {
    return 1 + (ButtonPress.swellScaleY(variant, pressed, enabled, height) - 1) * 0.25
  }
}
