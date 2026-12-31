/**
 * PlanGroupFModel —— 计划组 F 大图封面 + E2 周历大格选择器的纯函数层。
 *
 * 规格真源：F-deep-spec.md（2026-12-27）。本文件只做映射与几何，不持有状态、
 * 不读服务：封面混色公式、封面/行高降级、选择器边距与列距、部位轮次标签、
 * 英文标签（按 plan id + 训练日序号建键，模板 dayLabel 只有中文，不做运行时翻译）、
 * 默认选中（今天训练选今天 / 今天休息选下个训练日）、拖选落位与方向锁定判定。
 * 与安卓同公式同数值，ohosTest 覆盖（PlanGroupFModel.test.ets）。
 */
import { TrainingDay } from '../../../common/services/TrainingPlanService'

/** 封面五色：渐变 top/mid/bot + 杠铃片环外/内（mix 系数见 coverPalette）。 */
export interface CoverPalette {
  top: string
  mid: string
  bot: string
  ringDeep: string
  ringLight: string
}

/**
 * E2 选择器一格（周一→周日共 7 格）。
 * dayIndex = 训练日在 plan.days 中的下标；休息格为 -1。
 * round = 同一训练日一周内第几次出现（三分化 1/2，其余恒 1）。
 */
export interface WeekPickerCell {
  weekdayIndex: number
  dayIndex: number
  isRest: boolean
  isToday: boolean
  round: number
  partZh: string
  partEn: string
  fullZh: string
  fullEn: string
}

/** 默认选中结果：训练日下标 + 所在星期格 + 是否为「下个训练日」（今天休息时）。 */
export interface DefaultDaySelection {
  dayIndex: number
  weekdayIndex: number
  isNext: boolean
}

function createCoverPalette(top: string, mid: string, bot: string, ringDeep: string, ringLight: string): CoverPalette {
  const palette: CoverPalette = {
    top: top,
    mid: mid,
    bot: bot,
    ringDeep: ringDeep,
    ringLight: ringLight
  }
  return palette
}

function createWeekPickerCell(
  weekdayIndex: number,
  dayIndex: number,
  isRest: boolean,
  isToday: boolean,
  round: number,
  partZh: string,
  partEn: string,
  fullZh: string,
  fullEn: string
): WeekPickerCell {
  const cell: WeekPickerCell = {
    weekdayIndex: weekdayIndex,
    dayIndex: dayIndex,
    isRest: isRest,
    isToday: isToday,
    round: round,
    partZh: partZh,
    partEn: partEn,
    fullZh: fullZh,
    fullEn: fullEn
  }
  return cell
}

function createDefaultDaySelection(dayIndex: number, weekdayIndex: number, isNext: boolean): DefaultDaySelection {
  const selection: DefaultDaySelection = {
    dayIndex: dayIndex,
    weekdayIndex: weekdayIndex,
    isNext: isNext
  }
  return selection
}

export function clampNumber(value: number, minValue: number, maxValue: number): number {
  if (value < minValue) {
    return minValue
  }
  if (value > maxValue) {
    return maxValue
  }
  return value
}

function hexChannel(value: number): string {
  const clamped: number = Math.round(clampNumber(value, 0, 255))
  const text: string = clamped.toString(16).toUpperCase()
  return text.length < 2 ? '0' + text : text
}

/**
 * mix(cover, #0F0F0F, t)：每通道向 0x0F 线性混合，四套封面同公式无手调。
 * coverHex 形如 '#43A047'；解析失败时回退 #0F0F0F（不抛错，封面退化为近黑）。
 */
export function mixCoverColor(coverHex: string, t: number): string {
  const ratio: number = clampNumber(t, 0, 1)
  let hex: string = coverHex.trim()
  if (hex.startsWith('#')) {
    hex = hex.substring(1)
  }
  if (hex.length !== 6) {
    return '#0F0F0F'
  }
  const red: number = parseInt(hex.substring(0, 2), 16)
  const green: number = parseInt(hex.substring(2, 4), 16)
  const blue: number = parseInt(hex.substring(4, 6), 16)
  if (isNaN(red) || isNaN(green) || isNaN(blue)) {
    return '#0F0F0F'
  }
  const base: number = 15
  return '#' +
    hexChannel(red * (1 - ratio) + base * ratio) +
    hexChannel(green * (1 - ratio) + base * ratio) +
    hexChannel(blue * (1 - ratio) + base * ratio)
}

