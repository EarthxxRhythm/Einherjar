/**
 * LegacySessionMigrator 单元测试
 *
 * 被测对象：common/services/LegacySessionMigrator
 * 目标：旧 preferences 形状（嵌套 exercises[].sets[]，动作以中文名标识）
 *       → 新模型形状（扁平 sets[]，动作以 exerciseId 标识）。
 *
 * 不依赖内容库：动作名 → id 的解析通过注入的 resolver 提供，
 * 使迁移算法可以脱离 ContentRepository 单独验证。
 */
import { describe, it, expect } from '@ohos/hypium'
import {
  migrateLegacySession,
  migrateLegacySessions,
  ExerciseIdResolver
} from '../main/ets/common/services/LegacySessionMigrator'
import {
  SavedExercise,
  SavedSet,
  WorkoutSession as LegacyWorkoutSession
} from '../main/ets/common/services/WorkoutSessionService'
import { WorkoutSession, WorkoutSet } from '../main/ets/shared/models/TrainingModels'

/** 恒等解析器：名字即 id。用于不需要真实内容库的用例。 */
function identityResolver(exerciseName: string): string {
  return exerciseName
}

/** 表驱动解析器：模拟 ContentRepository 反查的中文名 → id 映射。 */
function tableResolver(exerciseName: string): string {
  if (exerciseName === '杠铃卧推') {
    return 'ex_barbell_bench_press'
  }
  if (exerciseName === '深蹲') {
    return 'ex_barbell_squat'
  }
  return exerciseName
}

function makeSet(weight: number, reps: number, isWarmup: boolean): SavedSet {
  const set: SavedSet = { weight: weight, reps: reps, isWarmup: isWarmup }
  return set
}

function makeExercise(name: string, targetMuscle: string, sets: SavedSet[]): SavedExercise {
  const exercise: SavedExercise = { name: name, targetMuscle: targetMuscle, sets: sets }
  return exercise
}

function makeLegacy(id: string, exercises: SavedExercise[]): LegacyWorkoutSession {
  const session: LegacyWorkoutSession = {
    id: id,
    planId: 'plan_three_day',
    planName: '三分化',
    dayLabel: 'day_a',
    startTime: 1700000000000,
    endTime: 1700003600000,
    durationSeconds: 3600,
    totalSets: 4,
    totalVolume: 2400,
    notes: 'target_sets=4 completed_sets=4',
    exercises: exercises,
    createdAt: '2024-11-14'
  }
  return session
}

