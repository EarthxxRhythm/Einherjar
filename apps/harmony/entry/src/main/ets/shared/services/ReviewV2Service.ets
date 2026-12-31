/**
 * ReviewV2Service —— 回顾页一期改造的纯聚合（B 结论 / D 计划执行 / A 进步叙事 /
 * C 肌群状态）。
 *
 * 口径（双端统一，见回顾页内容审计与新提案）：
 * - 周/月透镜管辖两张周期卡：B 结论 / D 计划执行（周 7 格、月全部日期）；
 *   A 进步 / C 肌群 / 努力 / 体重为状态型，
 *   不随透镜，恒定窗口并在卡面标注。
 * - 完成率 = 组完成率，只统计 notes 里同时带 `completed_sets=` 与
 *   `target_sets=`（且 target > 0）的会话。写入端已核实：
 *   `ActiveWorkoutService.createCompletedSession` 是新会话的唯一拼装点，
 *   `createSessionNotes(completed, totalTarget)` 恒写两段，completed 只数
 *   已完成正式组（排除热身）、target 为计划正式组总数；持久化桥原样透传
 *   notes。缺段的历史/导入会话不参与分子分母，绝不回落成假 100%
 *   （旧 ReviewInsightsService 的 target 回落 completed 即此问题，本服务不沿用）。
 * - 容量 = 非热身组 weight × reps（kg·次），走 ReviewService.calculateVolume；
 *   会话无 sets 明细时回落 session.totalVolume（与既有服务同口径）。
 * - 肌群组数排除热身组，primary 权重 1、secondary 权重 0.5（同组同部位取大不叠加）；
 *   身体图按距上次训练天数着色，欠练 Top3 按粗肌群（内容库的 6 个肌群 id）。
 * - PR 事件：按会话折叠，某动作本场最佳 e1RM / 最大重量超过此前历史最佳才算突破；
 *   首次记录是基线不是 PR。近 90 天、最多 5 条。
 *
 * 纯函数、无 IO：动作名与肌群解析由调用方注入，便于 ohosTest 单测。
 */
import { WorkoutSession, WorkoutSet, estimateOneRepMax } from '../models/TrainingModels'
import ReviewService from './ReviewService'
import { resolveWeekStart, WeekStart } from '../../common/utils/WeekUtils'

const DAY_MS: number = 86400000

/** B 卡周期统计（周或自然月，含与上一周期的容量环比）。 */
export interface ReviewPeriodStats {
  sessionCount: number
  durationMinutes: number
  /** 容量，量纲 kg·次；展示吨走 ReviewService.formatVolumeTons。 */
  volumeKgReps: number
  /** 组完成率（%）；hasCompletion 为 false 时无意义，展示 `—`。 */
  completionRate: number
  hasCompletion: boolean
  completedSets: number
  targetSets: number
  /** 容量环比（%）；hasVolumeDelta 为 false 时省略该分句。 */
  volumeDeltaPercent: number
  hasVolumeDelta: boolean
}

/**
 * D 卡一格：周模式为周一至周日 7 格，月模式为本月全部日期（同一结构）。
 * weekdayLabel 为该日星期单字（月模式首行对齐与读屏都靠它）。state 见
 * createPlanWeek 注释。
 */
export interface PlanWeekCell {
  weekdayLabel: string
  dayOfMonth: number
  isPlanned: boolean
  isToday: boolean
  isFuture: boolean
  hasSession: boolean
  hasPlanSession: boolean
  state: string
}

export interface PlanWeekSummary {
  hasPlan: boolean
  cells: PlanWeekCell[]
  /** 截至今天（含）的计划日数。 */
  plannedElapsed: number
  /** 其中已按计划完成的计划日数。 */
  plannedDone: number
  /** 计划日完成率（%）；-1 = 尚无已到期计划日，展示 `—`。 */
  completionRate: number
}

