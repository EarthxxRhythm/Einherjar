/**
 * ReviewChartPalette —— 回顾页的图表色阶与屏内色值常量。
 *
 * 一期改造后肌群图只有一个真口径：按距上次训练天数着色（旧平衡/疲劳/力量
 * 三模式共用同一份组数、只是换色换词，已删除）。五档与安卓 FtReviewColors
 * 同值：等级 0 未练过（灰）/ 1 ≥14天（警示橙）/ 2 7–13天（黄）/
 * 3 3–6天（绿）/ 4 ≤2天（品牌绿），越久越警示、越新越亮。
 * 命名常量集中在此，避免裸色值散落在组件属性位置。
 */
import { ColorTokens } from '../../../../common/styles/DesignTokens'
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'

/** 未练过部位的基础填充（灰，与安卓 FtReviewColors.bmBase 同值）。 */
export const MUSCLE_BASE_FILL: string = '#2A2A2A'
/**
 * 肌群距上次天数五档实心色，下标即等级（0 未练过 / 1 ≥14天警示橙 /
 * 2 7–13天黄 / 3 3–6天绿 / 4 ≤2天品牌绿），与安卓
 * FtReviewColors.recencyLevels 逐值一致。
 */
export const RECENCY_FILLS: string[] = [
  MUSCLE_BASE_FILL, '#8A5A3B', '#D9C86B', '#49C48F', PrototypeTokens.ACCENT
]
/** 五档图例色：与身体图同源同色，展示序近 → 远（等级 4..0，与安卓图例同序）。 */
export const RECENCY_LEGEND: string[] = [
  RECENCY_FILLS[4], RECENCY_FILLS[3], RECENCY_FILLS[2], RECENCY_FILLS[1], RECENCY_FILLS[0]
]
/** 图例档位标注（与 RECENCY_LEGEND 同序，与安卓 strings 同文案）。 */
export const RECENCY_LEGEND_LABELS: string[] = ['≤2天', '3–6天', '7–13天', '14天+', '未练过']
/** 人体轮廓填充 / 路径描边。 */
export const SILHOUETTE_FILL: string = '#3F454A'
export const BODY_PATH_STROKE: string = '#171D24'
/** 选中部位的描边色。 */
export const SELECTED_MUSCLE_STROKE: string = PrototypeTokens.TEXT_HI

/**
 * 次级 / 三级文字：与安卓 `FtReviewColors.label2` / `label3` 同值（带一点冷绿的暖白）。
 */
export const REVIEW_LABEL2: string = '#9EF3FBF7'
export const REVIEW_LABEL3: string = '#66F3FBF7'
/** 弹窗面板底：v2 悬浮级。 */
export const REVIEW_MODAL_SURFACE: string = ColorTokens.SURFACE_LEVEL_FLOATING
/** 目标体重输入框底：v2 块级。 */
export const REVIEW_INPUT_SURFACE: string = ColorTokens.SURFACE_LEVEL_BLOCK
