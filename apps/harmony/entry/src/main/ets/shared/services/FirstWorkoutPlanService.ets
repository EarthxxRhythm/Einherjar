/**
 * FirstWorkoutPlanService —— 首页「首练空态卡」的唯一数据源（鸿蒙侧）。
 *
 * 与 `apps/android/app/src/main/java/com/fittracker/app/data/service/FirstWorkoutPlanService.kt`
 * 逐值对齐：两端各有一份常量表（本仓库没有共享代码层），改这里的任何数字/文案都要同步那一份，
 * 两端的单测都会断言同一组字面量。
 *
 * 三条不变量（改本文件前先读）：
 *  1. **动作按 exerciseId 解析，名称与肌群从内容库对象取**：`ContentRepository.getExerciseById`
 *    （不用按名称匹配——安卓侧没有别名感知的 `resolveByName`，按名称做会变成双端各写一套，
 *    内容库改别名即漂）。卡上显示的 `nameZh` 与肌群名一律来自解析到的对象，前端不写死中文。
 *    只接受 `difficulty = beginner` 且 `equipmentIds` 含 `eq_bodyweight` 的条目——卡面写着
 *    「无需器械」，这条断言不能让内容库改动默默把它变成假话。
 *  2. **解析不足 3 个就不显示卡片**：id 未命中 → 剔除该动作；剩不到 3 个 → 整张卡不出（首页回落
 *    到原有空态），并记一条本地日志。不允许「显示 4 个但只有 2 个能点」。
 *  3. **启用复用现有「设为当前计划」链路**：走 `TrainingPlanService.enableCustomPlan`（= 计划组
 *     「使用此计划」同一条 my_plans + 指针写盘），不新增计划状态、不改任何既有 plan id。
 *
 * `FIRST_WORKOUT_EXERCISE_IDS` 是**双端共享契约**：安卓同名文件里有一份同值同序的列表，
 * 由 `apps/harmony/tools/check-parity.mjs` 第 7 项逐项逐序校验（并在门禁里回查内容库种子，
 * 防止 id 拼错导致卡片静默缩水）。改这里必须同步那一份。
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
/** 启用后落盘计划的封面色（与预设卡的强调色同一支口径）。 */
export const FIRST_WORKOUT_PLAN_COLOR: string = '#50ECA7'
/**
 * 固定动作集合（**按 exerciseId**）。顺序即卡片与训练页的动作顺序：
 * 推 → 铰链 → 等长核心 → 动态核心。四个 id 均已在内容库种子中核对：
 * `ex_push_up:3` / `ex_bodyweight_glute_bridge:50` / `ex_plank:14` / `ex_mountain_climber:47`，
 * 均为 `beginner` + `eq_bodyweight`。
 *
 * **改 id 不改名**：名称由内容库提供，改中文不需要动这里。
 */
export const FIRST_WORKOUT_EXERCISE_IDS: string[] = [
  'ex_push_up',
  'ex_bodyweight_glute_bridge',
  'ex_plank',
  'ex_mountain_climber'
]
/**
 * 至少解析出几个动作才显示首练卡。
 *
 * 3 是「四个徒手动作里缺一个仍能练，缺两个就不值得装作是一套计划」的分界。低于门槛时整张卡
 * 不出现（回落到原有空态），而不是显示一半可点的动作。
 */
export const FIRST_WORKOUT_MIN_ACTIONS: number = 3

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

/**
 * 解析结果够不够显示首练卡（纯函数，便于单测钉住门槛）。
 *
 * 两个端点都是硬条件：动作数 ≥ [FIRST_WORKOUT_MIN_ACTIONS]，且不能为 0 —— 返回 0 时首页必须
 * 回到原有空态，不得白屏。
 */
export function isFirstWorkoutCardVisible(resolvedCount: number): boolean {
  return resolvedCount >= FIRST_WORKOUT_MIN_ACTIONS
}