/** A 卡一条 PR 突破事件（kind: 'e1rm' / 'weight' / 'both'）。 */
export interface PrEvent {
  exerciseId: string
  exerciseName: string
  kind: string
  e1rmKg: number
  weightKg: number
  previousE1rmKg: number
  previousWeightKg: number
  dateText: string
  startedAt: number
}

export interface ReviewMilestones {
  totalVolumeKgReps: number
  totalSessions: number
  totalReps: number
  /** 无任何 sets 明细时 reps 不可知，展示 `—` 而不是 0。 */
  hasReps: boolean
}

/** 动作的肌群归属（内容库粗肌群 id，如 muscle_chest）。 */
export interface ExerciseMuscles {
  primary: string[]
  secondary: string[]
}

/** 粗肌群状态；daysSince = -1 表示未练过。 */
export interface MuscleGroupStatus {
  muscleId: string
  label: string
  daysSince: number
  weightedSets4w: number
  lastTrainedAt: number
}

/** 身体图部位状态（与调用方传入的 partKeys 同序）；level 见 recencyLevel（0=未练过，1..4 距上次越近越高）。 */
export interface MusclePartStatus {
  key: string
  daysSince: number
  weightedSets4w: number
  level: number
}

export interface MuscleStatusSummary {
  /** 是否有任何可映射到肌群的正式组；false 时整卡空态，不列「未练过」清单。 */
  hasData: boolean
  /** 粗肌群按欠练程度降序（未练过最前，其次天数多、近4周组数少）。 */
  groups: MuscleGroupStatus[]
  parts: MusclePartStatus[]
}

/** 内容库 6 个粗肌群的固定顺序与显示名（欠练同值时按此序，稳定不漂移）。 */
const COARSE_MUSCLE_IDS: string[] = [
  'muscle_chest', 'muscle_back', 'muscle_shoulders', 'muscle_arms', 'muscle_legs', 'muscle_core'
]
const COARSE_MUSCLE_LABELS: string[] = ['胸', '背', '肩', '手臂', '腿', '核心']

class ReviewV2Service {
  createEmptyPeriodStats(): ReviewPeriodStats {
    const stats: ReviewPeriodStats = {
      sessionCount: 0, durationMinutes: 0, volumeKgReps: 0,
      completionRate: 0, hasCompletion: false, completedSets: 0, targetSets: 0,
      volumeDeltaPercent: 0, hasVolumeDelta: false
    }
    return stats
  }

  createEmptyPlanWeek(): PlanWeekSummary {
    const summary: PlanWeekSummary = {
      hasPlan: false, cells: [], plannedElapsed: 0, plannedDone: 0, completionRate: -1
    }
    return summary
  }

  /** D 卡月模式空态（与周模式同结构，cells 装载后为本月全部日期）。 */
  createEmptyPlanMonth(): PlanWeekSummary {
    return this.createEmptyPlanWeek()
  }

  createEmptyMilestones(): ReviewMilestones {
    const milestones: ReviewMilestones = {
      totalVolumeKgReps: 0, totalSessions: 0, totalReps: 0, hasReps: false
    }
    return milestones
  }

  createEmptyMuscleStatus(): MuscleStatusSummary {
    const summary: MuscleStatusSummary = { hasData: false, groups: [], parts: [] }
    return summary
  }

  // ── B 结论卡 ──────────────────────────────────────────────────────────

