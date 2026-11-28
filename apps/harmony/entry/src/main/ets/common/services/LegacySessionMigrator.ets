/**
 * LegacySessionMigrator —— 旧训练会话存储形状 → 新模型（云契约形状）的单方向迁移。
 *
 * ## 为什么存在两份 WorkoutSession
 *
 * 鸿蒙端历史上并存两个同名接口：
 * - `common/services/WorkoutSessionService.ets`：旧形状，组**嵌套**在动作下
 *   （`exercises: SavedExercise[]`，每个动作带 `sets: SavedSet[]`），动作以**中文名**标识。
 * - `shared/models/TrainingModels.ets`：新形状，组**扁平**
 *   （`sets: WorkoutSet[]`，每组自带 `exerciseId`），与云信封 / 备份包契约同形。
 *
 * preferences 的 `sessions` 键里存的一直是**旧形状**（WorkoutSessionService.readSessions
 * 直接 parse），因此每次与 shared 层交换都要经过
 * `WorkoutSessionPersistenceBridgeService` 的双向转换——220 行里约 130 行是纯转换。
 *
 * 本模块把旧形状一次性迁移到新形状，让 preferences 与新模型同构，
 * 桥接层的双向转换随之消失。
 *
 * ## 已知不可恢复字段（旧数据本身没有，只能补默认值）
 *
 * | 字段 | 原因 | 迁移结果 |
 * |---|---|---|
 * | `fatigueScore` | 旧模型无此字段 | `0`（与桥接层历史行为一致） |
 * | `sessionRpe` | 旧模型无此字段 | 由 createWorkoutSession 归一为 `0` |
 * | 组的 `rpe` | 旧 SavedSet 只有 weight / reps / isWarmup | `0` |
 * | `planName` | 新模型无此位置（由 planId 反查） | 丢弃 |
 * | `targetMuscle` | 新模型无此位置（由 exerciseId 反查） | 丢弃 |
 *
 * ## setId 规则（可逆性关键）
 *
 * `setId = ${sessionId}_set_${exerciseIndex}_${setIndex}`，与
 * `WorkoutSessionPersistenceBridgeService.createSharedSets` **逐字一致**。
 * 因此迁移前后同一会话的 setId 不变化，依赖 setId 的逻辑（编辑/撤销）不会错位。
 */

import {
  WorkoutSession,
  WorkoutSet,
  createWorkoutSession,
  createWorkoutSet
} from '../../shared/models/TrainingModels'
import {
  SavedExercise,
  SavedSet,
  WorkoutSession as LegacyWorkoutSession
} from './WorkoutSessionService'

/**
 * 动作名 → exerciseId 的解析器。
 *
 * 生产环境传 ContentRepository 反查（见 WorkoutSessionService 的注入点）；
 * 测试注入假实现即可脱离内容库单测。
 */
// ArkTS 严格模式禁止「带调用签名的接口」（arkts-no-call-signatures），函数类型用 type 别名表达。
export type ExerciseIdResolver = (exerciseName: string) => string

/**
 * 单个旧动作组 → 新形状的扁平组。
 *
 * @param sessionId 所属会话 id（参与 setId 构造）
 * @param exerciseIndex 该动作在旧 exercises 数组里的下标（参与 setId 构造）
 * @param setIndex 该组在动作内的下标（参与 setId 构造）
 */
function toWorkoutSet(
  sessionId: string,
  exerciseIndex: number,
  setIndex: number,
  exerciseId: string,
  legacy: SavedSet
): WorkoutSet {
  const setId: string = sessionId + '_set_' + exerciseIndex.toString() + '_' + setIndex.toString()
  // isWarmup 用 === true 归一：旧数据里该字段可能是缺省的 undefined。
  return createWorkoutSet(setId, exerciseId, legacy.weight, legacy.reps, 0, legacy.isWarmup === true)
}

/**
 * 单条旧会话 → 新会话。
 *
 * 旧数据可能缺 exercises / sets（手改过的 preferences 或早期版本），
 * 两处都做 undefined 兜底，避免迁移整体失败。
 */
export function migrateLegacySession(
  legacy: LegacyWorkoutSession,
  resolveExerciseId: ExerciseIdResolver
): WorkoutSession {
  const sets: WorkoutSet[] = []
  const exercises: SavedExercise[] = legacy.exercises === undefined ? [] : legacy.exercises

  for (let exerciseIndex = 0; exerciseIndex < exercises.length; exerciseIndex++) {
    const exercise: SavedExercise = exercises[exerciseIndex]
    const exerciseId: string = resolveExerciseId(exercise.name)
    const legacySets: SavedSet[] = exercise.sets === undefined ? [] : exercise.sets
    for (let setIndex = 0; setIndex < legacySets.length; setIndex++) {
      sets.push(toWorkoutSet(legacy.id, exerciseIndex, setIndex, exerciseId, legacySets[setIndex]))
    }
  }

  return createWorkoutSession(
    legacy.id,
    legacy.planId,
    legacy.dayLabel,
    legacy.startTime,
    legacy.endTime,
    legacy.durationSeconds,
    legacy.totalSets,
    legacy.totalVolume,
    0,
    legacy.notes,
    sets
  )
}

