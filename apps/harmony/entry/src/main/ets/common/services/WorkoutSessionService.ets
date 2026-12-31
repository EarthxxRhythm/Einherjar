/**
 * WorkoutSessionService —— 训练会话持久化服务
 *
 * 功能 #26: 保存训练会话（含备注）至本地偏好存储
 * 功能 #28-#32: 提供周统计、个人纪录、日历热力图数据源
 */
import { preferences } from '@kit.ArkData'
import { util } from '@kit.ArkTS'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import SettingsService, { AppSettings } from './SettingsService'
import { resolveWeekStart, WeekStart } from '../utils/WeekUtils'
import ContentRepository from '../../shared/services/ContentRepository'
import {
  ExerciseContent,
  WorkoutSet,
  WorkoutSession as SharedWorkoutSession,
  createWorkoutSet,
  createWorkoutSession
} from '../../shared/models/TrainingModels'
import {
  migrateLegacySessions,
  projectToLegacySessions
} from './LegacySessionMigrator'

// ============================================================
// 接口定义
// ============================================================
export interface SavedSet {
  weight: number
  reps: number
  isWarmup: boolean
}

export interface SavedExercise {
  name: string
  targetMuscle: string
  sets: SavedSet[]
}

export interface WorkoutSession {
  id: string
  planId: string
  planName: string
  dayLabel: string
  startTime: number
  endTime: number
  durationSeconds: number
  totalSets: number
  totalVolume: number
  notes: string
  exercises: SavedExercise[]
  createdAt: string
}

export interface WeeklyStats {
  count: number
  duration: number
  sets: number
  volume: number
}

export interface WeekWindowStrings {
  start: string
  end: string
}

/**
 * 本周窗口的日期字符串（start = 周首，end = 周首 + 6 天，格式 YYYY-MM-DD）。
 * 与 getWeeklyStats / countDistinctPlanDays 共用同一份周界口径。
 */
export function createWeekWindowStrings(now: Date, weekStart: WeekStart): WeekWindowStrings {
  const weekStartDate: Date = resolveWeekStart(now, weekStart)
  const start: string = `${weekStartDate.getFullYear()}-${String(weekStartDate.getMonth() + 1).padStart(2, '0')}-${String(weekStartDate.getDate()).padStart(2, '0')}`
  const weekEndDate: Date = new Date(weekStartDate.getFullYear(), weekStartDate.getMonth(), weekStartDate.getDate() + 6)
  const end: string = `${weekEndDate.getFullYear()}-${String(weekEndDate.getMonth() + 1).padStart(2, '0')}-${String(weekEndDate.getDate()).padStart(2, '0')}`
  const window: WeekWindowStrings = { start: start, end: end }
  return window
}

/**
 * 本周「按计划训练日去重」的完成计数（纯函数，无 IO）。
 *
 * 数据一致性收口口径：计划页「本周 N / M 天」的 N 不再用会话数，而是
 * 按计划训练日去重——同一天（同一 dayLabel）练两次只计 1 天，与分母
 * 计划训练日数同量纲。
 *
 * 去重键 = planId + dayLabel（legacy 会话无 dayId，只有 dayLabel；
 * legacy dayLabel 的值即 repository dayId，见 WorkoutSessionPersistenceBridgeService）。
 * 仅计 planId 匹配且 dayLabel 命中 dayLabels 的会话；dayLabel 为空的历史会话不计。
 * 不变量：0 ≤ 结果 ≤ dayLabels.length。
 */