  /**
   * 周期统计。scale='week'：周窗口由设置 weekStart 决定（与既有周趋势同口径），
   * 环比上一周；scale='month'：自然月，环比上一个自然月。
   */
  createPeriodStats(
    sessions: WorkoutSession[],
    scale: string,
    now: number,
    weekStart: WeekStart
  ): ReviewPeriodStats {
    const currentStart: number = this.periodStart(scale, now, weekStart, 0)
    const currentEnd: number = this.periodStart(scale, now, weekStart, 1)
    const previousStart: number = this.periodStart(scale, now, weekStart, -1)
    const stats: ReviewPeriodStats = {
      sessionCount: 0,
      durationMinutes: 0,
      volumeKgReps: 0,
      completionRate: 0,
      hasCompletion: false,
      completedSets: 0,
      targetSets: 0,
      volumeDeltaPercent: 0,
      hasVolumeDelta: false
    }
    let durationSeconds: number = 0
    let previousVolume: number = 0
    for (let index = 0; index < sessions.length; index++) {
      const session: WorkoutSession = sessions[index]
      if (session.startedAt >= previousStart && session.startedAt < currentStart) {
        previousVolume += this.sessionVolume(session)
        continue
      }
      if (session.startedAt < currentStart || session.startedAt >= currentEnd) {
        continue
      }
      stats.sessionCount += 1
      durationSeconds += session.durationSeconds
      stats.volumeKgReps += this.sessionVolume(session)
      const completed: number = this.notesNumber(session.notes, 'completed_sets=')
      const target: number = this.notesNumber(session.notes, 'target_sets=')
      if (completed >= 0 && target > 0) {
        stats.completedSets += completed
        stats.targetSets += target
      }
    }
    stats.durationMinutes = Math.round(durationSeconds / 60)
    if (stats.targetSets > 0) {
      stats.hasCompletion = true
      stats.completionRate = Math.round(stats.completedSets * 100 / stats.targetSets)
    }
    // 环比只在两期都有真实容量时成立：上期为 0 是「无基线」，本期为 0（纯自重）
    // 不是「容量跌没了」，两种都省略分句而不是报假百分比。
    if (previousVolume > 0 && stats.volumeKgReps > 0) {
      stats.hasVolumeDelta = true
      stats.volumeDeltaPercent =
        Math.round((stats.volumeKgReps - previousVolume) * 100 / previousVolume)
    }
    return stats
  }

  /**
   * 一句话结论：完成率 / 容量环比 / 欠练肌群三类分句，缺失的省略；
   * 全缺失且无历史时给体面空态。topMuscleDays：-2 无欠练信息，-1 未练过，
   * >=0 距上次天数（<4 天不算欠练，不进句子）。
   */
  createConclusionText(
    scale: string,
    stats: ReviewPeriodStats,
    hasHistory: boolean,
    topMuscleLabel: string,
    topMuscleDays: number
  ): string {
    if (!hasHistory) {
      return '完成第一次训练后，这里会生成你的周期结论。'
    }
    const periodLabel: string = scale === 'month' ? '本月' : '本周'
    const previousLabel: string = scale === 'month' ? '上月' : '上周'
    const clauses: string[] = []
    if (stats.sessionCount === 0) {
      clauses.push(periodLabel + '还没有训练记录')
    } else {
      if (stats.hasCompletion) {
        clauses.push(periodLabel + '组完成率 ' + stats.completionRate.toString() + '%')
      }
      if (stats.hasVolumeDelta) {
        if (stats.volumeDeltaPercent === 0) {
          clauses.push('容量与' + previousLabel + '持平')
        } else {
          const sign: string = stats.volumeDeltaPercent > 0 ? '+' : ''
          clauses.push('容量比' + previousLabel + ' ' + sign +
            stats.volumeDeltaPercent.toString() + '%')
        }
      }
    }
    if (topMuscleLabel.length > 0 && topMuscleDays === -1) {
      clauses.push(topMuscleLabel + '未练过')
    } else if (topMuscleLabel.length > 0 && topMuscleDays >= 4) {
      clauses.push(topMuscleLabel + ' ' + topMuscleDays.toString() + ' 天没练')
    }
    if (clauses.length === 0) {
      return periodLabel + '已完成 ' + stats.sessionCount.toString() + ' 次训练。'
    }
    return clauses.join('，') + '。'
  }

  // ── D 计划执行卡 ──────────────────────────────────────────────────────

