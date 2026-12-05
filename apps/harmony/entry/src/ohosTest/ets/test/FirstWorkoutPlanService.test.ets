/**
 * FirstWorkoutPlanService 单元测试（首页「首练空态卡」）。
 *
 * 锁六件事：
 *  1. **适用判定**：只有「无启用计划 且 无目标」才适用——这是「老用户首页行为零变化」的固定断言，
 *     有任一者时必须返回 false（否则会把有目标的用户错拉进首练卡）。
 *  2. **按 id 解析、名称与肌群来自内容库对象**：卡上的名字逐条等于 `getExerciseById(id).nameZh`，
 *     而不是本文件里的中文字面量。四个 id 都必须能解析（beginner + eq_bodyweight）。
 *  3. **不足 3 个就不显示**：门槛是纯函数，0/1/2 个 → 不显示，3/4 个 → 显示。
 *  4. **训练日结构**：4 个动作、每个 3 组、无 dayOfWeek（靠启用日循环命中第 0 天，首练当天不撞休息日）。
 *  5. **D5 启用时点 = 首次落草稿且有进度**（口径变更：旧口径是「进训练页即启用」）：
 *     一组未录就退出 → 不得产生任何计划；有进度 → 启用且沿用草稿的 plan id。
 *  6. **埋点默认关闭**：上报层未注入通道时不是「会发但不报错」，而是真的不发。
 */
import { describe, it, expect } from '@ohos/hypium'
import { abilityDelegatorRegistry } from '@kit.TestKit'
import FirstWorkoutPlanService, {
  FIRST_WORKOUT_EXERCISE_IDS,
  FIRST_WORKOUT_MIN_ACTIONS,
  FIRST_WORKOUT_PLAN_COLOR,
  FIRST_WORKOUT_PLAN_NAME,
  FIRST_WORKOUT_REPS,
  FIRST_WORKOUT_SETS_PER_EXERCISE,
  FirstWorkoutCardData,
  FirstWorkoutTrigger,
  isFirstWorkoutCardVisible,
  isFirstWorkoutEligible
} from '../../../main/ets/shared/services/FirstWorkoutPlanService'
import trainingPlanService, { TrainingDay, UserPlan } from '../../../main/ets/common/services/TrainingPlanService'
import ContentRepository from '../../../main/ets/shared/services/ContentRepository'
import GoalRepository from '../../../main/ets/shared/services/GoalRepository'
import { ExerciseContent } from '../../../main/ets/shared/models/TrainingModels'
import {
  createEmptyWorkoutDraftSnapshot,
  WorkoutDraftSnapshot
} from '../../../main/ets/common/services/WorkoutDraftService'
import TelemetryService, {
  TELEMETRY_DELIVERY_NOT_WIRED
} from '../../../main/ets/common/telemetry/TelemetryService'

function getTestContext(): Context {
  return abilityDelegatorRegistry.getAbilityDelegator().getAppContext()
}

/**
 * 一份「从首练卡进来」的草稿：planId 用刚生成的那个，内容与训练页一致。
 *
 * 放在模块作用域而不是 describe 里：ArkTS 不支持嵌套函数声明（`arkts-no-nested-funcs`，
 * ohosTest 编译期直接失败）。
 */
function createFirstWorkoutDraft(completedSets: number): WorkoutDraftSnapshot {
  const plan: UserPlan | null = FirstWorkoutPlanService.createPlan(FirstWorkoutPlanService.generatePlanId())
  const draft: WorkoutDraftSnapshot = createEmptyWorkoutDraftSnapshot(Date.now())
  draft.planId = plan === null ? '' : plan.id
  draft.planName = FIRST_WORKOUT_PLAN_NAME
  draft.dayLabel = FIRST_WORKOUT_PLAN_NAME
  draft.totalTargetSets = FIRST_WORKOUT_EXERCISE_IDS.length * FIRST_WORKOUT_SETS_PER_EXERCISE
  draft.completedSets = completedSets
  return draft
}