/** 批量迁移，保持原数组顺序（回顾页与统计依赖顺序）。 */
export function migrateLegacySessions(
  legacySessions: LegacyWorkoutSession[],
  resolveExerciseId: ExerciseIdResolver
): WorkoutSession[] {
  const sessions: WorkoutSession[] = []
  for (let index = 0; index < legacySessions.length; index++) {
    sessions.push(migrateLegacySession(legacySessions[index], resolveExerciseId))
  }
  return sessions
}

// ============================================================
// 反向投影：新模型 → 旧形状
//
// 用途：preferences 迁到新形状后，WorkoutSessionService.getSessions() 仍需
// 返回旧形状，使全部调用方（周统计 / 个人纪录 / 训练日期 / 计划页 / 桥接层）
// 一行不改。
//
// 往返保真度：
// - 中文名 → id → 中文名：恒等（历史数据存的正是中文名）
// - 英文名/别名 → id → 中文名：归一为中文名（这是改进，不是丢失）
// - 无效名字 → 原样返回 → 原样返回：恒等
// 已知不保真：planName（旧存冗余副本，现由 planId 顶替）、
// targetMuscle（生产代码无消费者，见 grep 结果仅测试构造使用）。
// ============================================================

/** exerciseId → 展示名 的解析器。生产用 ContentRepository 反查中文名，查不到返回原 id。 */
// 同上：函数类型必须是 type 别名，不能写成 interface 调用签名。
export type ExerciseNameResolver = (exerciseId: string) => string

/** 时间戳 → 'YYYY-MM-DD'（本地时区），与旧模型 createdAt 的既有口径一致。 */
export function formatSessionDate(timestamp: number): string {
  const date: Date = new Date(timestamp)
  const monthValue: number = date.getMonth() + 1
  const dayValue: number = date.getDate()
  const month: string = monthValue < 10 ? '0' + monthValue.toString() : monthValue.toString()
  const day: string = dayValue < 10 ? '0' + dayValue.toString() : dayValue.toString()
  return date.getFullYear().toString() + '-' + month + '-' + day
}

function toSavedSet(set: WorkoutSet): SavedSet {
  const saved: SavedSet = { weight: set.weight, reps: set.reps, isWarmup: set.isWarmup === true }
  return saved
}

/** 按展示名归并组：同名动作的多个组回到同一个 SavedExercise 下。 */
function findOrCreateExercise(
  exercises: SavedExercise[],
  exerciseId: string,
  resolveExerciseName: ExerciseNameResolver
): SavedExercise {
  const name: string = resolveExerciseName(exerciseId)
  for (let index = 0; index < exercises.length; index++) {
    if (exercises[index].name === name) {
      return exercises[index]
    }
  }
  const created: SavedExercise = { name: name, targetMuscle: '', sets: [] }
  exercises.push(created)
  return created
}

/**
 * 单条新会话 → 旧形状。
 *
 * 动作分组按扁平 sets 的首次出现顺序重建，保序（回顾页与统计依赖顺序）。
 */
export function projectToLegacySession(
  shared: WorkoutSession,
  resolveExerciseName: ExerciseNameResolver
): LegacyWorkoutSession {
  const exercises: SavedExercise[] = []
  for (let setIndex = 0; setIndex < shared.sets.length; setIndex++) {
    const set: WorkoutSet = shared.sets[setIndex]
    const exercise: SavedExercise = findOrCreateExercise(exercises, set.exerciseId, resolveExerciseName)
    exercise.sets.push(toSavedSet(set))
  }

  const legacy: LegacyWorkoutSession = {
    id: shared.sessionId,
    planId: shared.planId,
    planName: shared.planId,
    dayLabel: shared.dayId,
    startTime: shared.startedAt,
    endTime: shared.endedAt,
    durationSeconds: shared.durationSeconds,
    totalSets: shared.totalSets,
    totalVolume: shared.totalVolume,
    notes: shared.notes,
    exercises: exercises,
    createdAt: formatSessionDate(shared.startedAt)
  }
  return legacy
}

/** 批量投影，保持顺序。 */
export function projectToLegacySessions(
  sharedSessions: WorkoutSession[],
  resolveExerciseName: ExerciseNameResolver
): LegacyWorkoutSession[] {
  const sessions: LegacyWorkoutSession[] = []
  for (let index = 0; index < sharedSessions.length; index++) {
    sessions.push(projectToLegacySession(sharedSessions[index], resolveExerciseName))
  }
  return sessions
}