export function countDistinctPlanDays(
  sessions: WorkoutSession[],
  planId: string,
  dayLabels: string[],
  weekStartStr: string,
  weekEndStr: string
): number {
  if (planId.length === 0 || dayLabels.length === 0) {
    return 0
  }
  const seenKeys: string[] = []
  let count = 0
  for (let index = 0; index < sessions.length; index++) {
    const session: WorkoutSession = sessions[index]
    if (session.planId !== planId) {
      continue
    }
    if (session.createdAt < weekStartStr || session.createdAt > weekEndStr) {
      continue
    }
    if (session.dayLabel.length === 0) {
      continue
    }
    if (dayLabels.indexOf(session.dayLabel) < 0) {
      continue
    }
    const key: string = planId + '|' + session.dayLabel
    if (seenKeys.indexOf(key) >= 0) {
      continue
    }
    seenKeys.push(key)
    count++
  }
  return count
}

export interface ExerciseRecord {
  exerciseName: string
  best1RM: number
  bestWeight: number
  bestReps: number
  bestDate: string
}

export abstract class SessionPreferencesStore {
  abstract get(key: string, defaultValue: string): Promise<string>
  abstract put(key: string, value: string): Promise<void>
  abstract flush(): Promise<void>
}

class ArkPreferencesSessionStore extends SessionPreferencesStore {
  private readonly prefs: preferences.Preferences

  constructor(prefs: preferences.Preferences) {
    super()
    this.prefs = prefs
  }

  async get(key: string, defaultValue: string): Promise<string> {
    try {
      return await this.prefs.get(key, defaultValue) as string
    } catch (error) {
      throw new Error('session_store_get_failed')
    }
  }

  async put(key: string, value: string): Promise<void> {
    try {
      await this.prefs.put(key, value)
    } catch (error) {
      throw new Error('session_store_put_failed')
    }
  }

  async flush(): Promise<void> {
    try {
      await this.prefs.flush()
    } catch (error) {
      throw new Error('session_store_flush_failed')
    }
  }
}

// ============================================================
// 常量
// ============================================================
const STORE_NAME = 'fit_tracker_sessions'
const KEY_SESSIONS = 'sessions'
/** 存储形状版本键。缺省（读到空串）= 旧形状；首次读到旧形状即迁移并写回版本 2。 */
const KEY_SESSIONS_SCHEMA = 'sessions_schema'
const SESSIONS_SCHEMA_V2 = '2'
/**
 * 迁移前旧形状原文备份键（诊断 / 回滚用，**不进任何读取路径**）。
 *
 * 存的是 `KEY_SESSIONS` 的原始字符串，不重新序列化——重新序列化过的字节已经不是
 * 出问题的那个字节，事后无法复现迁移输入。
 */
const KEY_SESSIONS_BACKUP = 'sessions_backup_v1'
const SESSION_BACKUP_MISMATCH = 'session_backup_mismatch'
const SESSION_MIGRATION_FAILED = 'session_migration_failed'
const REFUSE_SHRINK_TO_EMPTY = 'refuse_shrink_to_empty'

/** 写路径的读取模式：宽容（读页面用）与严格（写入口用）。 */
enum ReadMode {
  Tolerant = 0,
  Strict = 1
}

/** 文本 → SHA-256 十六进制串。用于备份键的写入后读回校验。 */
async function sha256Hex(text: string): Promise<string> {
  const md: cryptoFramework.Md = cryptoFramework.createMd('SHA256')
  const encoder: util.TextEncoder = new util.TextEncoder()
  await md.update({ data: encoder.encodeInto(text) })
  const digest: cryptoFramework.DataBlob = await md.digest()
  let hex: string = ''
  for (let index = 0; index < digest.data.length; index++) {
    const byte: number = digest.data[index]
    hex += (byte < 16 ? '0' : '') + byte.toString(16)
  }
  return hex
}

/** 已落盘会话条数。解析失败按「非空」处理，宁可多拒一次写，不可误清。 */
function countStoredSessions(raw: string): number {
  if (raw === '' || raw === '[]') {
    return 0
  }
  try {
    const parsed: WorkoutSession[] = JSON.parse(raw) as WorkoutSession[]
    if (!Array.isArray(parsed)) {
      return 1
    }
    return parsed.length
  } catch (error) {
    return 1
  }
}