  /**
   * 本周（周一至周日）计划执行格。plannedWeekdays 用 JS getDay 口径
   * （0=周日…6=周六，计划 dayOfWeek 同口径）；planIds 为当前计划的等价 id 集
   * （UserPlan.id + 预置 id）。格状态：
   * done 计划日且有本计划会话（勾）/ trainedOffPlan 计划日练了但非本计划（绿点）/
   * missed 计划日已到期未练（灰）/ plannedFuture 计划日未到期（空心）/
   * extra 非计划日有训练（绿点）/ rest 非计划日无训练。
   * 完成率 = 已完成计划日 / 截至今天的计划日，未到期不进分母；
   * 绿点（trainedOffPlan / extra）不算完成。
   * 注意 D 卡周界恒周一至周日，不随设置 weekStart（与 B/E 的设置周界不同，
   * 双端同口径）；月模式见 createPlanMonth，状态与分母语义完全一致。
   */
  createPlanWeek(
    sessions: WorkoutSession[],
    plannedWeekdays: number[],
    planIds: string[],
    hasPlan: boolean,
    now: number
  ): PlanWeekSummary {
    const monday: Date = resolveWeekStart(new Date(now), 'monday')
    return this.createPlanPeriod(sessions, plannedWeekdays, planIds, hasPlan, now, monday, 7)
  }

  /**
   * 本月（自然月全部日期）计划执行格，返回结构与 createPlanWeek 相同：
   * cells = 本月 1 日至月末（28–31 格），完成率分母 = 已到期计划日
   * （含今天），未来计划日不进分母，绿点不算完成。
   */
  createPlanMonth(
    sessions: WorkoutSession[],
    plannedWeekdays: number[],
    planIds: string[],
    hasPlan: boolean,
    now: number
  ): PlanWeekSummary {
    const date: Date = new Date(now)
    const monthStart: Date = new Date(date.getFullYear(), date.getMonth(), 1)
    const dayCount: number = new Date(date.getFullYear(), date.getMonth() + 1, 0).getDate()
    return this.createPlanPeriod(
      sessions, plannedWeekdays, planIds, hasPlan, now, monthStart, dayCount)
  }

  /** D 卡公共周期逻辑：从 startDate 起连续 dayCount 天逐日对照计划与实际。 */
  private createPlanPeriod(
    sessions: WorkoutSession[],
    plannedWeekdays: number[],
    planIds: string[],
    hasPlan: boolean,
    now: number,
    startDate: Date,
    dayCount: number
  ): PlanWeekSummary {
    const todayStart: number = this.startOfDay(now)
    // JS getDay 口径下标：0=周日…6=周六。
    const weekdayLabels: string[] = ['日', '一', '二', '三', '四', '五', '六']
    const cells: PlanWeekCell[] = []
    let plannedElapsed: number = 0
    let plannedDone: number = 0
    for (let offset = 0; offset < dayCount; offset++) {
      const date: Date =
        new Date(startDate.getFullYear(), startDate.getMonth(), startDate.getDate() + offset)
      const dayStart: number = date.getTime()
      const dayEnd: number = new Date(date.getFullYear(), date.getMonth(), date.getDate() + 1).getTime()
      const isPlanned: boolean = hasPlan && plannedWeekdays.indexOf(date.getDay()) >= 0
      let hasSession: boolean = false
      let hasPlanSession: boolean = false
      for (let index = 0; index < sessions.length; index++) {
        const session: WorkoutSession = sessions[index]
        if (session.startedAt < dayStart || session.startedAt >= dayEnd) {
          continue
        }
        hasSession = true
        if (planIds.indexOf(session.planId) >= 0) {
          hasPlanSession = true
        }
      }
      const isFuture: boolean = dayStart > todayStart
      let state: string = 'rest'
      if (isPlanned && hasPlanSession) {
        state = 'done'
      } else if (isPlanned && hasSession) {
        state = 'trainedOffPlan'
      } else if (isPlanned && isFuture) {
        state = 'plannedFuture'
      } else if (isPlanned) {
        state = 'missed'
      } else if (hasSession) {
        state = 'extra'
      }
      if (isPlanned && !isFuture) {
        plannedElapsed += 1
        if (hasPlanSession) {
          plannedDone += 1
        }
      }
      const cell: PlanWeekCell = {
        weekdayLabel: weekdayLabels[date.getDay()],
        dayOfMonth: date.getDate(),
        isPlanned: isPlanned,
        isToday: dayStart === todayStart,
        isFuture: isFuture,
        hasSession: hasSession,
        hasPlanSession: hasPlanSession,
        state: state
      }
      cells.push(cell)
    }
    const summary: PlanWeekSummary = {
      hasPlan: hasPlan,
      cells: cells,
      plannedElapsed: plannedElapsed,
      plannedDone: plannedDone,
      completionRate: plannedElapsed > 0 ? Math.round(plannedDone * 100 / plannedElapsed) : -1
    }
    return summary
  }

