/**
 * ReviewService -- workout review calculations.
 *
 * Feature #3: plan engine and review calculations.
 */
import { WorkoutSet, estimateOneRepMax } from '../models/TrainingModels'

/** 训练容量（volume）的量纲换算基准：1000 kg·次 = 1 吨。展示层不得自行写 1000。 */
const VOLUME_KG_REPS_PER_TON: number = 1000

/** 次数缺失时的展示占位。`0` 是数据，`—` 是缺失——两者不可互换（与空态规则同源）。 */
const TOTAL_REPS_MISSING_TEXT: string = '—'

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
   *
   * **`reps` 是整数**（上游 `WorkoutSet.reps` 由 `Math.floor` 写入）。这里仍逐组
   * `Math.floor`：一是把「整数」写成代码而不是口头假设，二是对齐安卓 `Int` 截断语义
   * （安卓 `reps: Int` 在入参处已取整，两端同 fixture 必须同值）。
   *
   * 返回 `0` 有两种含义——「确实 0 次」与「没有数据」——展示必须走 [formatTotalReps]，
   * 由它把「没有数据」渲染为 `—`。
   */
  calculateTotalReps(sets: WorkoutSet[]): number {
    let totalReps: number = 0
    for (let index = 0; index < sets.length; index++) {
      const set: WorkoutSet = sets[index]
      if (!set.isWarmup) {
        totalReps += Math.floor(set.reps)
      }
    }
    return totalReps
  }

  /**
   * 次数的展示文本：**无任何组记录时返回 `—`（缺失），不是 `0`（数据）**。
   *
   * 「算不出来」的判据只有一条：`sets` 为空。开发期之外没有真实存量会话会走到这里
   * （本产品零真实用户），所以不为了它去给 `WorkoutSession` 加字段——那会同时动
   * contracts、快照同步与迁移，是拿最高风险换最低价值。将来真有存量再立迁移。
   */
  formatTotalReps(sets: WorkoutSet[]): string {
    if (sets.length === 0) {
      return TOTAL_REPS_MISSING_TEXT
    }
    return this.calculateTotalReps(sets).toString()
  }

  /**
   * 训练容量的展示文本（**绝对量**，一律用吨）：把 **kg·次** 折成「吨」，
   * 保留 3 位小数并去掉尾零。
   *
   * 3 位小数 = 1 kg·次 的精度，换算不丢数；口径写在 [calculateVolume] 上，
   * 调用方无需再自己 `/1000`（散落的 1000 正是这次量纲事故的成因）。
   * 差值不要用它——见 [formatVolumeDelta]。
   */
  formatVolumeTons(kgReps: number): string {
    if (Number.isNaN(kgReps)) {
      return '0 吨'
    }
    const tons: number = Math.round((kgReps / VOLUME_KG_REPS_PER_TON) * 1000) / 1000
    return tons.toString() + ' 吨'
  }

  /**
   * 训练容量的**差值**文本，带量纲边界：**≥1 吨用吨，<1 吨用 kg·次**。
   *
   * 为什么不是一种单位到底：`本周 12.4 吨` 好读，但 `增加 0.1 吨` 难读——
   * 干一天练的就是几百 kg·次，差值落在 0.x 吨时读者要先在脑子里乘 1000。
   * 边界只在这里定义一次（`VOLUME_KG_REPS_PER_TON`），调用方不得自行判。
   * 入参取绝对值；「增加 / 减少」的符号由调用方拼。
   *
   * **展示串写「千克次」而不是 `kg·次`**：读屏会把间隔号念成「千克点次」，那是噪声。
   * （注释里仍用 `kg·次`，那是量纲记号，不是要念给人听的串。）
   */
  formatVolumeDelta(kgReps: number): string {
    const magnitude: number = Math.abs(Number.isNaN(kgReps) ? 0 : kgReps)
    if (magnitude >= VOLUME_KG_REPS_PER_TON) {
      return this.formatVolumeTons(magnitude)
    }
    // <1 吨：整数去尾零（620 → `620 千克次`），非整数保留原样（0.5 → `0.5 千克次`）。
    const rounded: number = Math.round(magnitude * 100) / 100
    return rounded.toString() + ' 千克次'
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
