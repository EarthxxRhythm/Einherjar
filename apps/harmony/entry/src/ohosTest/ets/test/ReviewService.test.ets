import { describe, expect, it } from '@ohos/hypium'
import { WorkoutSet, createWorkoutSet } from '../../../main/ets/shared/models/TrainingModels'
import ReviewService from '../../../main/ets/shared/services/ReviewService'

/**
 * 回顾页数据前置（S1）的对等夹具。
 *
 * 安卓端 `ReviewServiceTest.kt` 用**同一组数字**断言同一份期望值——两端口径漂移时
 * 至少有一端会红。改动这里的 fixture 必须同步改另一端：
 *   sets = [(80 × 4, 正常), (60 × 5, 热身), (100 × 3, 正常)]
 *   → totalVolume = 320 + 300 = 620（kg·次）、totalReps = 4 + 3 = 7
 */
function createParityFixture(): WorkoutSet[] {
  const sets: WorkoutSet[] = [
    createWorkoutSet('parity_set_1', 'ex_barbell_bench_press', 80, 4, 8, false),
    createWorkoutSet('parity_set_2', 'ex_barbell_bench_press', 60, 5, 8, true),
    createWorkoutSet('parity_set_3', 'ex_barbell_bench_press', 100, 3, 8, false)
  ]
  return sets
}

export default function reviewServiceTest(): void {
  describe('ReviewService', () => {
    it('total_reps_与非热身组口径一致', 0, () => {
      const sets: WorkoutSet[] = createParityFixture()

      // 与 calculateVolume 同口径：热身组整组排除，其余逐组求和。
      expect(ReviewService.calculateVolume(sets)).assertEqual(620)
      expect(ReviewService.calculateTotalReps(sets)).assertEqual(7)
    })

    it('total_reps_空组与全热身组均为零', 0, () => {
      expect(ReviewService.calculateTotalReps([])).assertEqual(0)

      const warmupsOnly: WorkoutSet[] = [
        createWorkoutSet('warmup_only_1', 'ex_barbell_squat', 40, 10, 5, true),
        createWorkoutSet('warmup_only_2', 'ex_barbell_squat', 60, 8, 6, true)
      ]
      expect(ReviewService.calculateTotalReps(warmupsOnly)).assertEqual(0)
      expect(ReviewService.calculateVolume(warmupsOnly)).assertEqual(0)
    })

    it('volume_tons_一千克次等于一吨且保留千克次精度', 0, () => {
      // 量纲是 kg·次：2500 → 2.5 吨；357 → 0.357 吨（3 位小数＝1 kg·次精度）。
      expect(ReviewService.formatVolumeTons(2500)).assertEqual('2.5 吨')
      expect(ReviewService.formatVolumeTons(357)).assertEqual('0.357 吨')
      expect(ReviewService.formatVolumeTons(2000)).assertEqual('2 吨')
      expect(ReviewService.formatVolumeTons(0)).assertEqual('0 吨')
    })

    it('total_reps_无组记录显示破折号而不是零', 0, () => {
      // `0` 是数据、`—` 是缺失——两者不可互换。
      expect(ReviewService.formatTotalReps([])).assertEqual('—')

      // 有组就一定是数字：全热身组是「0 次」这个**数据**，不是缺失。
      const warmupsOnly: WorkoutSet[] = [
        createWorkoutSet('warmup_only_1', 'ex_barbell_squat', 40, 10, 5, true)
      ]
      expect(ReviewService.formatTotalReps(warmupsOnly)).assertEqual('0')
      expect(ReviewService.formatTotalReps(createParityFixture())).assertEqual('7')
    })

    it('total_reps_显式取整不依赖上游隐式假设', 0, () => {
      // reps 应该是整数；这里故意给 2.5，验证聚合并不会把小数带下去。
      const fractional: WorkoutSet[] = [
        createWorkoutSet('fractional_1', 'ex_barbell_squat', 50, 2.5, 8, false)
      ]
      expect(ReviewService.calculateTotalReps(fractional)).assertEqual(2)
    })

    it('volume_delta_按一吨边界切量纲', 0, () => {
      // 差值：≥1 吨用吨，<1 吨用「千克次」（展示串不带间隔号，读屏不会念成「千克点次」）。
      expect(ReviewService.formatVolumeDelta(0)).assertEqual('0 千克次')
      expect(ReviewService.formatVolumeDelta(620)).assertEqual('620 千克次')
      expect(ReviewService.formatVolumeDelta(999)).assertEqual('999 千克次')
      expect(ReviewService.formatVolumeDelta(1000)).assertEqual('1 吨')
      expect(ReviewService.formatVolumeDelta(1600)).assertEqual('1.6 吨')
      // 入参取绝对值，符号由调用方拼
      expect(ReviewService.formatVolumeDelta(-1600)).assertEqual('1.6 吨')
    })
  })
}