  // ── A 进步叙事卡 ──────────────────────────────────────────────────────

  /**
   * 近 windowDays 天 PR 突破事件（新→旧，最多 limit 条）。
   * 按会话折叠：同一动作一场内多次刷新只记本场最佳对历史最佳的一次突破；
   * e1RM 取整口径与 PersonalRecordService 一致（Math.round）。
   */
  createPrEvents(
    sessions: WorkoutSession[],
    now: number,
    resolveName: (exerciseId: string) => string,
    limit: number = 5,
    windowDays: number = 90
  ): PrEvent[] {
    const sorted: WorkoutSession[] = sessions.slice()
    sorted.sort((a: WorkoutSession, b: WorkoutSession) => a.startedAt - b.startedAt)
    const windowStart: number = now - windowDays * DAY_MS
    const exerciseIds: string[] = []
    const bestE1rm: number[] = []
    const bestWeight: number[] = []
    const events: PrEvent[] = []
    for (let sessionIndex = 0; sessionIndex < sorted.length; sessionIndex++) {
      const session: WorkoutSession = sorted[sessionIndex]
      // 本场每动作最佳（先算完再与历史比，避免场内逐组连环报 PR）。
      const sessionIds: string[] = []
      const sessionE1rm: number[] = []
      const sessionWeight: number[] = []
      for (let setIndex = 0; setIndex < session.sets.length; setIndex++) {
        const set: WorkoutSet = session.sets[setIndex]
        if (set.exerciseId.length === 0 || set.isWarmup || set.weight <= 0 || set.reps <= 0) {
          continue
        }
        const e1rm: number = Math.round(estimateOneRepMax(set.weight, set.reps))
        const at: number = sessionIds.indexOf(set.exerciseId)
        if (at < 0) {
          sessionIds.push(set.exerciseId)
          sessionE1rm.push(e1rm)
          sessionWeight.push(set.weight)
        } else {
          if (e1rm > sessionE1rm[at]) {
            sessionE1rm[at] = e1rm
          }
          if (set.weight > sessionWeight[at]) {
            sessionWeight[at] = set.weight
          }
        }
      }
      for (let index = 0; index < sessionIds.length; index++) {
        const exerciseId: string = sessionIds[index]
        const at: number = exerciseIds.indexOf(exerciseId)
        const previousE1rm: number = at < 0 ? 0 : bestE1rm[at]
        const previousWeight: number = at < 0 ? 0 : bestWeight[at]
        const e1rmBreak: boolean = previousE1rm > 0 && sessionE1rm[index] > previousE1rm
        const weightBreak: boolean = previousWeight > 0 && sessionWeight[index] > previousWeight
        if ((e1rmBreak || weightBreak) && session.startedAt >= windowStart) {
          const event: PrEvent = {
            exerciseId: exerciseId,
            exerciseName: resolveName(exerciseId),
            kind: e1rmBreak && weightBreak ? 'both' : (e1rmBreak ? 'e1rm' : 'weight'),
            e1rmKg: sessionE1rm[index],
            weightKg: sessionWeight[index],
            previousE1rmKg: previousE1rm,
            previousWeightKg: previousWeight,
            dateText: this.formatMonthDay(session.startedAt),
            startedAt: session.startedAt
          }
          events.push(event)
        }
        if (at < 0) {
          exerciseIds.push(exerciseId)
          bestE1rm.push(sessionE1rm[index])
          bestWeight.push(sessionWeight[index])
        } else {
          if (sessionE1rm[index] > bestE1rm[at]) {
            bestE1rm[at] = sessionE1rm[index]
          }
          if (sessionWeight[index] > bestWeight[at]) {
            bestWeight[at] = sessionWeight[index]
          }
        }
      }
    }
    events.sort((a: PrEvent, b: PrEvent) => b.startedAt - a.startedAt)
    return events.slice(0, limit)
  }