/** 封面色板：渐变 top .68 / mid .80 / bot .88，杠铃片环 .50 / .72。 */
export function coverPalette(coverHex: string): CoverPalette {
  return createCoverPalette(
    mixCoverColor(coverHex, 0.68),
    mixCoverColor(coverHex, 0.80),
    mixCoverColor(coverHex, 0.88),
    mixCoverColor(coverHex, 0.50),
    mixCoverColor(coverHex, 0.72)
  )
}

/** 封面高：常态 292；屏高 ≤700 降 232；≤640 降 200。screenH 未知（0）按常态。 */
export function coverHeightForScreen(screenHeight: number): number {
  if (screenHeight > 0 && screenHeight <= 640) {
    return 200
  }
  if (screenHeight > 0 && screenHeight <= 700) {
    return 232
  }
  return 292
}

/** 动作行高：常态 58；小高度（≤700）54。 */
export function exerciseRowHeightForScreen(screenHeight: number): number {
  if (screenHeight > 0 && screenHeight <= 700) {
    return 54
  }
  return 58
}

/** 选择器边距 m：屏宽 ≥360 时 16，<360 时 6（320 宽 pitch 恰为 44.0）。 */
export function pickerMargin(screenWidth: number): number {
  if (screenWidth > 0 && screenWidth < 360) {
    return 6
  }
  return 16
}

/** 选择器列距 pitch = (W − 2m) / 7；格宽 = pitch − 6，格间隙 6。 */
export function pickerPitch(screenWidth: number): number {
  const width: number = screenWidth > 0 ? screenWidth : 414
  return (width - pickerMargin(width) * 2) / 7
}

export function pickerCellWidth(screenWidth: number): number {
  return pickerPitch(screenWidth) - 6
}

/** 星期全名（weekdayIndex 0=周一 … 6=周日）。 */
export function weekdayZh(weekdayIndex: number): string {
  const labels: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日']
  if (weekdayIndex < 0 || weekdayIndex >= labels.length) {
    return ''
  }
  return labels[weekdayIndex]
}

export function weekdayEn(weekdayIndex: number): string {
  const labels: string[] = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
  if (weekdayIndex < 0 || weekdayIndex >= labels.length) {
    return ''
  }
  return labels[weekdayIndex]
}

/** weekdayIndex（0=周一）→ JS getDay 口径（0=周日，1=周一 … 6=周六）。 */
export function jsDayForWeekdayIndex(weekdayIndex: number): number {
  return weekdayIndex === 6 ? 0 : weekdayIndex + 1
}

/** 剥离 dayLabel 的「周X」前缀（五分化「周一 胸部」→「胸部」），标题不重复星期。 */
export function stripWeekPrefix(dayLabel: string): string {
  let text: string = dayLabel.trim()
  if (text.length >= 2 && text.substring(0, 1) === '周') {
    text = text.substring(2).trim()
  }
  return text
}

/**
 * 部位基字：取剥离后首字；「手臂」取「臂」（五分化规格 胸/背/腿/肩/臂，
 * 首字「手」与规格不符，单列此例外）。
 */
export function partBaseZh(strippedLabel: string): string {
  if (strippedLabel === '手臂') {
    return '臂'
  }
  if (strippedLabel.length === 0) {
    return '练'
  }
  return strippedLabel.substring(0, 1)
}

/**
 * 部位标签（中文）：带 A/B 后缀取首字+字母（上A/下B）；
 * 同一训练日一周出现多次加轮次序号（胸1/胸2）；其余取基字。
 */
export function partLabelZh(dayLabel: string, totalOccurrences: number, round: number): string {
  const stripped: string = stripWeekPrefix(dayLabel)
  const lastChar: string = stripped.length > 0 ? stripped.substring(stripped.length - 1) : ''
  if (lastChar === 'A' || lastChar === 'B') {
    return partBaseZh(stripped) + lastChar
  }
  if (totalOccurrences > 1) {
    return partBaseZh(stripped) + round.toString()
  }
  return partBaseZh(stripped)
}

/** 计划名英文（按 plan id 建键；未知 id 回退空串，调用方用模板中文名）。 */
export function planNameEn(planId: string): string {
  if (planId === 'preset_upper_lower') {
    return '2-Day Upper/Lower'
  }
  if (planId === 'preset_ppl') {
    return '3-Day Split'
  }
  if (planId === 'preset_split_4') {
    return '4-Day Split'
  }
  if (planId === 'preset_bro_split') {
    return '5-Day Split'
  }
  return ''
}

