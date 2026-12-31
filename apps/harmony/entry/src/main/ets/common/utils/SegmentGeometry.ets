/**
 * SegmentGeometry —— 分段控件「选中块」几何计算的纯函数层。
 *
 * ── 为什么存在 ────────────────────────────────────────────────
 * 分段控件的滑动指示器需要一个矩形：横向偏移 `offsetX` 与宽度 `width`。
 * 这两个量只取决于「项数 / 各项宽度 / 间距 / 选中索引」，与 ArkUI 渲染无关。
 * 把它们从组件里剥出来有三个好处：
 * 1. 双端（ArkUI / Compose）共用同一套公式——`FtSegmentGeometry.kt` 是逐行同构实现；
 * 2. 能在 JVM 上单测（Android 侧 `FtSegmentGeometryTest.kt` 覆盖同一组用例）；
 * 3. 组件只负责「把纯函数的结果画出来」，不负责算。
 *
 * ── 边界约定 ─────────────────────────────────────────────────
 * 任何无法确定的情况（未测量完成、索引越界、算得负宽）一律返回零矩形
 * （`offsetX = 0, width = 0`）。调用方据此隐藏指示器——**不要**返回「其实也对」
 * 的近似值，否则进入页面时会出现滑块从 0 飞到选中项的假动画。
 */

/** 指示器矩形，单位与调用方坐标一致（ArkUI 为 vp，Compose 为 px）。 */
export interface SegmentRect {
  offsetX: number
  width: number
}

/** 零矩形：表示「几何还不可知」，调用方应隐藏指示器。 */
export function emptySegmentRect(): SegmentRect {
  const rect: SegmentRect = { offsetX: 0, width: 0 }
  return rect
}

/**
 * 等分场景：n 项等宽铺满 `trackWidth`，相邻项间隔 `gap`。
 *
 * 约束 `offsetX(n-1) + width === trackWidth` 恒成立——即最后一项的右边缘正好落在
 * 轨道右边缘（n 项宽 + (n-1) 个间隔 = 轨道宽）。
 */
export function resolveEvenIndicator(n: number, trackWidth: number, gap: number, index: number): SegmentRect {
  if (n <= 0 || index < 0 || index >= n || trackWidth <= 0) {
    return emptySegmentRect()
  }
  const width: number = (trackWidth - gap * (n - 1)) / n
  if (width <= 0) {
    return emptySegmentRect()
  }
  const rect: SegmentRect = { offsetX: (width + gap) * index, width: width }
  return rect
}

/**
 * 自适应场景：各项宽度由内容决定（逐项实测），`itemWidths[i]` 为第 i 项宽度。
 *
 * 偏移是前序项宽与间距的累加——不能用「平均宽 × index」近似，
 * 否则「体重 / 围度与体成分 / 身体档案」这类不等宽分段会错位。
 */
export function resolveMeasuredIndicator(itemWidths: number[], gap: number, index: number): SegmentRect {
  if (index < 0 || index >= itemWidths.length) {
    return emptySegmentRect()
  }
  const width: number = itemWidths[index]
  if (width <= 0) {
    return emptySegmentRect()
  }
  let offsetX: number = 0
  for (let i = 0; i < index; i++) {
    const itemWidth: number = itemWidths[i]
    if (itemWidth <= 0) {
      // 尚有项未测量完成：整体几何不可信，隐藏而不是画在半路。
      return emptySegmentRect()
    }
    offsetX += itemWidth + gap
  }
  const rect: SegmentRect = { offsetX: offsetX, width: width }
  return rect
}

// ── 透镜拖动（设计系统 v2，docs/ui/design-system-v2.md §5）──────────────────
//
// 分段透镜与底栏滑块的区别：松手按**手指位置**落位，不做甩动投影——
// 分段是就近切换，甩过头反而要回拖。形变公式与底栏 jelly 同源（NavBarGeometry）。

/** 越界橡皮筋上限（vp/dp）：手指越界再远，透镜中心最多越界这么多。 */
export const SEG_OVERSHOOT_LIMIT: number = 24
/** 橡皮筋软度：越大越「硬」。与底栏同值。 */
export const SEG_RUBBER_SOFTNESS: number = 0.55
/** 果冻形变上限/下限/刹车系数：与底栏 JELLY_* 同值。 */
export const SEG_JELLY_MAX: number = 0.20
export const SEG_JELLY_MIN: number = -0.15
export const SEG_JELLY_BRAKING: number = 0.15

function saturate(x: number): number {
  return 1 - 2 / (Math.exp(2 * x) + 1)
}

/**
 * 内容坐标 x → 最近项下标（按项中心判定，越界夹到首/末项）。
 * 几何不可知（空表/未测量）返回 -1，调用方不提交。
 */
export function resolveIndexAtX(itemWidths: number[], gap: number, x: number): number {
  if (itemWidths.length === 0) {
    return -1
  }
  let offsetX: number = 0
  let bestIndex: number = -1
  let bestDistance: number = 0
  for (let i = 0; i < itemWidths.length; i++) {
    const width: number = itemWidths[i]
    if (width <= 0) {
      return -1
    }
    const center: number = offsetX + width / 2
    const distance: number = Math.abs(x - center)
    if (bestIndex < 0 || distance < bestDistance) {
      bestIndex = i
      bestDistance = distance
    }
    offsetX += width + gap
  }
  return bestIndex
}

/**
 * 透镜中心夹取：轨道内 1:1 跟手，越界走橡皮筋衰减（永不越界超过上限）。
 * `trackWidth` 为内容宽（不含容器 padding）。
 */
export function clampLensCenter(centerX: number, lensWidth: number, trackWidth: number): number {
  const minCenter: number = lensWidth / 2
  const maxCenter: number = trackWidth - lensWidth / 2
  if (maxCenter < minCenter) {
    return trackWidth / 2
  }
  if (centerX < minCenter) {
    return minCenter - rubberBand(minCenter - centerX)
  }
  if (centerX > maxCenter) {
    return maxCenter + rubberBand(centerX - maxCenter)
  }
  return centerX
}

function rubberBand(overshoot: number): number {
  if (overshoot <= 0) {
    return 0
  }
  const limit: number = SEG_OVERSHOOT_LIMIT
  return limit * (1 - 1 / (overshoot * SEG_RUBBER_SOFTNESS / limit + 1))
}

/**
 * 果冻形变量 s：宽 ×(1+s)、高 ×(1−0.7s)（面积近似守恒）。
 * 速度单位「项/秒」；刹车（速度幅值缩短）时 s 转负，透镜变高变窄地回弹。
 */
export function lensJellyStretch(velocityInItems: number, brakingInItems: number): number {
  const stretch: number =
    SEG_JELLY_MAX * saturate(Math.abs(velocityInItems) / 3) -
      SEG_JELLY_BRAKING * saturate(brakingInItems / 25)
  if (stretch > SEG_JELLY_MAX) {
    return SEG_JELLY_MAX
  }
  if (stretch < SEG_JELLY_MIN) {
    return SEG_JELLY_MIN
  }
  return stretch
}