  /** 累计里程碑：累计容量 / 累计 sessions / 总 reps（非热身组）。 */
  createMilestones(sessions: WorkoutSession[]): ReviewMilestones {
    const milestones: ReviewMilestones = {
      totalVolumeKgReps: 0,
      totalSessions: sessions.length,
      totalReps: 0,
      hasReps: false
    }
    for (let index = 0; index < sessions.length; index++) {
      const session: WorkoutSession = sessions[index]
      milestones.totalVolumeKgReps += this.sessionVolume(session)
      if (session.sets.length > 0) {
        milestones.hasReps = true
        milestones.totalReps += ReviewService.calculateTotalReps(session.sets)
      }
    }
    return milestones
  }

  // ── C 肌群状态卡 ──────────────────────────────────────────────────────

  /**
   * 肌群状态：粗肌群欠练排序 + 身体图部位距上次天数等级。
   * partKeys 为身体图部位顺序（调用方 MM_MUSCLE_KEYS）；粗肌群到部位的展开
   * 沿用既有映射（ReviewInsightsService.mapMuscleIdToBodyParts 同表），
   * 另加直通：肌群 id 本身就是部位 key 时映射到自身（细肌群数据出现时不丢）。
   * 近4周加权组数窗口 = 最近 28 天；距上次天数按本地自然日差。
   */
  createMuscleStatus(
    sessions: WorkoutSession[],
    now: number,
    partKeys: string[],
    resolveMuscles: (exerciseId: string) => ExerciseMuscles
  ): MuscleStatusSummary {
    const groupIds: string[] = COARSE_MUSCLE_IDS.slice()
    const groupLabels: string[] = COARSE_MUSCLE_LABELS.slice()
    const groupLastAt: number[] = []
    const groupWeighted: number[] = []
    for (let index = 0; index < groupIds.length; index++) {
      groupLastAt.push(0)
      groupWeighted.push(0)
    }
    const partLastAt: number[] = []
    const partWeighted: number[] = []
    for (let index = 0; index < partKeys.length; index++) {
      partLastAt.push(0)
      partWeighted.push(0)
    }
    const weightedWindowStart: number = now - 28 * DAY_MS
    let hasData: boolean = false
    for (let sessionIndex = 0; sessionIndex < sessions.length; sessionIndex++) {
      const session: WorkoutSession = sessions[sessionIndex]
      for (let setIndex = 0; setIndex < session.sets.length; setIndex++) {
        const set: WorkoutSet = session.sets[setIndex]
        if (set.isWarmup || set.reps <= 0 || set.exerciseId.length === 0) {
          continue
        }
        const muscles: ExerciseMuscles = resolveMuscles(set.exerciseId)
        // 本组对每个粗肌群的权重（primary 1 / secondary 0.5，同 id 取大）。
        const setGroupIds: string[] = []
        const setGroupWeights: number[] = []
        this.accumulateWeight(setGroupIds, setGroupWeights, muscles.primary, 1)
        this.accumulateWeight(setGroupIds, setGroupWeights, muscles.secondary, 0.5)
        if (setGroupIds.length === 0) {
          continue
        }
        hasData = true
        const inWindow: boolean = session.startedAt >= weightedWindowStart
        const setPartKeys: string[] = []
        const setPartWeights: number[] = []
        for (let groupIndex = 0; groupIndex < setGroupIds.length; groupIndex++) {
          const muscleId: string = setGroupIds[groupIndex]
          const weight: number = setGroupWeights[groupIndex]
          let at: number = groupIds.indexOf(muscleId)
          if (at < 0) {
            groupIds.push(muscleId)
            groupLabels.push(muscleId)
            groupLastAt.push(0)
            groupWeighted.push(0)
            at = groupIds.length - 1
          }
          if (session.startedAt > groupLastAt[at]) {
            groupLastAt[at] = session.startedAt
          }
          if (inWindow) {
            groupWeighted[at] += weight
          }
          const parts: string[] = this.mapMuscleIdToBodyParts(muscleId, partKeys)
          this.accumulateWeight(setPartKeys, setPartWeights, parts, weight)
        }
        for (let partIndex = 0; partIndex < setPartKeys.length; partIndex++) {
          const at: number = partKeys.indexOf(setPartKeys[partIndex])
          if (at < 0) {
            continue
          }
          if (session.startedAt > partLastAt[at]) {
            partLastAt[at] = session.startedAt
          }
          if (inWindow) {
            partWeighted[at] += setPartWeights[partIndex]
          }
        }
      }
    }
    const groups: MuscleGroupStatus[] = []
    for (let index = 0; index < groupIds.length; index++) {
      const group: MuscleGroupStatus = {
        muscleId: groupIds[index],
        label: groupLabels[index],
        daysSince: groupLastAt[index] > 0 ? this.calendarDaysBetween(groupLastAt[index], now) : -1,
        weightedSets4w: groupWeighted[index],
        lastTrainedAt: groupLastAt[index]
      }
      groups.push(group)
    }
    // 欠练降序：未练过最前 → 天数多 → 近4周组数少；同值保持固定肌群序（稳定插入）。
    const ordered: MuscleGroupStatus[] = []
    for (let index = 0; index < groups.length; index++) {
      let insertAt: number = ordered.length
      for (let cursor = 0; cursor < ordered.length; cursor++) {
        if (this.isMoreNeglected(groups[index], ordered[cursor])) {
          insertAt = cursor
          break
        }
      }
      ordered.splice(insertAt, 0, groups[index])
    }
    const parts: MusclePartStatus[] = []
    for (let index = 0; index < partKeys.length; index++) {
      const daysSince: number =
        partLastAt[index] > 0 ? this.calendarDaysBetween(partLastAt[index], now) : -1
      const part: MusclePartStatus = {
        key: partKeys[index],
        daysSince: daysSince,
        weightedSets4w: partWeighted[index],
        level: this.recencyLevel(daysSince)
      }
      parts.push(part)
    }
    const summary: MuscleStatusSummary = {
      hasData: hasData,
      groups: ordered,
      parts: parts
    }
    return summary
  }

