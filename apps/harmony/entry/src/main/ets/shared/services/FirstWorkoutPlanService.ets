/**
 * FirstWorkoutPlanService —— 首页「首练空态卡」的唯一数据源（鸿蒙侧）。
 *
 * 与 `apps/android/app/src/main/java/com/fittracker/app/data/service/FirstWorkoutPlanService.kt`
 * 逐值对齐：两端各有一份常量表（本仓库没有共享代码层），改这里的任何数字/文案都要同步那一份，
 * 两端的单测都会断言同一组字面量。
 *
 * 三条不变量（改本文件前先读）：
 *  1. **动作与肌群来自内容库**：按 nameZh 精确解析 `ContentRepository.resolveByName`，只接受
 *     `difficulty = beginner` 且 `equipmentIds` 含 `eq_bodyweight` 的条目。前端不写死肌群标签——
 *     否则「臀腿 / 心肺」这类设计稿用词会和内容库的「腿部 / 核心」各说一套。
 *  2. **解析失败降级，不白屏**：部分动作解析不到 → 卡片只列解析到的动作；全部解析不到 → 卡片
 *     不出现（首页回落到原有「尚未启用计划」空态）。
 *  3. **启用复用现有「设为当前计划」链路**：走 `TrainingPlanService.enableCustomPlan`（= 计划组
 *     「使用此计划」同一条 my_plans + 指针写盘），不新增计划状态、不改任何既有 plan id。
 */
import { Context } from '@kit.AbilityKit'
import ContentRepository from './ContentRepository'
import TrainingPlanService, {
  ExerciseRef,
  TrainingDay,
  UserPlan
} from '../../common/services/TrainingPlanService'
import { ExerciseContent } from '../models/TrainingModels'
import TelemetryService, { telemetryProp } from '../../common/telemetry/TelemetryService'

/** 卡片标题（设计稿 `今天练这个`，必须单行）。 */
export const FIRST_WORKOUT_TITLE: string = '今天练这个'
/** 卡片状态行文案（宽屏：时长另起一块）。 */
export const FIRST_WORKOUT_STATUS: string = '4 个动作 · 无需器械'
/** 卡片状态行文案（窄屏 / 大字号：时长并入这一行）。 */
export const FIRST_WORKOUT_STATUS_COMPACT: string = '4 个动作 · 约 20 分钟 · 无需器械'
/** 时长块的主数字与单位。 */
export const FIRST_WORKOUT_MINUTES: string = '20'
export const FIRST_WORKOUT_MINUTES_UNIT: string = '分钟'
/** 说明句。对比度底线：本句用 WHITE_A54（5.0:1），不得降回 WHITE_A40（3.2:1）。 */
export const FIRST_WORKOUT_NOTE: string = '按顺序做，每个动作 3 组，组间约 60 秒'
/** 每个动作的组数（设计稿：4 个动作 × 3 组 = 12 组）。 */
export const FIRST_WORKOUT_SETS_PER_EXERCISE: number = 3
/**
 * 每个动作的目标次数。
 *
 * 设计稿只给了「3 组」，没给次数；`ExerciseRef.reps` 是必填字段，训练页与预览都要读它，
 * 故统一取 '12'（一个常量，不按动作各编一个数字）。平板支撑这类等长动作按次数记并不理想，
 * 已回报产品经理，等答复后再决定是否改成时长口径。
 */
export const FIRST_WORKOUT_REPS: string = '12'
/** 启用后落盘的计划展示名 / 日标签 / 受众 / 频次 / 说明（首页计划卡与计划组都读它）。 */
export const FIRST_WORKOUT_PLAN_NAME: string = '新手首练'
export const FIRST_WORKOUT_DAY_LABEL: string = '新手首练'
export const FIRST_WORKOUT_PLAN_AUDIENCE: string = '零基础'
export const FIRST_WORKOUT_PLAN_FREQUENCY: string = '按需'
export const FIRST_WORKOUT_PLAN_DESCRIPTION: string =
  '俯卧撑 / 臀桥 / 平板支撑 / 登山者，每个动作 3 组，约 20 分钟，无需器械。'
/** 启用后落盘计划的封面色（与预设卡的强调色同一支口径）。 */
export const FIRST_WORKOUT_PLAN_COLOR: string = '#50ECA7'
/**
 * 固定动作集合（按名称解析）。顺序即卡片与训练页的动作顺序：
 * 推 → 铰链 → 等长核心 → 动态核心，强度递增，不需要热身器械。
 */
export const FIRST_WORKOUT_EXERCISE_NAMES: string[] = ['俯卧撑', '臀桥', '平板支撑', '登山者']

/** 卡片动作表的一行。 */
export interface FirstWorkoutItem {
  name: string
  /** 目标肌群（内容库正式名，如「胸部」）。 */
  muscleText: string
  /** 组数文案（如「3 组」）。 */
  setsText: string
}

/** 首练卡的全部展示数据（由 `buildCardData()` 一次算好，UI 不再派生）。 */
export interface FirstWorkoutCardData {
  /** false = 不显示首练卡，首页回落到原有空态卡。 */
  visible: boolean
  items: FirstWorkoutItem[]
  /** 覆盖肌群（动作主肌群去重后按出现顺序拼接）。 */
  muscleText: string
}