/** 目标人群英文（meta；与模板 targetAudience 一一对应）。 */
export function audienceEn(planId: string): string {
  if (planId === 'preset_upper_lower') {
    return 'Intermediate lifters'
  }
  if (planId === 'preset_ppl') {
    return 'Beginners & intermediate lifters'
  }
  if (planId === 'preset_split_4' || planId === 'preset_bro_split') {
    return 'Intermediate to advanced lifters'
  }
  return ''
}

/** 训练日全名英文（按 plan id + 训练日序号建键）。 */
export function dayTitleEn(planId: string, dayIndex: number): string {
  if (planId === 'preset_upper_lower') {
    const titles: string[] = ['Upper A', 'Lower A', 'Upper B', 'Lower B']
    return dayIndex >= 0 && dayIndex < titles.length ? titles[dayIndex] : ''
  }
  if (planId === 'preset_ppl') {
    const titles: string[] = [
      'Chest, Shoulders & Triceps',
      'Back, Rear Delts & Biceps',
      'Legs (posterior focus)'
    ]
    return dayIndex >= 0 && dayIndex < titles.length ? titles[dayIndex] : ''
  }
  if (planId === 'preset_split_4') {
    const titles: string[] = ['Chest + Triceps', 'Back + Biceps', 'Legs', 'Shoulders + Arms']
    return dayIndex >= 0 && dayIndex < titles.length ? titles[dayIndex] : ''
  }
  if (planId === 'preset_bro_split') {
    const titles: string[] = ['Chest', 'Back', 'Legs', 'Shoulders', 'Arms']
    return dayIndex >= 0 && dayIndex < titles.length ? titles[dayIndex] : ''
  }
  return ''
}

/** 部位标签英文（E2 规格表；三分化带轮次序号）。 */
export function partLabelEn(planId: string, dayIndex: number, round: number): string {
  if (planId === 'preset_upper_lower') {
    const labels: string[] = ['UA', 'LA', 'UB', 'LB']
    return dayIndex >= 0 && dayIndex < labels.length ? labels[dayIndex] : 'Train'
  }
  if (planId === 'preset_ppl') {
    const labels: string[] = ['Push', 'Pull', 'Legs']
    const base: string = dayIndex >= 0 && dayIndex < labels.length ? labels[dayIndex] : 'Train'
    return base + round.toString()
  }
  if (planId === 'preset_split_4') {
    const labels: string[] = ['Chest', 'Back', 'Legs', 'Shldr']
    return dayIndex >= 0 && dayIndex < labels.length ? labels[dayIndex] : 'Train'
  }
  if (planId === 'preset_bro_split') {
    const labels: string[] = ['Chest', 'Back', 'Legs', 'Shldr', 'Arms']
    return dayIndex >= 0 && dayIndex < labels.length ? labels[dayIndex] : 'Train'
  }
  return 'Train'
}

/**
 * 构建 7 格（周一→周日）：格对应哪个训练日由模板 dayOfWeek 决定，
 * 无训练日覆盖的星期为休息格。todayJsDay 为 JS getDay（0=周日）。
 */
export function buildWeekPickerCells(planId: string, days: TrainingDay[], todayJsDay: number): WeekPickerCell[] {
  const dayIndexByWeekday: number[] = []
  for (let weekdayIndex = 0; weekdayIndex < 7; weekdayIndex++) {
    const jsDay: number = jsDayForWeekdayIndex(weekdayIndex)
    let matched: number = -1
    for (let dayIndex = 0; dayIndex < days.length; dayIndex++) {
      const week: number[] | undefined = days[dayIndex].dayOfWeek
      if (week !== undefined && week.indexOf(jsDay) >= 0) {
        matched = dayIndex
        break
      }
    }
    dayIndexByWeekday.push(matched)
  }
  const cells: WeekPickerCell[] = []
  for (let weekdayIndex = 0; weekdayIndex < 7; weekdayIndex++) {
    const dayIndex: number = dayIndexByWeekday[weekdayIndex]
    const isToday: boolean = jsDayForWeekdayIndex(weekdayIndex) === todayJsDay
    if (dayIndex < 0) {
      cells.push(createWeekPickerCell(weekdayIndex, -1, true, isToday, 0, '休', 'Rest', '休息', 'Rest'))
      continue
    }
    let totalOccurrences: number = 0
    let round: number = 0
    for (let scan = 0; scan < 7; scan++) {
      if (dayIndexByWeekday[scan] === dayIndex) {
        totalOccurrences++
        if (scan <= weekdayIndex) {
          round++
        }
      }
    }
    const dayLabel: string = days[dayIndex].dayLabel
    cells.push(createWeekPickerCell(
      weekdayIndex,
      dayIndex,
      false,
      isToday,
      round,
      partLabelZh(dayLabel, totalOccurrences, round),
      partLabelEn(planId, dayIndex, round),
      stripWeekPrefix(dayLabel),
      dayTitleEn(planId, dayIndex)
    ))
  }
  return cells
}