export default function legacySessionMigratorTest(): void {
  describe('LegacySessionMigrator — session level', () => {

    it('migrates an empty session list to an empty array', 0, () => {
      const result: WorkoutSession[] = migrateLegacySessions([], identityResolver)
      expect(result.length).assertEqual(0)
    })

    it('maps session level fields one to one', 0, () => {
      const legacy: LegacyWorkoutSession = makeLegacy('sess_1', [])
      const migrated: WorkoutSession = migrateLegacySession(legacy, identityResolver)

      expect(migrated.sessionId).assertEqual('sess_1')
      expect(migrated.planId).assertEqual('plan_three_day')
      expect(migrated.dayId).assertEqual('day_a')
      expect(migrated.startedAt).assertEqual(1700000000000)
      expect(migrated.endedAt).assertEqual(1700003600000)
      expect(migrated.durationSeconds).assertEqual(3600)
      expect(migrated.totalSets).assertEqual(4)
      expect(migrated.totalVolume).assertEqual(2400)
      expect(migrated.notes).assertEqual('target_sets=4 completed_sets=4')
    })

    it('defaults new model only fields to zero', 0, () => {
      const legacy: LegacyWorkoutSession = makeLegacy('sess_1', [])
      const migrated: WorkoutSession = migrateLegacySession(legacy, identityResolver)

      // 旧模型没有这两个字段，迁移只能补 0（与桥接层历史行为一致）。
      expect(migrated.fatigueScore).assertEqual(0)
      expect(migrated.sessionRpe).assertEqual(0)
    })

    it('tolerates a session without exercises array', 0, () => {
      const legacy: LegacyWorkoutSession = makeLegacy('sess_no_ex', [])
      // 模拟手改过的 preferences：exercises 键整个缺失。
      const broken: LegacyWorkoutSession = {
        id: legacy.id,
        planId: legacy.planId,
        planName: legacy.planName,
        dayLabel: legacy.dayLabel,
        startTime: legacy.startTime,
        endTime: legacy.endTime,
        durationSeconds: legacy.durationSeconds,
        totalSets: legacy.totalSets,
        totalVolume: legacy.totalVolume,
        notes: legacy.notes,
        exercises: undefined as unknown as SavedExercise[],
        createdAt: legacy.createdAt
      }
      const migrated: WorkoutSession = migrateLegacySession(broken, identityResolver)
      expect(migrated.sets.length).assertEqual(0)
      expect(migrated.sessionId).assertEqual('sess_no_ex')
    })
  })

  describe('LegacySessionMigrator — set flattening', () => {

    it('flattens nested exercises into a flat set array', 0, () => {
      const exercises: SavedExercise[] = [
        makeExercise('杠铃卧推', '胸', [makeSet(60, 10, false), makeSet(65, 8, false)]),
        makeExercise('深蹲', '腿', [makeSet(100, 5, false)])
      ]
      const legacy: LegacyWorkoutSession = makeLegacy('sess_2', exercises)
      const migrated: WorkoutSession = migrateLegacySession(legacy, tableResolver)

      expect(migrated.sets.length).assertEqual(3)
      // 平铺顺序 = 外层动作序 × 内层组序
      expect(migrated.sets[0].exerciseId).assertEqual('ex_barbell_bench_press')
      expect(migrated.sets[0].weight).assertEqual(60)
      expect(migrated.sets[0].reps).assertEqual(10)
      expect(migrated.sets[1].exerciseId).assertEqual('ex_barbell_bench_press')
      expect(migrated.sets[1].weight).assertEqual(65)
      expect(migrated.sets[2].exerciseId).assertEqual('ex_barbell_squat')
      expect(migrated.sets[2].weight).assertEqual(100)
    })

    it('builds setId with sessionId and both indices', 0, () => {
      const exercises: SavedExercise[] = [
        makeExercise('杠铃卧推', '胸', [makeSet(60, 10, false), makeSet(65, 8, false)]),
        makeExercise('深蹲', '腿', [makeSet(100, 5, true)])
      ]
      const legacy: LegacyWorkoutSession = makeLegacy('sess_3', exercises)
      const migrated: WorkoutSession = migrateLegacySession(legacy, tableResolver)

      // setId 规则必须与 WorkoutSessionPersistenceBridgeService.createSharedSets 一致，
      // 否则迁移后依赖 setId 的编辑/撤销会错位。
      expect(migrated.sets[0].setId).assertEqual('sess_3_set_0_0')
      expect(migrated.sets[1].setId).assertEqual('sess_3_set_0_1')
      expect(migrated.sets[2].setId).assertEqual('sess_3_set_1_0')
    })

    it('keeps warmup flag and defaults set rpe to zero', 0, () => {
      const exercises: SavedExercise[] = [
        makeExercise('深蹲', '腿', [makeSet(40, 12, true), makeSet(100, 5, false)])
      ]
      const legacy: LegacyWorkoutSession = makeLegacy('sess_4', exercises)
      const migrated: WorkoutSession = migrateLegacySession(legacy, tableResolver)

      expect(migrated.sets[0].isWarmup).assertEqual(true)
      expect(migrated.sets[1].isWarmup).assertEqual(false)
      // 旧 SavedSet 没有 rpe 字段，迁移补 0。
      expect(migrated.sets[0].rpe).assertEqual(0)
      expect(migrated.sets[1].rpe).assertEqual(0)
    })

    it('falls back to the resolved value when exercise name is unknown', 0, () => {
      const exercises: SavedExercise[] = [
        makeExercise('某个已下架动作', '未知', [makeSet(20, 10, false)])
      ]
      const legacy: LegacyWorkoutSession = makeLegacy('sess_5', exercises)
      const migrated: WorkoutSession = migrateLegacySession(legacy, tableResolver)

      // 解析器查不到时返回原名字，迁移不丢这条记录（宁可留原值也不静默丢弃）。
      expect(migrated.sets.length).assertEqual(1)
      expect(migrated.sets[0].exerciseId).assertEqual('某个已下架动作')
    })

    it('keeps input order across multiple sessions', 0, () => {
      const first: LegacyWorkoutSession = makeLegacy('sess_a', [])
      const second: LegacyWorkoutSession = makeLegacy('sess_b', [])
      const third: LegacyWorkoutSession = makeLegacy('sess_c', [])
      const migrated: WorkoutSession[] = migrateLegacySessions(
        [first, second, third],
        identityResolver
      )

      expect(migrated.length).assertEqual(3)
      expect(migrated[0].sessionId).assertEqual('sess_a')
      expect(migrated[1].sessionId).assertEqual('sess_b')
      expect(migrated[2].sessionId).assertEqual('sess_c')
    })
  })
}
