import { describe, expect, it } from '@ohos/hypium'
import {
  WorkoutSession, WorkoutSet, createWorkoutSession, createWorkoutSet
} from '../../../main/ets/shared/models/TrainingModels'
import ReviewV2Service, {
  ExerciseMuscles, MuscleStatusSummary, PlanWeekSummary, PrEvent, ReviewPeriodStats
} from '../../../main/ets/shared/services/ReviewV2Service'

/**
 * 回顾页一期（B/D/A/C）纯聚合单测。基准日 2026-12-27（周日）：
 * 本周（周一起）= 12-21 起，上周 = 12-14 起；本月 = 12 月，上月 = 11 月。
 */
const NOW: number = new Date(2026, 11, 27, 12, 0, 0).getTime()

function at(month: number, day: number): number {
  return new Date(2026, month - 1, day, 18, 0, 0).getTime()
}

function session(
  id: string,
  startedAt: number,
  notes: string,
  sets: WorkoutSet[],
  planId: string = '',
  durationSeconds: number = 3600
): WorkoutSession {
  let volume: number = 0
  for (let index = 0; index < sets.length; index++) {
    if (!sets[index].isWarmup) {
      volume += sets[index].weight * sets[index].reps
    }
  }
  return createWorkoutSession(
    id, planId, '', startedAt, startedAt + durationSeconds * 1000,
    durationSeconds, sets.length, volume, 0, notes, sets
  )
}

function workSet(id: string, exerciseId: string, weight: number, reps: number): WorkoutSet {
  return createWorkoutSet(id, exerciseId, weight, reps, 8, false)
}

function musclesOf(exerciseId: string): ExerciseMuscles {
  if (exerciseId === 'bench') {
    const muscles: ExerciseMuscles = { primary: ['muscle_chest'], secondary: ['muscle_arms'] }
    return muscles
  }
  if (exerciseId === 'row') {
    const muscles: ExerciseMuscles = { primary: ['muscle_back'], secondary: ['muscle_arms'] }
    return muscles
  }
  if (exerciseId === 'squat') {
    const muscles: ExerciseMuscles = { primary: ['muscle_legs'], secondary: [] }
    return muscles
  }
  const empty: ExerciseMuscles = { primary: [], secondary: [] }
  return empty
}

