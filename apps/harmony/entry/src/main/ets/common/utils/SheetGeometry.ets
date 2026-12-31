/**
 * SheetGeometry —— 底部表层档位几何（设计系统 v2，docs/ui/design-system-v2.md §5）。
 *
 * 纯函数、双端同构：与安卓 `ui/components/FtSheetGeometry.kt` 逐行对应，
 * 改一侧必须改另一侧（安卓侧有单测守契约）。
 *
 * 档位规则（源自 FlClash/prism_ui 实测）：
 *  - 内容高 ≤ 视图高 56%：单档 = 内容高（体重面板这类短面板）；
 *  - 内容更高：两档 56% / 90%（内容不足 90% 时上档 = 内容高）；
 *  - 松手按速度投影落位：投影高 = 当前高 − 速度 × 0.18s（速度向下为正），
 *    取最近档；投影跌破下档 55% 或下甩速度超阈值 → 关闭（返回 -1）。
 */

/** 下档占视图高比例（9/16）。 */
export const SHEET_DETENT_LOW: number = 0.5625
/** 上档占视图高比例。 */
export const SHEET_DETENT_HIGH: number = 0.9
/** 投影时长（秒）：松手速度折算成位移。 */
export const SHEET_PROJECTION_SECONDS: number = 0.18
/** 关闭判定：投影高低于下档的这个比例即关闭。 */
export const SHEET_DISMISS_FRACTION: number = 0.55
/** 关闭判定：下甩速度（vp/s）超过即关闭，与位置无关。 */
export const SHEET_DISMISS_VELOCITY: number = 1200
/** 上拉越过上档的橡皮筋上限（vp）。 */
export const SHEET_OVERSHOOT_LIMIT: number = 24

/** 档位高度表（升序）。视图/内容不可知时返回空表，调用方不吸附。 */
export function sheetDetents(viewHeight: number, contentHeight: number): number[] {
  if (viewHeight <= 0 || contentHeight <= 0) {
    return []
  }
  const low: number = viewHeight * SHEET_DETENT_LOW
  if (contentHeight <= low) {
    return [contentHeight]
  }
  const high: number = Math.min(viewHeight * SHEET_DETENT_HIGH, contentHeight)
  return high > low ? [low, high] : [low]
}

/**
 * 松手落位：返回档位下标，-1 = 关闭。
 * `velocityY` 向下为正（vp/s）。单档面板只有「回位 / 关闭」两种结果。
 */
export function resolveSheetDetent(
  currentHeight: number,
  velocityY: number,
  detents: number[]
): number {
  if (detents.length === 0) {
    return -1
  }
  if (velocityY > SHEET_DISMISS_VELOCITY) {
    return -1
  }
  const projected: number = currentHeight - velocityY * SHEET_PROJECTION_SECONDS
  if (projected < detents[0] * SHEET_DISMISS_FRACTION) {
    return -1
  }
  let bestIndex: number = 0
  let bestDistance: number = Math.abs(projected - detents[0])
  for (let i = 1; i < detents.length; i++) {
    const distance: number = Math.abs(projected - detents[i])
    if (distance < bestDistance) {
      bestIndex = i
      bestDistance = distance
    }
  }
  return bestIndex
}

/**
 * 拖动中的显示高：下档以下 1:1 跟手（往关闭方向），
 * 上档以上橡皮筋衰减，永不越过上档 + 上限。
 */
export function clampSheetHeight(height: number, detents: number[]): number {
  if (detents.length === 0) {
    return height
  }
  const top: number = detents[detents.length - 1]
  if (height <= top) {
    return Math.max(height, 0)
  }
  const overshoot: number = height - top
  const limit: number = SHEET_OVERSHOOT_LIMIT
  return top + limit * (1 - 1 / (overshoot * 0.55 / limit + 1))
}

/** 遮罩不透明度系数：面板越接近关闭越透（0..1，乘基准遮罩色）。 */
export function sheetScrimFraction(currentHeight: number, detents: number[]): number {
  if (detents.length === 0 || detents[0] <= 0) {
    return 1
  }
  const fraction: number = currentHeight / detents[0]
  if (fraction > 1) {
    return 1
  }
  return fraction < 0 ? 0 : fraction
}