/**
 * 动作名 → exerciseId。与 WorkoutSessionPersistenceBridgeService.resolveExerciseId 同口径：
 * 先按 id 直查，再按中文名 / 英文名 / 别名全等匹配，都查不到就返回原名（不静默丢弃记录）。
 */
function resolveExerciseIdByName(exerciseName: string): string {
  const direct: ExerciseContent | undefined = ContentRepository.getExerciseById(exerciseName)
  if (direct !== undefined) {
    return direct.exerciseId
  }
  const exercises: ExerciseContent[] = ContentRepository.getExercises()
  const normalized: string = exerciseName.trim().toLowerCase()
  for (let index = 0; index < exercises.length; index++) {
    const exercise: ExerciseContent = exercises[index]
    if (exercise.nameZh.toLowerCase() === normalized || exercise.nameEn.toLowerCase() === normalized) {
      return exercise.exerciseId
    }
    for (let aliasIndex = 0; aliasIndex < exercise.aliases.length; aliasIndex++) {
      if (exercise.aliases[aliasIndex].toLowerCase() === normalized) {
        return exercise.exerciseId
      }
    }
  }
  return exerciseName
}

/** exerciseId → 中文名。查不到返回原 id，保证动作下架后历史记录仍可展示。 */
function resolveExerciseNameById(exerciseId: string): string {
  const content: ExerciseContent | undefined = ContentRepository.getExerciseById(exerciseId)
  if (content === undefined) {
    return exerciseId
  }
  return content.nameZh
}

// ============================================================
// 服务实现
// ============================================================
class WorkoutSessionService {
  private testStore: SessionPreferencesStore | null = null
  /** 最近一次宽容读取是否失败。读数字不能区分「无数据」与「读失败」时，靠它向写路径报警。 */
  private lastReadFailed: boolean = false

  setStoreForTesting(store: SessionPreferencesStore | null): void {
    this.testStore = store
  }

  /**
   * 仅测试使用：以指定 `allowClear` 走一次写路径。
   * 空写守卫是唯一出口的纵深防御，正常业务流程不会产生「非显式空写」，只能从这里验。
   */
  async writeForTesting(context: Context, sessions: WorkoutSession[], allowClear: boolean): Promise<void> {
    await this.writeSessions(context, sessions, allowClear)
  }

  async saveSession(context: Context, session: WorkoutSession): Promise<void> {
    const sessions = await this.readSessionsForWrite(context)
    sessions.push(session)
    await this.writeSessions(context, sessions)
  }

  async updateSession(context: Context, session: WorkoutSession): Promise<boolean> {
    const sessions = await this.readSessionsForWrite(context)
    for (let index = 0; index < sessions.length; index++) {
      if (sessions[index].id === session.id) {
        sessions[index] = session
        await this.writeSessions(context, sessions)
        return true
      }
    }
    return false
  }

  async removeSession(context: Context, sessionId: string): Promise<WorkoutSession | null> {
    const sessions = await this.readSessionsForWrite(context)
    for (let index = 0; index < sessions.length; index++) {
      if (sessions[index].id === sessionId) {
        const removedSession: WorkoutSession = sessions[index]
        sessions.splice(index, 1)
        // 删掉最后一条会自然得到空集合，这是已经命中了目标记录的显式意图，放行空写守卫。
        await this.writeSessions(context, sessions, sessions.length === 0)
        return removedSession
      }
    }
    return null
  }

  async restoreSession(context: Context, session: WorkoutSession): Promise<boolean> {
    const sessions = await this.readSessionsForWrite(context)
    for (let index = 0; index < sessions.length; index++) {
      if (sessions[index].id === session.id) {
        return false
      }
    }
    sessions.push(session)
    await this.writeSessions(context, sessions)
    return true
  }

  async replaceSessions(context: Context, sessions: WorkoutSession[]): Promise<void> {
    // 全量替换（含登出清空、备份恢恢复）是显式意图，故显式放行空集合。
    await this.writeSessions(context, sessions, true)
  }

