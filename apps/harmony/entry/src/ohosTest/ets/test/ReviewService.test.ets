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
  })
}
