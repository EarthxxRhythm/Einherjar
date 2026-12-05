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
 *  3. **启用时点 = 首次落草稿且有进度 或 整场训练完成（任一先到）**，走 `enableOnTrigger`；
 *     落盘复用现有「设为当前计划」链路（`TrainingPlanService.enableUserPlan` = 计划组
 *     「使用此计划」同一条 my_plans + 指针写盘），不新增计划状态、不改任何既有 plan id。
 *     两个时点必须都存在：鸿蒙只在退出时落草稿，只靠草稿会漏掉「一次练完整场」的用户。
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
import GoalRepository from './GoalRepository'
import WorkoutDraftService, {
  hasWorkoutDraftProgress,
  WorkoutDraftSnapshot
} from '../../common/services/WorkoutDraftService'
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
/**
 * 首练计划 id 的前缀。
 *
 * 与 `TrainingPlanService.createUserPlan` 的生成口径一致（`user_plan_<毫秒时间戳>`）：本文件
 * 只是把 id **提前到进训练页时生成**，让预览、草稿、会话、启用后的当前计划共用同一个 id。
 * 不这么做的话，首练那场的会话会带一个和启用后的计划不同的 planId，首页周进度按
 * planId + dayId 去重就数不到它。
 */
export const FIRST_WORKOUT_PLAN_ID_PREFIX: string = 'user_plan_'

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
 * 首练计划的**启用触发**（两件事任一先到都算）。
 *
 * 为什么是两个而不是一个：鸿蒙只在退出训练页时落草稿，所以「从头练完整场、直接进完成页」
 * 的人永远不落草稿——而这恰恰是首练完成度最高的一类用户，不能反而被当成没练。
 * 安卓每组落草稿，天然两路都会命中；两端仍用同一份判定，避免口径分叉。
 *
 * `hasProgressDraft` 与 `finished` 同时为 false = 「只进训练页看了一眼」——不启用。
 */
export interface FirstWorkoutTrigger {
  /** 本次训练的展示名（`planName` / `activeState.title`），用来确认是从首练卡进来的。 */
  planName: string
  /** 进训练页时生成的 plan id（落盘时沿用，保证会话与当前计划同 id）。 */
  planId: string
  /** 落草稿且有进度。 */
  hasProgressDraft: boolean
  /** 整场已完成。 */
  finished: boolean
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

  /** 生成本次首练的 plan id（只在进训练页时调用一次，之后一路沿用）。 */
  generatePlanId(): string {
    return FIRST_WORKOUT_PLAN_ID_PREFIX + Date.now().toString()
  }

  /**
   * 组一份**尚未落盘**的首练计划（进训练页时用，只活在内存里）。
   *
   * 为什么先组不落盘：D5 的启用时点是「首次落草稿且有进度」，不是进训练页。但训练页、草稿、
   * 会话都需要一个 planId，而 `enableCustomPlan` 会现取 `Date.now()` 生成 id —— 进页时生成、
   * 落草稿时落盘，两者必须是同一个 id，否则首练那场会话的 planId 跟启用后的当前计划对不上，
   * 首页周进度（按 planId + dayId 去重）就数不到这一场。
   *
   * 解析不足 `FIRST_WORKOUT_MIN_ACTIONS` 个时返回 null（不拿一半的动作起一套计划）。
   */
  createPlan(planId: string): UserPlan | null {
    const day: TrainingDay = this.buildTrainingDay()
    if (!isFirstWorkoutCardVisible(day.exercises.length)) {
      return null
    }
    const days: TrainingDay[] = [day]
    const plan: UserPlan = {
      id: planId,
      name: FIRST_WORKOUT_PLAN_NAME,
      coverColor: FIRST_WORKOUT_PLAN_COLOR,
      targetAudience: FIRST_WORKOUT_PLAN_AUDIENCE,
      weeklyFrequency: FIRST_WORKOUT_PLAN_FREQUENCY,
      description: this.buildPlanDescription(),
      days: days,
      enabledAt: 0
    }
    return plan
  }