  async getSessions(context: Context): Promise<WorkoutSession[]> {
    return this.readSessions(context)
  }

  /**
   * 读取会话。
   *
   * 存储层自本版本起统一为新模型（扁平 sets[]，云契约同形）；对外仍返回旧形状，
   * 使周统计 / 个人纪录 / 训练日期 / 计划页 / 桥接层全部零改动。
   *
   * 旧数据只在**第一次**读取时迁移并写回，之后靠 schema 版本键直读，不再重复迁移。
   */
  private async readSessions(context: Context): Promise<WorkoutSession[]> {
    return this.readSessionsMode(context, ReadMode.Tolerant)
  }

  /**
   * 写路径专用读取：解析 / 迁移失败必须抛错，绝不把「读失败」降级成「没有数据」。
   *
   * 读路径保持宽容（`readSessions`），否则周统计 / 个人纪录 / 计划页会从「显示空」改成「直接抛」。
   * 但宽容必须可被上层看见：失败时置 `lastReadFailed`，写入口据此拒绝写入。
   */
  private async readSessionsForWrite(context: Context): Promise<WorkoutSession[]> {
    return this.readSessionsMode(context, ReadMode.Strict)
  }

  /** 读路径最近一次是否失败（供页面显示「本地数据读取异常，本次不写入」）。 */
  didLastReadFail(): boolean {
    return this.lastReadFailed
  }

  private async readSessionsMode(context: Context, mode: ReadMode): Promise<WorkoutSession[]> {
    this.lastReadFailed = false
    try {
      const prefs = await this.getStore(context)
      const json = await prefs.get(KEY_SESSIONS, '[]')
      const schema: string = await prefs.get(KEY_SESSIONS_SCHEMA, '')
      if (schema === SESSIONS_SCHEMA_V2) {
        const shared: SharedWorkoutSession[] = JSON.parse(json) as SharedWorkoutSession[]
        return projectToLegacySessions(this.normalizeSharedSessions(shared), resolveExerciseNameById)
      }
      // 旧形状（或首次运行）：先原样备份，再迁移到新形状后写回。
      const legacy: WorkoutSession[] = JSON.parse(json) as WorkoutSession[]
      const normalized: WorkoutSession[] = this.normalizeSessions(legacy)
      await this.backupLegacyRaw(prefs, json)
      const migrated: SharedWorkoutSession[] = migrateLegacySessions(normalized, resolveExerciseIdByName)
      await this.writeSharedSessions(prefs, migrated)
      return projectToLegacySessions(migrated, resolveExerciseNameById)
    } catch (error) {
      this.lastReadFailed = true
      if (mode === ReadMode.Strict) {
        const message: string = error instanceof Error ? error.message : ''
        throw new Error(message === 'session_store_open_failed' ? message : SESSION_MIGRATION_FAILED)
      }
      return []
    }
  }

  /**
   * 迁移前把旧形状**原文**写入备份键，并读回校验 SHA-256。
   *
   * 顺序写死：put → flush → 读回校验 → （由调用方）更新 schema。任一步失败即抛错，schema 不动。
   * 校验失败时删掉备份键，避免留下半截备份被当成可用回滚点。
   */
  private async backupLegacyRaw(prefs: SessionPreferencesStore, raw: string): Promise<void> {
    const existing: string = await prefs.get(KEY_SESSIONS_BACKUP, '')
    if (existing === raw && existing !== '') {
      return
    }
    await prefs.put(KEY_SESSIONS_BACKUP, raw)
    await prefs.flush()
    const readBack: string = await prefs.get(KEY_SESSIONS_BACKUP, '')
    const expected: string = await sha256Hex(raw)
    const actual: string = await sha256Hex(readBack)
    if (expected !== actual) {
      await prefs.put(KEY_SESSIONS_BACKUP, '')
      await prefs.flush()
      throw new Error(SESSION_BACKUP_MISMATCH)
    }
  }

