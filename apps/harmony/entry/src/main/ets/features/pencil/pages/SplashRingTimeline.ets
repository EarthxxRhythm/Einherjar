/**
 * SplashRingTimeline —— 启动页环标描绘动效的时间线与几何（纯函数，无 UI 依赖）。
 *
 * 规格（2 级动效，750ms 封顶）：
 *   - 环弧 0 → 270° 描绘，0–550ms，easeOutCubic；
 *   - 里程碑圆点 460–650ms 弹出（easeOutBack，带过冲，650ms 落定为 1）；
 *   - 「菲特」300–700ms 淡入，「FITTRACKER」380–750ms 淡入；
 *   - 总时长封顶 750ms，终帧与静态版逐值一致（见 SplashRingGeometry）；
 *   - 减动效：任意时刻直接终帧，且最短展示为 0（不强制等待）。
 *
 * 页面侧只负责用 animator 把 elapsedMs 喂进来并按帧绘制；
 * 跳转门控（检查与动画取较晚者）也只读这里的纯函数，便于 ohosTest 覆盖。
 */

/** 一帧的绘制参数：环扫掠角（度）、圆点缩放、品名/英文名不透明度。 */
export interface SplashFrame {
  ringSweepDeg: number
  dotScale: number
  nameOpacity: number
  subOpacity: number
}

export class SplashRingTimeline {
  /** 动效总时长封顶（ms），也是非减动效时的最短展示时长。 */
  static TOTAL_MS: number = 750
  /** 环弧描绘时长（ms）：0 → 270°。 */
  static RING_MS: number = 550
  /** 圆点弹出起始时刻（ms）：环描绘接近收尾时弹出。 */
  static DOT_START_MS: number = 460
  /** 圆点弹出时长（ms）：460 + 190 = 650ms 落定。 */
  static DOT_MS: number = 190
  /** 「菲特」淡入起始时刻（ms）。 */
  static NAME_START_MS: number = 300
  /** 「菲特」淡入时长（ms）：300 + 400 = 700ms 到 1。 */
  static NAME_MS: number = 400
  /** 「FITTRACKER」淡入起始时刻（ms）。 */
  static SUB_START_MS: number = 380
  /** 「FITTRACKER」淡入时长（ms）：380 + 370 = 750ms 到 1（封顶时刻）。 */
  static SUB_MS: number = 370
  /** context 为空兜底分支的原有延迟（ms），动效不得与之叠加成更长等待。 */
  static FALLBACK_MS: number = 700
  /** 环弧总扫掠角（度）：SVG 弧为 270°，顶部留 90° 缺口放圆点。 */
  static RING_SWEEP_DEG: number = 270

  private static clamp01(value: number): number {
    if (value < 0) {
      return 0
    }
    if (value > 1) {
      return 1
    }
    return value
  }

  private static easeOutCubic(t: number): number {
    const u: number = 1 - SplashRingTimeline.clamp01(t)
    return 1 - u * u * u
  }

  /** easeOutBack：中段过冲到约 1.1，t=1 时精确落回 1（圆点弹出）。 */
  private static easeOutBack(t: number): number {
    const x: number = SplashRingTimeline.clamp01(t)
    const c1: number = 1.70158
    const c3: number = c1 + 1
    const u: number = x - 1
    return 1 + c3 * u * u * u + c1 * u * u
  }

  /** 终帧：与静态版一致（环满 270°、圆点原大、品名全显）。 */
  static finalFrame(): SplashFrame {
    const frame: SplashFrame = {
      ringSweepDeg: SplashRingTimeline.RING_SWEEP_DEG,
      dotScale: 1,
      nameOpacity: 1,
      subOpacity: 1
    }
    return frame
  }

  /**
   * elapsedMs 时刻的帧参数。减动效直接终帧；
   * elapsedMs 超过封顶（检查慢、停终帧不循环）同样是终帧。
   */
  static frameAt(elapsedMs: number, reduceMotion: boolean): SplashFrame {
    if (reduceMotion || elapsedMs >= SplashRingTimeline.TOTAL_MS) {
      return SplashRingTimeline.finalFrame()
    }
    const t: number = elapsedMs < 0 ? 0 : elapsedMs
    const frame: SplashFrame = {
      ringSweepDeg: SplashRingTimeline.RING_SWEEP_DEG *
        SplashRingTimeline.easeOutCubic(t / SplashRingTimeline.RING_MS),
      dotScale: t < SplashRingTimeline.DOT_START_MS ? 0 :
        SplashRingTimeline.easeOutBack(
          (t - SplashRingTimeline.DOT_START_MS) / SplashRingTimeline.DOT_MS),
      nameOpacity: SplashRingTimeline.easeOutCubic(
        (t - SplashRingTimeline.NAME_START_MS) / SplashRingTimeline.NAME_MS),
      subOpacity: SplashRingTimeline.easeOutCubic(
        (t - SplashRingTimeline.SUB_START_MS) / SplashRingTimeline.SUB_MS)
    }
    return frame
  }