export default function reviewV2ServiceTest(): void {
  describe('ReviewV2Service', () => {
    it('B_周统计_完成率只算带notes段的会话_容量环比', 0, () => {
      const sessions: WorkoutSession[] = [
        // 上周容量 1000
        session('prev', at(12, 15), 'completed_sets=10;target_sets=10',
          [workSet('p1', 'bench', 100, 10)]),
        // 本周：完成率样本 8/10，容量 2000
        session('cur', at(12, 22), 'completed_sets=8;target_sets=10',
          [workSet('c1', 'bench', 100, 20)]),
        // 本周缺 notes：计入次数与容量（0），不进完成率分母（不假 100%）
        session('nonotes', at(12, 23), '', [workSet('c2', 'bench', 0, 10)])
      ]
      const stats: ReviewPeriodStats =
        ReviewV2Service.createPeriodStats(sessions, 'week', NOW, 'monday')
      expect(stats.sessionCount).assertEqual(2)
      expect(stats.durationMinutes).assertEqual(120)
      expect(stats.volumeKgReps).assertEqual(2000)
      expect(stats.hasCompletion).assertEqual(true)
      expect(stats.completionRate).assertEqual(80)
      expect(stats.hasVolumeDelta).assertEqual(true)
      expect(stats.volumeDeltaPercent).assertEqual(100)
    })

    it('B_月统计_自然月窗口与上月环比_无基线省略', 0, () => {
      const sessions: WorkoutSession[] = [
        session('dec', at(12, 10), 'completed_sets=5;target_sets=5',
          [workSet('d1', 'bench', 50, 10)])
      ]
      const stats: ReviewPeriodStats =
        ReviewV2Service.createPeriodStats(sessions, 'month', NOW, 'monday')
      expect(stats.sessionCount).assertEqual(1)
      expect(stats.completionRate).assertEqual(100)
      // 上月无容量基线 → 无环比分句
      expect(stats.hasVolumeDelta).assertEqual(false)
    })

    it('B_结论句_分句拼装与缺失省略与空态', 0, () => {
      const stats: ReviewPeriodStats = {
        sessionCount: 3, durationMinutes: 180, volumeKgReps: 2000,
        completionRate: 86, hasCompletion: true, completedSets: 43, targetSets: 50,
        volumeDeltaPercent: 12, hasVolumeDelta: true
      }
      expect(ReviewV2Service.createConclusionText('week', stats, true, '背', 9))
        .assertEqual('本周组完成率 86%，容量比上周 +12%，背 9 天没练。')
      // 欠练不足 4 天不进句子；完成率缺失省略
      const sparse: ReviewPeriodStats = {
        sessionCount: 1, durationMinutes: 60, volumeKgReps: 500,
        completionRate: 0, hasCompletion: false, completedSets: 0, targetSets: 0,
        volumeDeltaPercent: 0, hasVolumeDelta: false
      }
      expect(ReviewV2Service.createConclusionText('week', sparse, true, '胸', 1))
        .assertEqual('本周已完成 1 次训练。')
      expect(ReviewV2Service.createConclusionText('month', sparse, true, '核心', -1))
        .assertEqual('本月核心未练过。')
      // 本期无训练但有历史：明说无记录 + 欠练
      const idle: ReviewPeriodStats = {
        sessionCount: 0, durationMinutes: 0, volumeKgReps: 0,
        completionRate: 0, hasCompletion: false, completedSets: 0, targetSets: 0,
        volumeDeltaPercent: 0, hasVolumeDelta: false
      }
      expect(ReviewV2Service.createConclusionText('week', idle, true, '背', 9))
        .assertEqual('本周还没有训练记录，背 9 天没练。')
      // 无历史：体面空态，不编数据
      expect(ReviewV2Service.createConclusionText('week', idle, false, '', -2))
        .assertEqual('完成第一次训练后，这里会生成你的周期结论。')
    })

    it('D_计划周_七格状态与截至今天完成率', 0, () => {
      // 计划日周一/三/五；周一按计划练、周三未练、周五练了非本计划、周六加练
      const sessions: WorkoutSession[] = [
        session('mon', at(12, 21), '', [], 'plan_1'),
        session('fri', at(12, 25), '', [], 'other'),
        session('sat', at(12, 26), '', [], '')
      ]
      const week: PlanWeekSummary = ReviewV2Service.createPlanWeek(
        sessions, [1, 3, 5], ['plan_1', 'preset_ppl'], true, NOW)
      expect(week.cells.length).assertEqual(7)
      expect(week.cells[0].state).assertEqual('done')
      expect(week.cells[1].state).assertEqual('rest')
      expect(week.cells[2].state).assertEqual('missed')
      expect(week.cells[4].state).assertEqual('trainedOffPlan')
      expect(week.cells[5].state).assertEqual('extra')
      expect(week.cells[6].isToday).assertEqual(true)
      expect(week.plannedElapsed).assertEqual(3)
      expect(week.plannedDone).assertEqual(1)
      expect(week.completionRate).assertEqual(33)
    })

    it('D_计划周_未到期不进分母_无计划完成率缺失', 0, () => {
      const wednesday: number = new Date(2026, 11, 23, 12, 0, 0).getTime()
      const sessions: WorkoutSession[] = [session('mon', at(12, 21), '', [], 'plan_1')]
      const week: PlanWeekSummary = ReviewV2Service.createPlanWeek(
        sessions, [1, 5], ['plan_1'], true, wednesday)
      expect(week.cells[4].state).assertEqual('plannedFuture')
      expect(week.plannedElapsed).assertEqual(1)
      expect(week.completionRate).assertEqual(100)
      const noPlan: PlanWeekSummary = ReviewV2Service.createPlanWeek(
        sessions, [], [], false, NOW)
      expect(noPlan.hasPlan).assertEqual(false)
      expect(noPlan.completionRate).assertEqual(-1)
    })

    it('A_PR事件_基线不算突破_场内折叠_九十天窗口', 0, () => {
      const sessions: WorkoutSession[] = [
        // 90 天外突破（9-01）不进时间线，但更新历史最佳
        session('row_base', at(8, 20), '', [workSet('r1', 'row', 60, 5)]),
        session('row_pr_old', at(9, 1), '', [workSet('r2', 'row', 70, 5)]),
        // bench 基线 e1RM 93 / 重量 80
        session('bench_base', at(10, 1), '', [workSet('b1', 'bench', 80, 5)]),
        // 场内两组刷新只记一条 both（85×5 → e1RM 99）；热身 200 不参与
        session('bench_pr', at(11, 1), '', [
          createWorkoutSet('bw', 'bench', 200, 1, 5, true),
          workSet('b2', 'bench', 82.5, 5),
          workSet('b3', 'bench', 85, 5)
        ]),
        // 85×6 → e1RM 102，仅 e1RM 突破
        session('bench_pr2', at(12, 1), '', [workSet('b4', 'bench', 85, 6)]),
        // squat 首次记录是基线，不报 PR
        session('squat_base', at(12, 20), '', [workSet('s1', 'squat', 100, 5)])
      ]
      const events: PrEvent[] = ReviewV2Service.createPrEvents(
        sessions, NOW, (exerciseId: string) => exerciseId)
      expect(events.length).assertEqual(2)
      expect(events[0].kind).assertEqual('e1rm')
      expect(events[0].e1rmKg).assertEqual(102)
      expect(events[0].previousE1rmKg).assertEqual(99)
      expect(events[1].kind).assertEqual('both')
      expect(events[1].weightKg).assertEqual(85)
      expect(events[1].previousWeightKg).assertEqual(80)
    })

    it('A_里程碑_排除热身_无明细reps缺失', 0, () => {
      const sessions: WorkoutSession[] = [
        session('a', at(12, 22), '', [
          createWorkoutSet('w', 'bench', 40, 10, 5, true),
          workSet('a1', 'bench', 80, 4),
          workSet('a2', 'bench', 100, 3)
        ])
      ]
      const milestones = ReviewV2Service.createMilestones(sessions)
      expect(milestones.totalVolumeKgReps).assertEqual(620)
      expect(milestones.totalSessions).assertEqual(1)
      expect(milestones.totalReps).assertEqual(7)
      expect(milestones.hasReps).assertEqual(true)
      const noSets = ReviewV2Service.createMilestones([session('b', at(12, 22), '', [])])
      expect(noSets.hasReps).assertEqual(false)
    })

    it('C_肌群状态_加权组数_距上次天数_欠练排序', 0, () => {
      const partKeys: string[] = [
        'trapezius', 'deltoids', 'chest', 'upper-back', 'serratus', 'biceps', 'triceps', 'forearm',
        'abs', 'obliques', 'lower-back', 'gluteal', 'quadriceps', 'hamstring', 'adductors',
        'hip-flexors', 'calves', 'tibialis'
      ]
      const sessions: WorkoutSession[] = [
        // 背 12-18（9 天前）1 组：背 1、手臂 0.5
        session('row_day', at(12, 18), '', [workSet('r1', 'row', 60, 8)]),
        // 胸 12-26（1 天前）2 正式组 + 1 热身（排除）：胸 2、手臂 +1
        session('bench_day', at(12, 26), '', [
          createWorkoutSet('bw', 'bench', 40, 10, 5, true),
          workSet('b1', 'bench', 80, 5),
          workSet('b2', 'bench', 80, 5)
        ])
      ]
      const status: MuscleStatusSummary =
        ReviewV2Service.createMuscleStatus(sessions, NOW, partKeys, musclesOf)
      expect(status.hasData).assertEqual(true)
      // 未练过最前（肩/腿/核心按固定序），其后背 9 天
      expect(status.groups[0].label).assertEqual('肩')
      expect(status.groups[0].daysSince).assertEqual(-1)
      expect(status.groups[3].label).assertEqual('背')
      expect(status.groups[3].daysSince).assertEqual(9)
      expect(status.groups[3].weightedSets4w).assertEqual(1)
      // 手臂 secondary 加权 0.5 + 1 = 1.5，距上次 1 天
      let armsWeighted: number = -1
      let armsDays: number = -2
      for (let index = 0; index < status.groups.length; index++) {
        if (status.groups[index].muscleId === 'muscle_arms') {
          armsWeighted = status.groups[index].weightedSets4w
          armsDays = status.groups[index].daysSince
        }
      }
      expect(armsWeighted).assertEqual(1.5)
      expect(armsDays).assertEqual(1)
      // 部位等级：胸 1 天 → 4（≤2天）；上背 9 天 → 2（7–13天）；胫骨未练过 → 0
      expect(status.parts[2].level).assertEqual(4)
      expect(status.parts[3].level).assertEqual(2)
      expect(status.parts[17].level).assertEqual(0)
      expect(status.parts[17].daysSince).assertEqual(-1)
    })

    it('C_肌群状态_无数据空态与等级边界', 0, () => {
      const status: MuscleStatusSummary =
        ReviewV2Service.createMuscleStatus([], NOW, ['chest'], musclesOf)
      expect(status.hasData).assertEqual(false)
      // 五档边界与安卓 FtReviewInsightsTest 同组：未练过 0 / ≤2天 4 /
      // 3–6天 3 / 7–13天 2 / ≥14天 1。
      expect(ReviewV2Service.recencyLevel(-1)).assertEqual(0)
      expect(ReviewV2Service.recencyLevel(0)).assertEqual(4)
      expect(ReviewV2Service.recencyLevel(2)).assertEqual(4)
      expect(ReviewV2Service.recencyLevel(3)).assertEqual(3)
      expect(ReviewV2Service.recencyLevel(6)).assertEqual(3)
      expect(ReviewV2Service.recencyLevel(7)).assertEqual(2)
      expect(ReviewV2Service.recencyLevel(13)).assertEqual(2)
      expect(ReviewV2Service.recencyLevel(14)).assertEqual(1)
      expect(ReviewV2Service.recencyLevel(60)).assertEqual(1)
    })

    it('D_计划月_月格数_完成率分母_绿点不算完成_未来不进分母', 0, () => {
      // 2026-12 计划日周一/三/五：已到期（≤27日）周一7/14/21、周三2/9/16/23、
      // 周五4/11/18/25 共 11 个；未来计划日 28（一）/30（三）不进分母。
      const sessions: WorkoutSession[] = [
        session('dec7', at(12, 7), '', [], 'plan_1'),
        // 计划日练了非本计划 = 绿点，不算完成
        session('dec9', at(12, 9), '', [], 'other'),
        session('dec11', at(12, 11), '', [], 'plan_1'),
        // 非计划日加练 = 绿点
        session('dec26', at(12, 26), '', [], ''),
        // 未来计划日已有本计划会话：格为 done，但不进分母也不计完成数
        session('dec28', at(12, 28), '', [], 'plan_1')
      ]
      const month: PlanWeekSummary = ReviewV2Service.createPlanMonth(
        sessions, [1, 3, 5], ['plan_1', 'preset_ppl'], true, NOW)
      expect(month.cells.length).assertEqual(31)
      expect(month.cells[0].dayOfMonth).assertEqual(1)
      expect(month.cells[0].weekdayLabel).assertEqual('二')
      expect(month.cells[1].state).assertEqual('missed')
      expect(month.cells[6].state).assertEqual('done')
      expect(month.cells[8].state).assertEqual('trainedOffPlan')
      expect(month.cells[10].state).assertEqual('done')
      expect(month.cells[25].state).assertEqual('extra')
      expect(month.cells[26].isToday).assertEqual(true)
      expect(month.cells[27].state).assertEqual('done')
      expect(month.cells[27].isFuture).assertEqual(true)
      expect(month.cells[29].state).assertEqual('plannedFuture')
      expect(month.plannedElapsed).assertEqual(11)
      expect(month.plannedDone).assertEqual(2)
      expect(month.completionRate).assertEqual(18)
    })

    it('D_计划月_二月格数_月初无到期计划日完成率缺失_无计划', 0, () => {
      const feb15: number = new Date(2026, 1, 15, 12, 0, 0).getTime()
      const feb: PlanWeekSummary = ReviewV2Service.createPlanMonth(
        [], [1], ['plan_1'], true, feb15)
      expect(feb.cells.length).assertEqual(28)
      // 12-01（周二）计划日周三：本月尚无已到期计划日 → 完成率缺失
      const dec1: number = new Date(2026, 11, 1, 12, 0, 0).getTime()
      const early: PlanWeekSummary = ReviewV2Service.createPlanMonth(
        [], [3], ['plan_1'], true, dec1)
      expect(early.cells.length).assertEqual(31)
      expect(early.cells[1].state).assertEqual('plannedFuture')
      expect(early.plannedElapsed).assertEqual(0)
      expect(early.completionRate).assertEqual(-1)
      const noPlan: PlanWeekSummary = ReviewV2Service.createPlanMonth(
        [], [], [], false, NOW)
      expect(noPlan.hasPlan).assertEqual(false)
      expect(noPlan.cells.length).assertEqual(31)
      expect(noPlan.completionRate).assertEqual(-1)
    })

  })
}