  /**
   * 距上次天数 → 身体图等级（与安卓 FtReviewInsights.recencyLevel 同口径）：
   * 未练过 0 / ≥14天 1 / 7–13天 2 / 3–6天 3 / ≤2天 4。越久越警示、越新越亮。
   */
  recencyLevel(daysSince: number): number {
    if (daysSince < 0) {
      return 0
    }
    if (daysSince >= 14) {
      return 1
    }
    if (daysSince >= 7) {
      return 2
    }
    if (daysSince >= 3) {
      return 3
    }
    return 4
  }

  // ── 内部 ──────────────────────────────────────────────────────────────

  private isMoreNeglected(candidate: MuscleGroupStatus, current: MuscleGroupStatus): boolean {
    const candidateDays: number = candidate.daysSince < 0 ? 100000 : candidate.daysSince
    const currentDays: number = current.daysSince < 0 ? 100000 : current.daysSince
    if (candidateDays !== currentDays) {
      return candidateDays > currentDays
    }
    return candidate.weightedSets4w < current.weightedSets4w
  }

  private accumulateWeight(ids: string[], weights: number[], addIds: string[], weight: number): void {
    for (let index = 0; index < addIds.length; index++) {
      const id: string = addIds[index]
      if (id.length === 0) {
        continue
      }
      const at: number = ids.indexOf(id)
      if (at < 0) {
        ids.push(id)
        weights.push(weight)
      } else if (weight > weights[at]) {
        weights[at] = weight
      }
    }
  }