  /** 最短展示时长（ms）：减动效为 0，不强制等待。 */
  static minDisplayMs(reduceMotion: boolean): number {
    return reduceMotion ? 0 : SplashRingTimeline.TOTAL_MS
  }

  /** 距可跳转还需等待的毫秒数（检查已完成时调用）；已过封顶则为 0。 */
  static remainingWaitMs(elapsedMs: number, reduceMotion: boolean): number {
    const remaining: number = SplashRingTimeline.minDisplayMs(reduceMotion) - elapsedMs
    return remaining > 0 ? remaining : 0
  }

  /** 跳转门控：检查完成且最短展示已满，才可跳转（两者取较晚者）。 */
  static shouldNavigate(checkDone: boolean, elapsedMs: number, reduceMotion: boolean): boolean {
    return checkDone && SplashRingTimeline.remainingWaitMs(elapsedMs, reduceMotion) === 0
  }

  /**
   * context 为空兜底分支还需等待的毫秒数：原有 700ms 延迟与最短展示取较晚者，
   * 不叠加（非减动效时为 max(700, 750) = 750 自启动起算；减动效保留原 700）。
   */
  static fallbackWaitMs(elapsedMs: number, reduceMotion: boolean): number {
    const target: number = Math.max(
      SplashRingTimeline.FALLBACK_MS, SplashRingTimeline.minDisplayMs(reduceMotion))
    const remaining: number = target - elapsedMs
    return remaining > 0 ? remaining : 0
  }
}

/**
 * SplashRingGeometry —— 环标几何，与 fittracker-logo-ring.svg 逐值对照。
 *
 * SVG（viewBox 24）：弧心 (12, 12)、弧半径 r=9.231、线宽 3.538、圆头线帽、
 * 起点 (18.527, 5.473) 即 -45°、终点 (5.473, 5.473) 即 225°，顺时针扫 270°，
 * 顶部 90° 缺口；圆点圆心 (12, 2.769)、半径 2.154，位于缺口正中（弧顶）；
 * 描边与圆点同色 #50ECA7。环外径 = 2 * (9.231 + 3.538 / 2) = 22（占画布 22/24）。
 *
 * 静态版口径：环外径 108，故缩放 SCALE = 108 / 22，画布边长 = 108 * 24 / 22
 * ≈ 117.82，占位盒 108、画布以 -4.91 偏移使环外缘与占位盒重合。
 * Canvas 沿用同一画布与偏移，终帧与静态 Image 版位置/尺寸一致；
 * 圆点顶部高出环外缘约 1.89（SVG 原样），画布内仍有约 3.02 余量，不裁切。
 */
export class SplashRingGeometry {
  /** 环外径（vp），与静态版一致。 */
  static OUTER_DIAMETER: number = 108
  /** SVG 单位 → vp 缩放：108 / 22。 */
  static SCALE: number = 108 / 22
  /** Canvas 边长（vp）：108 * 24 / 22 ≈ 117.82，与静态版 Image 尺寸一致。 */
  static CANVAS_SIZE: number = 108 * 24 / 22
  /** Canvas 相对 108 占位盒的偏移量（vp）：(117.82 - 108) / 2 ≈ 4.91。 */
  static CANVAS_OFFSET: number = (108 * 24 / 22 - 108) / 2
  /** 弧心坐标（Canvas 内，x = y = 画布中心）。 */
  static CENTER: number = 108 * 24 / 22 / 2
  /** 弧半径（vp）：9.231 * SCALE ≈ 45.32。 */
  static ARC_RADIUS: number = 9.231 * 108 / 22
  /** 环线宽（vp）：3.538 * SCALE ≈ 17.37。 */
  static STROKE_WIDTH: number = 3.538 * 108 / 22
  /** 圆点半径（vp）：2.154 * SCALE ≈ 10.57。 */
  static DOT_RADIUS: number = 2.154 * 108 / 22
  /** 圆点圆心 y（Canvas 内）：弧顶，即 CENTER - ARC_RADIUS ≈ 13.59。 */
  static DOT_CENTER_Y: number = 108 * 24 / 22 / 2 - 9.231 * 108 / 22
  /** 环弧起始角（弧度）：SVG 起点 -45°，顺时针描绘 270° 到 225°。 */
  static START_ANGLE_RAD: number = -Math.PI / 4
  /** 环与圆点颜色，与 SVG stroke/fill 一致。 */
  static COLOR: string = '#50ECA7'
}