export default function firstWorkoutPlanServiceTest() {
  describe('FirstWorkoutPlanService — 适用判定（老用户零变化）', () => {

    it('三级全空时才适用', 0, () => {
      expect(isFirstWorkoutEligible(false, false)).assertTrue()
    })

    it('有启用计划时不适用', 0, () => {
      expect(isFirstWorkoutEligible(true, false)).assertFalse()
    })

    it('有目标（无启用计划）时不适用', 0, () => {
      // 这条是最容易写错的边界：只看「有无启用计划」会把有目标的用户拉进首练卡。
      expect(isFirstWorkoutEligible(false, true)).assertFalse()
    })

    it('两者都有时不适用', 0, () => {
      expect(isFirstWorkoutEligible(true, true)).assertFalse()
    })
  })

  describe('FirstWorkoutPlanService — 解析门槛', () => {

    it('少于 3 个动作不显示卡片', 0, () => {
      expect(isFirstWorkoutCardVisible(0)).assertFalse()
      expect(isFirstWorkoutCardVisible(1)).assertFalse()
      expect(isFirstWorkoutCardVisible(2)).assertFalse()
    })

    it('3 个及以上才显示', 0, () => {
      expect(isFirstWorkoutCardVisible(3)).assertTrue()
      expect(isFirstWorkoutCardVisible(FIRST_WORKOUT_EXERCISE_IDS.length)).assertTrue()
      expect(FIRST_WORKOUT_MIN_ACTIONS).assertEqual(3)
    })
  })

  describe('FirstWorkoutPlanService — 按 id 解析，名字来自内容库', () => {

    it('四个固定 id 全部可解析（beginner + 自重）', 0, () => {
      expect(FIRST_WORKOUT_EXERCISE_IDS.length).assertEqual(4)
      for (let index = 0; index < FIRST_WORKOUT_EXERCISE_IDS.length; index++) {
        const id: string = FIRST_WORKOUT_EXERCISE_IDS[index]
        const content: ExerciseContent | undefined = ContentRepository.getExerciseById(id)
        expect(content !== undefined).assertTrue()
        expect(content!.difficulty).assertEqual('beginner')
        expect(content!.equipmentIds.indexOf('eq_bodyweight') >= 0).assertTrue()
      }
    })

    it('卡上的动作名与顺序逐条等于内容库对象', 0, () => {
      const card: FirstWorkoutCardData = FirstWorkoutPlanService.buildCardData()
      expect(card.visible).assertTrue()
      expect(card.items.length).assertEqual(FIRST_WORKOUT_EXERCISE_IDS.length)
      for (let index = 0; index < FIRST_WORKOUT_EXERCISE_IDS.length; index++) {
        const content: ExerciseContent | undefined =
          ContentRepository.getExerciseById(FIRST_WORKOUT_EXERCISE_IDS[index])
        expect(content !== undefined).assertTrue()
        // 名字必须是内容库字段值 —— 本文件里没有写死的中文动作名。
        expect(card.items[index].name).assertEqual(content!.nameZh)
      }
    })

    it('肌群来自内容库主肌群，不是设计稿用词', 0, () => {
      const card: FirstWorkoutCardData = FirstWorkoutPlanService.buildCardData()
      expect(card.muscleText).assertEqual('胸部 · 腿部 · 核心')
      expect(card.muscleText.indexOf('臀腿')).assertEqual(-1)
      expect(card.muscleText.indexOf('心肺')).assertEqual(-1)
    })

    it('每行组数文案是「3 组」且肌群非空', 0, () => {
      const card: FirstWorkoutCardData = FirstWorkoutPlanService.buildCardData()
      for (let index = 0; index < card.items.length; index++) {
        expect(card.items[index].setsText).assertEqual(FIRST_WORKOUT_SETS_PER_EXERCISE.toString() + ' 组')
        expect(card.items[index].muscleText.length > 0).assertTrue()
      }
    })
  })

  describe('FirstWorkoutPlanService — 训练日结构', () => {

    it('四个动作、每个 3 组、无星期信息', 0, () => {
      const day: TrainingDay = FirstWorkoutPlanService.buildTrainingDay()
      expect(day.exercises.length).assertEqual(4)
      expect(day.dayOfWeek === undefined).assertTrue()
      for (let index = 0; index < day.exercises.length; index++) {
        expect(day.exercises[index].sets).assertEqual(FIRST_WORKOUT_SETS_PER_EXERCISE)
        expect(day.exercises[index].reps).assertEqual(FIRST_WORKOUT_REPS)
        expect(day.exercises[index].targetMuscle.length > 0).assertTrue()
      }
    })

    it('训练日动作名也来自内容库', 0, () => {
      const day: TrainingDay = FirstWorkoutPlanService.buildTrainingDay()
      for (let index = 0; index < FIRST_WORKOUT_EXERCISE_IDS.length; index++) {
        const content: ExerciseContent | undefined =
          ContentRepository.getExerciseById(FIRST_WORKOUT_EXERCISE_IDS[index])
        expect(day.exercises[index].name).assertEqual(content!.nameZh)
      }
    })

    it('计划展示名与封面色是固定口径', 0, () => {
      expect(FIRST_WORKOUT_PLAN_NAME).assertEqual('新手首练')
      expect(FIRST_WORKOUT_PLAN_COLOR).assertEqual('#50ECA7')
    })
  })

  describe('FirstWorkoutPlanService — D5 启用时点：首次落草稿（口径变更）', () => {

    it('进训练页后一组不录就退出 → 不产生任何计划', 0, async () => {
      const context: Context = getTestContext()
      await trainingPlanService.replaceMyPlans(context, [], '')
      await GoalRepository.clearSavedGoal(context)
      const draft: WorkoutDraftSnapshot = createFirstWorkoutDraft(0)
      const enabled: UserPlan | null = await FirstWorkoutPlanService.enableOnDraftPersist(context, draft)
      expect(enabled === null).assertTrue()
      const current: UserPlan | null = await trainingPlanService.getCurrentPlan(context)
      expect(current === null).assertTrue()
    })

    it('没有草稿时也不产生计划', 0, async () => {
      const context: Context = getTestContext()
      await trainingPlanService.replaceMyPlans(context, [], '')
      await GoalRepository.clearSavedGoal(context)
      const enabled: UserPlan | null = await FirstWorkoutPlanService.enableOnDraftPersist(context, null)
      expect(enabled === null).assertTrue()
      const current: UserPlan | null = await trainingPlanService.getCurrentPlan(context)
      expect(current === null).assertTrue()
    })

    it('有进度草稿才启用，且沿用草稿的 plan id（周进度按 planId 去重）', 0, async () => {
      const context: Context = getTestContext()
      await trainingPlanService.replaceMyPlans(context, [], '')
      await GoalRepository.clearSavedGoal(context)
      const draft: WorkoutDraftSnapshot = createFirstWorkoutDraft(FIRST_WORKOUT_SETS_PER_EXERCISE)
      const enabled: UserPlan | null = await FirstWorkoutPlanService.enableOnDraftPersist(context, draft)
      expect(enabled !== null).assertTrue()
      expect(enabled!.id).assertEqual(draft.planId)
      const current: UserPlan | null = await trainingPlanService.getCurrentPlan(context)
      expect(current !== null).assertTrue()
      expect(current!.id).assertEqual(draft.planId)
      // 收尾：不把这份计划留给同进程的其它用例（它们断言的是「无当前计划」）。
      await trainingPlanService.replaceMyPlans(context, [], '')
    })

    it('整场完成（不落草稿）也启用 —— 第二个启用时点', 0, async () => {
      const context: Context = getTestContext()
      await trainingPlanService.replaceMyPlans(context, [], '')
      await GoalRepository.clearSavedGoal(context)
      const planId: string = FirstWorkoutPlanService.generatePlanId()

      const enabled: UserPlan | null =
        await FirstWorkoutPlanService.enableOnWorkoutFinish(context, FIRST_WORKOUT_PLAN_NAME, planId)

      expect(enabled !== null).assertTrue()
      expect(enabled!.id).assertEqual(planId)
      const current: UserPlan | null = await trainingPlanService.getCurrentPlan(context)
      expect(current !== null).assertTrue()
      expect(current!.id).assertEqual(planId)
      await trainingPlanService.replaceMyPlans(context, [], '')
    })

    it('只进入训练页（未完成、未落草稿）→ 不启用', 0, async () => {
      const context: Context = getTestContext()
      await trainingPlanService.replaceMyPlans(context, [], '')
      await GoalRepository.clearSavedGoal(context)
      const trigger: FirstWorkoutTrigger = {
        planName: FIRST_WORKOUT_PLAN_NAME,
        planId: FirstWorkoutPlanService.generatePlanId(),
        hasProgressDraft: false,
        finished: false
      }

      const enabled: UserPlan | null = await FirstWorkoutPlanService.enableOnTrigger(context, trigger)

      expect(enabled === null).assertTrue()
      const current: UserPlan | null = await trainingPlanService.getCurrentPlan(context)
      expect(current === null).assertTrue()
    })

    it('非首练来源的整场完成 → 不启用', 0, async () => {
      const context: Context = getTestContext()
      await trainingPlanService.replaceMyPlans(context, [], '')
      await GoalRepository.clearSavedGoal(context)

      const enabled: UserPlan | null = await FirstWorkoutPlanService.enableOnWorkoutFinish(
        context, '别的计划', FirstWorkoutPlanService.generatePlanId())

      expect(enabled === null).assertTrue()
      const current: UserPlan | null = await trainingPlanService.getCurrentPlan(context)
      expect(current === null).assertTrue()
    })

    it('已有当前计划时整场完成不重复启用', 0, async () => {
      const context: Context = getTestContext()
      await trainingPlanService.replaceMyPlans(context, [], '')
      await GoalRepository.clearSavedGoal(context)
      // 先由落草稿启用一次
      const first: UserPlan | null = await FirstWorkoutPlanService.enableOnDraftPersist(
        context, createFirstWorkoutDraft(FIRST_WORKOUT_SETS_PER_EXERCISE))
      expect(first !== null).assertTrue()

      // 再完成整场：不得换成第二份计划（幂等）
      const second: UserPlan | null = await FirstWorkoutPlanService.enableOnWorkoutFinish(
        context, FIRST_WORKOUT_PLAN_NAME, FirstWorkoutPlanService.generatePlanId())
      expect(second === null).assertTrue()

      const current: UserPlan | null = await trainingPlanService.getCurrentPlan(context)
      expect(current !== null).assertTrue()
      expect(current!.id).assertEqual(first!.id)
      await trainingPlanService.replaceMyPlans(context, [], '')
    })

    it('非首练来源的草稿不启用首练计划', 0, async () => {
      const context: Context = getTestContext()
      await trainingPlanService.replaceMyPlans(context, [], '')
      await GoalRepository.clearSavedGoal(context)
      const draft: WorkoutDraftSnapshot = createFirstWorkoutDraft(FIRST_WORKOUT_SETS_PER_EXERCISE)
      draft.planName = '别的计划'
      const enabled: UserPlan | null = await FirstWorkoutPlanService.enableOnDraftPersist(context, draft)
      expect(enabled === null).assertTrue()
      const current: UserPlan | null = await trainingPlanService.getCurrentPlan(context)
      expect(current === null).assertTrue()
    })
  })

  describe('TelemetryService — 默认关闭', () => {

    it('未接线时 report 是空操作（只证明本地早返回，不证明投递）', 0, () => {
      // 边界写死：这里**只能**断言「关闭态下没有异常、没有写入」，不能写成「验证了不上报」。
      // 本轮不实现 HttpTelemetrySink（sink 恒未接线），任何依赖投递的断言必须先过
      // TelemetryService.requireWiredSink()，否则就是真空通过（见 TelemetryService.test.ets）。
      expect(TelemetryService.isEnabled()).assertFalse()
      expect(TelemetryService.deliveryState()).assertEqual(TELEMETRY_DELIVERY_NOT_WIRED)
      TelemetryService.report('home_empty_state_shown', [])
      expect(TelemetryService.isEnabled()).assertFalse()
    })
  })
}