  /** 粗肌群 id → 身体图部位（与 ReviewInsightsService 既有映射同表 + 直通兜底）。 */
  private mapMuscleIdToBodyParts(muscleId: string, partKeys: string[]): string[] {
    if (muscleId === 'muscle_chest') {
      return ['chest', 'serratus']
    }
    if (muscleId === 'muscle_back') {
      return ['upper-back', 'lower-back', 'trapezius']
    }
    if (muscleId === 'muscle_shoulders') {
      return ['deltoids', 'trapezius']
    }
    if (muscleId === 'muscle_arms') {
      return ['biceps', 'triceps', 'forearm']
    }
    if (muscleId === 'muscle_legs') {
      return ['quadriceps', 'hamstring', 'gluteal', 'adductors', 'calves']
    }
    if (muscleId === 'muscle_core') {
      return ['abs', 'obliques', 'hip-flexors']
    }
    if (partKeys.indexOf(muscleId) >= 0) {
      return [muscleId]
    }
    return []
  }

  /** 周期起点：offset 0 本期 / -1 上期 / 1 下期（本期终点）。 */
  private periodStart(scale: string, now: number, weekStart: WeekStart, offset: number): number {
    const date: Date = new Date(now)
    if (scale === 'month') {
      return new Date(date.getFullYear(), date.getMonth() + offset, 1).getTime()
    }
    const start: Date = resolveWeekStart(date, weekStart)
    return new Date(start.getFullYear(), start.getMonth(), start.getDate() + offset * 7).getTime()
  }

  private sessionVolume(session: WorkoutSession): number {
    if (session.sets.length > 0) {
      return ReviewService.calculateVolume(session.sets)
    }
    return session.totalVolume > 0 ? session.totalVolume : 0
  }

  /** notes 里 `prefix` 后的整数；缺段/不可解析返回 -1（不回落、不猜）。 */
  private notesNumber(notes: string, prefix: string): number {
    const parts: string[] = notes.split(';')
    for (let index = 0; index < parts.length; index++) {
      const part: string = parts[index].trim()
      if (part.indexOf(prefix) === 0) {
        const parsed: number = Number(part.substring(prefix.length))
        if (Number.isNaN(parsed) || parsed < 0) {
          return -1
        }
        return Math.floor(parsed)
      }
    }
    return -1
  }

  private startOfDay(timestamp: number): number {
    const date: Date = new Date(timestamp)
    return new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime()
  }

  private calendarDaysBetween(from: number, to: number): number {
    const diff: number = this.startOfDay(to) - this.startOfDay(from)
    const days: number = Math.round(diff / DAY_MS)
    return days < 0 ? 0 : days
  }

  private formatMonthDay(timestamp: number): string {
    const date: Date = new Date(timestamp)
    return (date.getMonth() + 1).toString() + '月' + date.getDate().toString() + '日'
  }
}

export default new ReviewV2Service()