  /**
   * 新模型的防御性归一化：不信任 JSON，逐字段重建。
   *
   * 与旧形状的 normalizeSessions 同职责——手改过的 preferences 或缺字段的旧包
   * 不应该让整次读取失败。
   */
  private normalizeSharedSessions(source: SharedWorkoutSession[]): SharedWorkoutSession[] {
    const sessions: SharedWorkoutSession[] = []
    for (let sessionIndex = 0; sessionIndex < source.length; sessionIndex++) {
      const item: SharedWorkoutSession = source[sessionIndex]
      const sets: WorkoutSet[] = []
      const sourceSets: WorkoutSet[] = item.sets === undefined ? [] : item.sets
      for (let setIndex = 0; setIndex < sourceSets.length; setIndex++) {
        const rawSet: WorkoutSet = sourceSets[setIndex]
        sets.push(createWorkoutSet(
          rawSet.setId,
          rawSet.exerciseId,
          rawSet.weight,
          rawSet.reps,
          rawSet.rpe === undefined ? 0 : rawSet.rpe,
          rawSet.isWarmup === true
        ))
      }
      sessions.push(createWorkoutSession(
        item.sessionId,
        item.planId,
        item.dayId,
        item.startedAt,
        item.endedAt,
        item.durationSeconds,
        item.totalSets,
        item.totalVolume,
        item.fatigueScore === undefined ? 0 : item.fatigueScore,
        item.notes,
        sets
      ))
    }
    return sessions
  }

  private normalizeSessions(source: WorkoutSession[]): WorkoutSession[] {
    const sessions: WorkoutSession[] = []
    for (let sessionIndex = 0; sessionIndex < source.length; sessionIndex++) {
      const sourceSession: WorkoutSession = source[sessionIndex]
      const exercises: SavedExercise[] = []
      for (let exerciseIndex = 0; exerciseIndex < sourceSession.exercises.length; exerciseIndex++) {
        const sourceExercise: SavedExercise = sourceSession.exercises[exerciseIndex]
        const sets: SavedSet[] = []
        for (let setIndex = 0; setIndex < sourceExercise.sets.length; setIndex++) {
          const sourceSet: SavedSet = sourceExercise.sets[setIndex]
          const set: SavedSet = {
            weight: sourceSet.weight,
            reps: sourceSet.reps,
            isWarmup: sourceSet.isWarmup === true
          }
          sets.push(set)
        }
        const exercise: SavedExercise = {
          name: sourceExercise.name,
          targetMuscle: sourceExercise.targetMuscle,
          sets: sets
        }
        exercises.push(exercise)
      }
      const session: WorkoutSession = {
        id: sourceSession.id,
        planId: sourceSession.planId,
        planName: sourceSession.planName,
        dayLabel: sourceSession.dayLabel,
        startTime: sourceSession.startTime,
        endTime: sourceSession.endTime,
        durationSeconds: sourceSession.durationSeconds,
        totalSets: sourceSession.totalSets,
        totalVolume: sourceSession.totalVolume,
        notes: sourceSession.notes,
        exercises: exercises,
        createdAt: sourceSession.createdAt
      }
      sessions.push(session)
    }
    return sessions
  }

  /** 写入会话：形参仍是旧形状（对外签名不变），落盘统一迁移为新模型。 */
  private async writeSessions(
    context: Context,
    sessions: WorkoutSession[],
    allowClear: boolean = false
  ): Promise<void> {
    const prefs = await this.getStore(context)
    await this.writeSharedSessions(prefs, migrateLegacySessions(sessions, resolveExerciseIdByName), allowClear)
  }

