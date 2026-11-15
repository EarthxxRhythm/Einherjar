/**
 * ReviewChartPalette —— 回顾页的图表色阶与屏内色值常量。
 *
 * 拆自 ReviewContent.ets（:86-120）。**只搬运、不改值**：这些色阶与 Android 侧图表逐值对等，
 * 由 `check-parity.mjs` 守护；`check-code-rules` 的裸字面量规则只抓「属性实参位置的裸色值」，
 * 命名常量放行，故集中在此供挂载它的图表组件取用。
 */
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'

/** 肌肉地图三模式的实心色阶（低 → 高四档）。 */
export const BALANCE_FILLS: string[] = ['#3A705E', '#429B77', '#49C48F', PrototypeTokens.ACCENT]
export const FATIGUE_FILLS: string[] = ['#66644A', PrototypeTokens.GOLD_BRIGHT, '#E5B878', '#F0A48A']
export const STRENGTH_FILLS: string[] = ['#3A705E', '#429B77', '#49C48F', PrototypeTokens.GOLD_BRIGHT]
/** 肌肉地图三模式的图例色阶（低 → 高四档）。 */
export const BALANCE_LEGEND: string[] = ['#2F6655', '#3B9572', '#45C18D', PrototypeTokens.ACCENT]
// 疲劳图例 L1 跟翡翠档（安卓 `legendFatigue` 注释：l1 未覆盖，仍取 `legendL1`）。
export const FATIGUE_LEGEND: string[] = ['#2F6655', PrototypeTokens.GOLD_BRIGHT, '#E5B878', '#F0A48A']
export const STRENGTH_LEGEND: string[] = ['#2F6655', '#3B9572', '#45C18D', PrototypeTokens.GOLD_BRIGHT]
/** 人体轮廓填充 / 路径描边 / 无训练量部位的基础填充。 */
export const SILHOUETTE_FILL: string = '#3F454A'
export const BODY_PATH_STROKE: string = '#171D24'
export const MUSCLE_BASE_FILL: string = '#30353B'
/** 选中部位的描边色。 */
export const SELECTED_MUSCLE_STROKE: string = PrototypeTokens.TEXT_HI

/**
 * 次级 / 三级文字：与安卓 `FtReviewColors.label2` / `label3` 同值（带一点冷绿的暖白）。
 *
 * 屏内原本直接用 `WHITE_A62` / `WHITE_A40`（纯白 α 档）。两者 alpha 相同、RGB 略有差异，
 * 在鸿蒙冷翠绿底色上暖白更协调——这是安卓侧已经定过的取值，按对齐口径搬过来。
 */
export const REVIEW_LABEL2: string = '#9EF3FBF7'
export const REVIEW_LABEL3: string = '#66F3FBF7'
/** 两个弹窗的面板底：与安卓 `FtColor.surface` 对齐（原为 `BG_INK_WELCOME #10171B`）。 */
export const REVIEW_MODAL_SURFACE: string = '#171717'
/** 目标体重输入框底：与安卓 `FtColor.surfaceStat` 对齐（原为 `#171D24`）。 */
export const REVIEW_INPUT_SURFACE: string = '#1D1D1D'