/**
 * 默认选中：今天训练选今天；今天休息选下个排期训练日（跨周回绕），
 * isNext 标记供标题「下个训练日 · …」。无任何训练格时 dayIndex = -1。
 */
export function defaultDaySelection(cells: WeekPickerCell[]): DefaultDaySelection {
  let todayWeekday: number = -1
  for (let index = 0; index < cells.length; index++) {
    if (cells[index].isToday) {
      todayWeekday = index
      break
    }
  }
  if (todayWeekday >= 0 && !cells[todayWeekday].isRest) {
    return createDefaultDaySelection(cells[todayWeekday].dayIndex, todayWeekday, false)
  }
  const start: number = todayWeekday >= 0 ? todayWeekday : 6
  for (let step = 1; step <= 7; step++) {
    const index: number = (start + step) % 7
    if (index < cells.length && !cells[index].isRest) {
      return createDefaultDaySelection(cells[index].dayIndex, index, true)
    }
  }
  return createDefaultDaySelection(-1, -1, false)
}

/** 容器坐标 x（选择器左缘为 0）落在哪一格的热区（热区宽 = pitch，含格间隙）。 */
export function cellIndexAtX(x: number, pitch: number): number {
  if (pitch <= 0) {
    return 0
  }
  return Math.round(clampNumber(Math.floor(x / pitch), 0, 6))
}

/**
 * 点按落点（与安卓 pickerTapTarget 同口径）：按 pitch 热区定位；
 * 休息格或已是当前选中格返回 -1（无动作）。currentSelectedWeekday
 * 必须传手势发生时的最新选中值，选别天后点回周一应返回 0。
 */
export function tapTargetWeekday(
  cells: WeekPickerCell[],
  x: number,
  pitch: number,
  currentSelectedWeekday: number
): number {
  const weekday: number = cellIndexAtX(x, pitch)
  if (weekday < 0 || weekday >= cells.length) {
    return -1
  }
  if (cells[weekday].isRest || weekday === currentSelectedWeekday) {
    return -1
  }
  return weekday
}

/**
 * 拖选落位：距拖块中心最近的训练格（休息格可穿越、不可落位）。
 * centerX 为容器坐标（格在 pitch 槽内居中，格心 = i*pitch + pitch/2，
 * 左右各留 3 间隙）；无训练格返回 -1。cellWidth 保留作几何口径说明。
 */
export function nearestTrainingWeekday(cells: WeekPickerCell[], centerX: number, pitch: number, cellWidth: number): number {
  let bestIndex: number = -1
  let bestDistance: number = -1
  for (let index = 0; index < cells.length; index++) {
    if (cells[index].isRest) {
      continue
    }
    const cellCenter: number = index * pitch + pitch / 2
    const distance: number = Math.abs(centerX - cellCenter)
    if (bestIndex < 0 || distance < bestDistance) {
      bestIndex = index
      bestDistance = distance
    }
  }
  return bestIndex
}

/**
 * 方向锁定判定：0 = 未决（位移 ≤10），1 = 横拖锁定，2 = 纵滚释放。
 * 规格：位移 >10 且 |dx| > |dy|×1.2 锁定横拖，否则释放纵滚。
 */
export function dragDirectionDecision(dx: number, dy: number): number {
  const distance: number = Math.sqrt(dx * dx + dy * dy)
  if (distance <= 10) {
    return 0
  }
  if (Math.abs(dx) > Math.abs(dy) * 1.2) {
    return 1
  }
  return 2
}