/**
 * 首练卡是否适用：**三级数据源全空**才适用。
 *
 * `HomeState.load` 的优先级是 ① 启用预设计划 → ② 目标生成计划 → ③ 空态；只看第一级会把
 * 「有目标但没启用计划」的用户错拉进首练卡，主动破坏老用户路径。故这里显式要两个条件都为空。
 */
export function isFirstWorkoutEligible(hasCurrentPlan: boolean, hasGoal: boolean): boolean {
  return !hasCurrentPlan && !hasGoal
}

class FirstWorkoutPlanService {
  /** 解析一个动作：必须存在、且为 beginner + eq_bodyweight，否则返回 undefined。 */
  private resolveExercise(name: string): ExerciseContent | undefined {
    const content: ExerciseContent | undefined = ContentRepository.resolveByName(name)
    if (content === undefined) {
      return undefined
    }
    if (content.difficulty !== 'beginner') {
      return undefined
    }
    if (content.equipmentIds.indexOf('eq_bodyweight') < 0) {
      return undefined
    }
    return content
  }

  /**
   * 训练日（启用后落盘的内容，也是「进训练页带 4 个动作」的数据源）。
   *
   * `dayOfWeek` 故意留空：本计划只有一个训练日，`resolveTodayTrainingIndexForPlan` 对
   * 「无任何星期信息且 enabledAt > 0」走启用日循环，永远命中第 0 天 —— 首练当天不会撞休息日。
   */
  buildTrainingDay(): TrainingDay {
    const exercises: ExerciseRef[] = []
    for (let index = 0; index < FIRST_WORKOUT_EXERCISE_NAMES.length; index++) {
      const content: ExerciseContent | undefined = this.resolveExercise(FIRST_WORKOUT_EXERCISE_NAMES[index])
      if (content === undefined) {
        continue
      }
      const ref: ExerciseRef = {
        name: content.nameZh,
        targetMuscle: ContentRepository.getMuscleName(content.primaryMuscleIds[0]),
        sets: FIRST_WORKOUT_SETS_PER_EXERCISE,
        reps: FIRST_WORKOUT_REPS
      }
      exercises.push(ref)
    }
    const day: TrainingDay = { dayLabel: FIRST_WORKOUT_DAY_LABEL, exercises: exercises }
    return day
  }

  /** 卡片展示数据。全部动作都解析不到时 `visible = false`（降级到原有空态卡）。 */
  buildCardData(): FirstWorkoutCardData {
    const items: FirstWorkoutItem[] = []
    const muscles: string[] = []
    for (let index = 0; index < FIRST_WORKOUT_EXERCISE_NAMES.length; index++) {
      const content: ExerciseContent | undefined = this.resolveExercise(FIRST_WORKOUT_EXERCISE_NAMES[index])
      if (content === undefined) {
        continue
      }
      const muscleText: string = ContentRepository.getMuscleName(content.primaryMuscleIds[0])
      if (muscleText.length > 0 && muscles.indexOf(muscleText) < 0) {
        muscles.push(muscleText)
      }
      const item: FirstWorkoutItem = {
        name: content.nameZh,
        muscleText: muscleText,
        setsText: FIRST_WORKOUT_SETS_PER_EXERCISE.toString() + ' 组'
      }
      items.push(item)
    }
    const data: FirstWorkoutCardData = {
      visible: items.length > 0,
      items: items,
      muscleText: muscles.join(' · ')
    }
    return data
  }

  /**
   * 静默启用首练计划 —— **进入训练页时**调用（PRD D5），不是训练完成时。
   *
   * 复用 `enableCustomPlan`（计划组「使用此计划」等价的写盘链路）：一次 `replaceMyPlans` +
   * 当前计划指针，不新增任何计划状态字段、不改既有 plan id。启用后首页的 `getCurrentPlan`
   * 不再为空，中途退出回首页会落到计划卡 +「继续训练」，不会撞空态把草稿入口清掉。
   *
   * 失败（写盘异常）返回 null，调用方按「无计划」继续放行到训练页，不阻塞用户。
   */
  async enable(context: Context): Promise<UserPlan | null> {
    const day: TrainingDay = this.buildTrainingDay()
    if (day.exercises.length === 0) {
      return null
    }
    const days: TrainingDay[] = [day]
    const plan: UserPlan | null = await TrainingPlanService.enableCustomPlan(
      context,
      FIRST_WORKOUT_PLAN_NAME,
      FIRST_WORKOUT_PLAN_COLOR,
      FIRST_WORKOUT_PLAN_AUDIENCE,
      FIRST_WORKOUT_PLAN_FREQUENCY,
      FIRST_WORKOUT_PLAN_DESCRIPTION,
      days
    )
    if (plan !== null) {
      TelemetryService.report('plan_enabled', [telemetryProp('source', 'first_workout')])
    }
    return plan
  }
}

export default new FirstWorkoutPlanService()
