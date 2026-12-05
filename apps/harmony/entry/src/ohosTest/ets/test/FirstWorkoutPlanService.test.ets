/**
 * FirstWorkoutPlanService 单元测试（首页「首练空态卡」）。
 *
 * 锁五件事：
 *  1. **适用判定**：只有「无启用计划 且 无目标」才适用——这是「老用户首页行为零变化」的固定断言，
 *     有任一者时必须返回 false（否则会把有目标的用户错拉进首练卡）。
 *  2. **按 id 解析、名称与肌群来自内容库对象**：卡上的名字逐条等于 `getExerciseById(id).nameZh`，
 *     而不是本文件里的中文字面量。四个 id 都必须能解析（beginner + eq_bodyweight）。
 *  3. **不足 3 个就不显示**：门槛是纯函数，0/1/2 个 → 不显示，3/4 个 → 显示。
 *  4. **训练日结构**：4 个动作、每个 3 组、无 dayOfWeek（靠启用日循环命中第 0 天，首练当天不撞休息日）。
 *  5. **埋点默认关闭**：上报层未注入通道时不是「会发但不报错」，而是真的不发。
 */
import { describe, it, expect } from '@ohos/hypium'
import FirstWorkoutPlanService, {
  FIRST_WORKOUT_EXERCISE_IDS,
  FIRST_WORKOUT_MIN_ACTIONS,
  FIRST_WORKOUT_PLAN_COLOR,
  FIRST_WORKOUT_PLAN_NAME,
  FIRST_WORKOUT_REPS,
  FIRST_WORKOUT_SETS_PER_EXERCISE,
  FirstWorkoutCardData,
  isFirstWorkoutCardVisible,
  isFirstWorkoutEligible
} from '../../../main/ets/shared/services/FirstWorkoutPlanService'
import { TrainingDay } from '../../../main/ets/common/services/TrainingPlanService'
import ContentRepository from '../../../main/ets/shared/services/ContentRepository'
import { ExerciseContent } from '../../../main/ets/shared/models/TrainingModels'
import TelemetryService from '../../../main/ets/common/telemetry/TelemetryService'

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

  describe('TelemetryService — 默认关闭', () => {

    it('未注入通道时不上报', 0, () => {
      expect(TelemetryService.isEnabled()).assertFalse()
      // 关闭状态下调用是安全的空操作（不得抛异常，也不得触发任何写入）。
      TelemetryService.report('home_empty_state_shown', [])
      expect(TelemetryService.isEnabled()).assertFalse()
    })
  })
}
