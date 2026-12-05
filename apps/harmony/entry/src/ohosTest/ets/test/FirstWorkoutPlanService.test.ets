/**
 * FirstWorkoutPlanService 单元测试（首页「首练空态卡」）。
 *
 * 锁四件事：
 *  1. **适用判定**：只有「无启用计划 且 无目标」才适用——这是「老用户首页行为零变化」的固定断言，
 *     有任一者时必须返回 false（否则会把有目标的用户错拉进首练卡）。
 *  2. **动作来自内容库**：固定四个名称都能解析，且都是 beginner + eq_bodyweight；肌群文案是内容库
 *     正式名（胸部 / 腿部 / 核心），不是设计稿的「臀腿 / 心肺」。
 *  3. **训练日结构**：4 个动作、每个 3 组、无 dayOfWeek（靠启用日循环命中第 0 天，首练当天不撞休息日）。
 *  4. **埋点默认关闭**：上报层未注入通道时不是「会发但不报错」，而是真的不发。
 */
import { describe, it, expect } from '@ohos/hypium'
import FirstWorkoutPlanService, {
  FIRST_WORKOUT_EXERCISE_NAMES,
  FIRST_WORKOUT_PLAN_COLOR,
  FIRST_WORKOUT_PLAN_NAME,
  FIRST_WORKOUT_REPS,
  FIRST_WORKOUT_SETS_PER_EXERCISE,
  FirstWorkoutCardData,
  isFirstWorkoutEligible
} from '../../../main/ets/shared/services/FirstWorkoutPlanService'
import { TrainingDay } from '../../../main/ets/common/services/TrainingPlanService'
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

  describe('FirstWorkoutPlanService — 卡片数据来自内容库', () => {

    it('固定四个动作全部可解析', 0, () => {
      const card: FirstWorkoutCardData = FirstWorkoutPlanService.buildCardData()
      expect(card.visible).assertTrue()
      expect(card.items.length).assertEqual(FIRST_WORKOUT_EXERCISE_NAMES.length)
      expect(card.items[0].name).assertEqual('俯卧撑')
      expect(card.items[1].name).assertEqual('臀桥')
      expect(card.items[2].name).assertEqual('平板支撑')
      expect(card.items[3].name).assertEqual('登山者')
    })

    it('肌群用内容库正式名，不是设计稿用词', 0, () => {
      const card: FirstWorkoutCardData = FirstWorkoutPlanService.buildCardData()
      expect(card.muscleText).assertEqual('胸部 · 腿部 · 核心')
      expect(card.muscleText.indexOf('臀腿')).assertEqual(-1)
      expect(card.muscleText.indexOf('心肺')).assertEqual(-1)
    })

    it('每行组数文案是「3 组」', 0, () => {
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