  /**
   * 把一份首练计划设为当前计划 —— 复用「设为当前计划」链路
   * （`TrainingPlanService.enableUserPlan` = 计划组「使用此计划」同一条 my_plans + 指针写盘）。
   *
   * 不新增计划状态字段、不改既有 plan id；`enabledAt` 在这里才置为当前时刻（它决定「今日训练」
   * 走启用日循环的第几天，进页时就写死会凭空变旧）。
   * 写盘异常返回 null，调用方按「无计划」放行，不阻塞用户。
   */
  async enablePlan(context: Context, plan: UserPlan | null): Promise<UserPlan | null> {
    if (plan === null) {
      return null
    }
    plan.enabledAt = Date.now()
    const saved: UserPlan | null = await TrainingPlanService.enableUserPlan(context, plan)
    if (saved !== null) {
      TelemetryService.report('plan_enabled', [telemetryProp('source', 'first_workout')])
    }
    return saved
  }

  /**
   * 首练草稿的判定：本次训练是不是从首练卡进来的。
   *
   * 只看 `planName`：草稿里没有 plan 来源字段，而首练计划的展示名是固定常量。名称相同但用户
   * 已有启用计划时下面的 `getCurrentPlan` 也会挡住，故不需要再加更强的凭据。
   */
  isFirstWorkoutDraft(draft: WorkoutDraftSnapshot): boolean {
    return draft.planName === FIRST_WORKOUT_PLAN_NAME
  }

  /**
   * **首次落草稿且有进度**时静默启用首练计划（PRD D5）。
   *
   * 为什么时点是「落草稿」而不是「进训练页」：进页只是看一眼，一组没录就退出不该凭空产生一份
   * 计划；反过来说，只要有进度落地了，就必须让计划存在——否则回首页会撞空态，把「继续训练」
   * 入口清掉，那一场就再也接不上。
   *
   * 幂等：启用后 `getCurrentPlan` 不再为空，后续每次落草稿都会在这里直接返回。
   * 有目标（未启用计划）的用户不动：他练的是目标生成的计划，启用首练计划会把首页从目标分支
   * 拽到计划分支。
   *
   * @param draft 刚落盘的那份草稿（无进度 / 非首练来源 → 返回 null，不写盘）
   */
  async enableOnDraftPersist(context: Context, draft: WorkoutDraftSnapshot | null): Promise<UserPlan | null> {
    if (draft === null || !hasWorkoutDraftProgress(draft)) {
      return null
    }
    const trigger: FirstWorkoutTrigger = {
      planName: draft.planName,
      planId: draft.planId,
      hasProgressDraft: true,
      finished: false
    }
    return await this.enableOnTrigger(context, trigger)
  }

  /**
   * **第二个启用时点**：整场训练完成（不落草稿也算做到了事）。
   *
   * 与「落草稿」共用同一条判定：非首练来源、已有当前计划、已有目标、两种证据都没有 → 不启用。
   */
  async enableOnWorkoutFinish(
    context: Context,
    planName: string,
    planId: string
  ): Promise<UserPlan | null> {
    const trigger: FirstWorkoutTrigger = {
      planName: planName,
      planId: planId,
      hasProgressDraft: false,
      finished: true
    }
    return await this.enableOnTrigger(context, trigger)
  }

  /**
   * 启用判定（唯一入口）。两个时点、两端都走这里，避免「一处放宽、另一处没跟」。
   *
   * 顺序：证据 → 来源 → 是否已启用 → 是否有目标。任一不满足返回 null（不写盘）。
   */
  async enableOnTrigger(context: Context, trigger: FirstWorkoutTrigger): Promise<UserPlan | null> {
    // 证据：落草稿有进度 或 整场完成；只是进页看一眼不算。
    if (!trigger.hasProgressDraft && !trigger.finished) {
      return null
    }
    if (trigger.planName !== FIRST_WORKOUT_PLAN_NAME) {
      return null
    }
    const current: UserPlan | null = await TrainingPlanService.getCurrentPlan(context)
    if (current !== null) {
      return null
    }
    const hasGoal: boolean = await GoalRepository.hasSavedGoal(context)
    if (hasGoal) {
      return null
    }
    const planId: string = trigger.planId.length > 0 ? trigger.planId : this.generatePlanId()
    return await this.enablePlan(context, this.createPlan(planId))
  }
}

export default new FirstWorkoutPlanService()