class FirstWorkoutPlanService {
  /**
   * 按 exerciseId 解析一个动作。
   *
   * 三道门槛都是同一件事：卡面承诺「4 个徒手动作、无需器械」，内容库对不上就把该动作剔除，
   * 而不是带着一个错的条目显示。`name` / 肌群全部取自返回对象的字段，本文件没有写死的中文动作名。
   */
  private resolveExercise(exerciseId: string): ExerciseContent | undefined {
    const content: ExerciseContent | undefined = ContentRepository.getExerciseById(exerciseId)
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

  /** 按固定 id 顺序解析出全部可用动作（未命中 / 不满足门槛的剔除）。 */
  private resolveExercises(): ExerciseContent[] {
    const resolved: ExerciseContent[] = []
    for (let index = 0; index < FIRST_WORKOUT_EXERCISE_IDS.length; index++) {
      const content: ExerciseContent | undefined = this.resolveExercise(FIRST_WORKOUT_EXERCISE_IDS[index])
      if (content !== undefined) {
        resolved.push(content)
      }
    }
    return resolved
  }

  /**
   * 训练日（启用后落盘的内容，也是「进训练页带 4 个动作」的数据源）。
   *
   * `dayOfWeek` 故意留空：本计划只有一个训练日，`resolveTodayTrainingIndexForPlan` 对
   * 「无任何星期信息且 enabledAt > 0」走启用日循环，永远命中第 0 天 —— 首练当天不会撞休息日。
   */
  buildTrainingDay(): TrainingDay {
    const resolved: ExerciseContent[] = this.resolveExercises()
    const exercises: ExerciseRef[] = []
    for (let index = 0; index < resolved.length; index++) {
      const content: ExerciseContent = resolved[index]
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

  /** 卡片展示数据。解析不足 `FIRST_WORKOUT_MIN_ACTIONS` 个时 `visible = false`（降级到原有空态卡）。 */
  buildCardData(): FirstWorkoutCardData {
    const resolved: ExerciseContent[] = this.resolveExercises()
    const items: FirstWorkoutItem[] = []
    const muscles: string[] = []
    for (let index = 0; index < resolved.length; index++) {
      const content: ExerciseContent = resolved[index]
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
    const visible: boolean = isFirstWorkoutCardVisible(items.length)
    if (!visible) {
      // 本地日志（不是埋点事件，不动 props 白名单）：内容库版本对不上时先留一条线索，
      // 否则症状只是「首练卡不出现」，查起来要翻内容库。
      console.warn('[first-workout] only ' + items.length.toString() + ' of ' +
        FIRST_WORKOUT_EXERCISE_IDS.length.toString() + ' fixed actions resolved (need ' +
        FIRST_WORKOUT_MIN_ACTIONS.toString() + '); card hidden')
    }
    const data: FirstWorkoutCardData = {
      visible: visible,
      items: visible ? items : [],
      muscleText: visible ? muscles.join(' · ') : ''
    }
    return data
  }

  /**
   * 落盘计划的说明文字：动作名从解析结果拼，不写死中文。
   *
   * 计划说明会被首页计划卡与计划组直接展示，如果在这里写死「俯卧撑 / 臀桥 / …」，
   * 内容库改名后就会和卡上的动作名对不上——与「名称从内容库取」是同一条要求。
   */
  private buildPlanDescription(): string {
    const names: string[] = []
    const resolved: ExerciseContent[] = this.resolveExercises()
    for (let index = 0; index < resolved.length; index++) {
      names.push(resolved[index].nameZh)
    }
    return names.join(' / ') + '，每个动作 ' + FIRST_WORKOUT_SETS_PER_EXERCISE.toString() +
      ' 组，约 ' + FIRST_WORKOUT_MINUTES + ' 分钟，无需器械。'
  }

  /**
   * 静默启用首练计划 —— **进入训练页时**调用（PRD D5），不是训练完成时。
   *
   * 复用 `enableCustomPlan`（计划组「使用此计划」等价的写盘链路）：一次 `replaceMyPlans` +
   * 当前计划指针，不新增任何计划状态字段、不改既有 plan id。启用后首页的 `getCurrentPlan`
   * 不再为空，中途退出回首页会落到计划卡 +「继续训练」，不会撞空态把草稿入口清掉。
   *
   * 解析不足 `FIRST_WORKOUT_MIN_ACTIONS` 个时返回 null（不拿一半的动作起一套计划）；
   * 写盘异常也返回 null，调用方按「无计划」继续放行到训练页，不阻塞用户。
   */
  async enable(context: Context): Promise<UserPlan | null> {
    const day: TrainingDay = this.buildTrainingDay()
    if (!isFirstWorkoutCardVisible(day.exercises.length)) {
      return null
    }
    const days: TrainingDay[] = [day]
    const plan: UserPlan | null = await TrainingPlanService.enableCustomPlan(
      context,
      FIRST_WORKOUT_PLAN_NAME,
      FIRST_WORKOUT_PLAN_COLOR,
      FIRST_WORKOUT_PLAN_AUDIENCE,
      FIRST_WORKOUT_PLAN_FREQUENCY,
      this.buildPlanDescription(),
      days
    )
    if (plan !== null) {
      TelemetryService.report('plan_enabled', [telemetryProp('source', 'first_workout')])
    }
    return plan
  }
}

export default new FirstWorkoutPlanService()