  /**
   * 落盘新模型 + 版本键，一次 flush。常规写入与一次性迁移共用这个出口。
   *
   * 纵深防御：空集合覆写非空磁盘 → 拒写（`refuse_shrink_to_empty`）。
   * 守卫放在唯一出口上而不是五个调用点，新增调用点不会重开同一个洞。
   */
  private async writeSharedSessions(
    prefs: SessionPreferencesStore,
    sessions: SharedWorkoutSession[],
    allowClear: boolean = false
  ): Promise<void> {
    if (!allowClear && sessions.length === 0) {
      const storedRaw: string = await prefs.get(KEY_SESSIONS, '[]')
      if (countStoredSessions(storedRaw) > 0) {
        throw new Error(REFUSE_SHRINK_TO_EMPTY)
      }
    }
    await prefs.put(KEY_SESSIONS, JSON.stringify(sessions))
    await prefs.put(KEY_SESSIONS_SCHEMA, SESSIONS_SCHEMA_V2)
    await prefs.flush()
  }

  private async getStore(context: Context): Promise<SessionPreferencesStore> {
    if (this.testStore !== null) {
      return this.testStore
    }
    try {
      const prefs = await preferences.getPreferences(context, STORE_NAME)
      return new ArkPreferencesSessionStore(prefs)
    } catch (error) {
      throw new Error('session_store_open_failed')
    }
  }

  async getWeeklyStats(context: Context): Promise<WeeklyStats> {
    const sessions = await this.getSessions(context)
    const now = new Date()
    // 周起点由设置页「周开始日」驱动（默认周一，读取失败时 SettingsService 自身回落默认值）。
    const settings: AppSettings = await SettingsService.loadSettings(context)
    const window: WeekWindowStrings = createWeekWindowStrings(now, settings.weekStart)

    let count = 0
    let duration = 0
    let sets = 0
    let volume = 0

    for (const session of sessions) {
      if (session.createdAt >= window.start && session.createdAt <= window.end) {
        count++
        duration += session.durationSeconds
        sets += this.getCompletedWorkingSetCount(session)
        volume += this.getSessionVolume(session)
      }
    }

    return { count, duration, sets, volume }
  }

  async getAllExerciseRecords(context: Context): Promise<ExerciseRecord[]> {
    const sessions = await this.getSessions(context)
    const recordMap = new Map<string, ExerciseRecord>()

    for (const session of sessions) {
      for (const exercise of session.exercises) {
        if (exercise.sets.length === 0) {
          continue
        }
        for (const set of exercise.sets) {
          if (set.isWarmup || set.weight <= 0 || set.reps <= 0) {
            continue
          }
          // Epley formula: 1RM = weight * (1 + reps / 30)
          const oneRM = Math.round(set.weight * (1 + set.reps / 30))
          const existing = recordMap.get(exercise.name)

          if (!existing || oneRM > existing.best1RM) {
            const newRecord: ExerciseRecord = {
              exerciseName: exercise.name,
              best1RM: oneRM,
              bestWeight: set.weight,
              bestReps: set.reps,
              bestDate: session.createdAt
            }
            recordMap.set(exercise.name, newRecord)
          }
        }
      }
    }

    const results: ExerciseRecord[] = []
    recordMap.forEach((record: ExerciseRecord) => {
      results.push(record)
    })
    return results
  }

  async getTrainingDates(context: Context): Promise<string[]> {
    const sessions = await this.getSessions(context)
    const dateSet = new Set<string>()
    for (const session of sessions) {
      dateSet.add(session.createdAt)
    }
    const dates: string[] = []
    dateSet.forEach((date: string) => {
      dates.push(date)
    })
    return dates
  }

  private getCompletedWorkingSetCount(session: WorkoutSession): number {
    let count = 0
    for (const exercise of session.exercises) {
      for (const set of exercise.sets) {
        if (!set.isWarmup && set.weight > 0 && set.reps > 0) {
          count++
        }
      }
    }
    return count
  }

  private getSessionVolume(session: WorkoutSession): number {
    let volume = 0
    for (const exercise of session.exercises) {
      for (const set of exercise.sets) {
        if (!set.isWarmup) {
          volume += set.weight * set.reps
        }
      }
    }
    return volume
  }
}

export default new WorkoutSessionService()
