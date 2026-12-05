/**
 * ReviewService -- workout review calculations.
 *
 * Feature #3: plan engine and review calculations.
 */
import { WorkoutSet, estimateOneRepMax } from '../models/TrainingModels'

/** 训练容量（volume）的量纲换算基准：1000 kg·次 = 1 吨。展示层不得自行写 1000。 */
const VOLUME_KG_REPS_PER_TON: number = 1000

class ReviewServiceImpl {
  /**
   * 训练容量 = **非热身组** `weight × reps` 求和。
   *
   * **量纲是 kg·次，不是 kg**——它把「重量」和「次数」乘在一起，语义是「搬起了多少总量」。
   * 因此不能直接标 `kg` 展示：本周 2500 只有除以 1000 才是 2.5 吨（走 [formatVolumeTons]）。
   * 入参 `sets` 通常已是「已完成组」（`ActiveWorkoutService.createWorkoutSets` 只收
   * `isComplete` 的组），所以这里只排除热身组；[calculateTotalReps] 用同一套判据。
   */
  calculateVolume(sets: WorkoutSet[]): number {
    let volume: number = 0
    for (let index = 0; index < sets.length; index++) {
      const set: WorkoutSet = sets[index]
      if (!set.isWarmup) {
        volume += set.weight * set.reps
      }
    }
    return volume
  }

  /**
   * 总次数 = **非热身组** `reps` 求和（回顾页 A 卡「次数」的唯一聚合点）。
   *
   * 口径与 [calculateVolume] 逐条一致：同一份 `sets`、同一条「`isWarmup` 排除」判据，
   * 保证「容量」与「次数」永远描述同一批组（热身组在两边都不计）。
   * 入参 `sets` 通常已是已完成组，故不再重复判定 `isComplete`。
   */
  calculateTotalReps(sets: WorkoutSet[]): number {
    let totalReps: number = 0
    for (let index = 0; index < sets.length; index++) {
      const set: WorkoutSet = sets[index]
      if (!set.isWarmup) {
        totalReps += set.reps
      }
    }
    return totalReps
  }

  /**
   * 训练容量的展示文本：把 **kg·次** 折成「吨」，保留 3 位小数并去掉尾零。
   *
   * 3 位小数 = 1 kg·次 的精度，换算不丢数；口径写在 [calculateVolume] 上，
   * 调用方无需要再自己 `/1000`（散落的 1000 正是这次量纲事故的成因）。
   */
  formatVolumeTons(kgReps: number): string {
    if (Number.isNaN(kgReps)) {
      return '0 吨'
    }
    const tons: number = Math.round((kgReps / VOLUME_KG_REPS_PER_TON) * 1000) / 1000
    return tons.toString() + ' 吨'
  }

  calculateBestEstimatedOneRepMax(sets: WorkoutSet[]): number {
    let bestEstimatedOneRepMax: number = 0
    for (let index = 0; index < sets.length; index++) {
      const set: WorkoutSet = sets[index]
      if (!set.isWarmup) {
        const estimatedOneRepMax: number = estimateOneRepMax(set.weight, set.reps)
        if (estimatedOneRepMax > bestEstimatedOneRepMax) {
          bestEstimatedOneRepMax = estimatedOneRepMax
        }
      }
    }
    return bestEstimatedOneRepMax
  }

  calculateCompletionRate(completedExercises: number, plannedExercises: number): number {
    if (plannedExercises <= 0) {
      return 0
    }
    return Math.round((completedExercises * 100) / plannedExercises)
  }
}

export default new ReviewServiceImpl()
