/**
 * PlanExerciseAlias —— 预置计划动作名 → 内容库动作 id 的别名映射
 * （鸿蒙侧副本，只服务计划组详情；与安卓 PlanExerciseAlias.kt 逐项一致）。
 *
 * 背景（F-deep-spec 数据核对）：预置 43 个不同动作名中，内容库精确命中 17、
 * 别名命中 6、未命中 20。本表只补**同义 / 词序 / 通用名**的 10 个——
 * 映射目标与原名是同一个动作：
 *
 * - 杠铃平板卧推 → 杠铃卧推（平板是默认姿态）
 * - 哑铃推举 → 哑铃肩推（肩部训练日语境）
 * - 侧平举 → 哑铃侧平举（上肢日器械语境）
 * - 提踵 → 站姿提踵（通用名取站姿条目）
 * - 腿伸展 → 坐姿腿屈伸（leg extension 同义）
 * - 哑铃上斜卧推 → 上斜哑铃卧推（词序）
 * - 单腿硬拉 → 单腿罗马尼亚硬拉
 * - 坐姿划船 → 坐姿绳索划船
 * - 俯身飞鸟 → 俯卧上斜哑铃飞鸟（后束飞鸟条目）
 * - 哑铃锤式弯举 → 交替锤式弯举
 *
 * 其余 10 个名字原无同动作条目，2026-12-27 已给内容库源头
 * （content/exercises JSONL）补齐 9 个条目并重新生成（保加利亚分腿蹲
 * 条目 aliases 含「保加利亚蹲」，一并覆盖两个名字），内容库 102 → 111 条，
 * 四套计划全部动作可解析、全行可点进动作详情。门槛仍为「整套计划全部
 * 动作可解析」，不做部分行可点的混合态。
 */

/** 内容库条目的最小形状（ExerciseContent 结构兼容，纯函数可脱离仓库单测）。 */
export interface PlanExerciseContentRef {
  exerciseId: string
  nameZh: string
  aliases: string[]
}

export interface PlanExerciseAliasEntry {
  name: string
  exerciseId: string
}

/** 未命中 20 个中可同义映射的 10 个：计划动作名 → 内容库 exerciseId。 */
export const PLAN_EXERCISE_ALIASES: PlanExerciseAliasEntry[] = [
  { name: '杠铃平板卧推', exerciseId: 'ex_barbell_bench_press' },
  { name: '哑铃推举', exerciseId: 'ex_dumbbell_shoulder_press' },
  { name: '侧平举', exerciseId: 'ex_dumbbell_lateral_raise' },
  { name: '提踵', exerciseId: 'ex_standing_calf_raises' },
  { name: '腿伸展', exerciseId: 'ex_leg_extensions' },
  { name: '哑铃上斜卧推', exerciseId: 'ex_incline_dumbbell_press' },
  { name: '单腿硬拉', exerciseId: 'ex_single_leg_romanian_deadlift' },
  { name: '坐姿划船', exerciseId: 'ex_seated_cable_row' },
  { name: '俯身飞鸟', exerciseId: 'ex_reverse_flyes' },
  { name: '哑铃锤式弯举', exerciseId: 'ex_alternate_hammer_curl' }
]

/** 未补清单：2026-12-27 内容库补齐 9 条后清零，保留供测试核对。 */
export const PLAN_EXERCISE_UNRESOLVED: string[] = []

/**
 * 解析计划动作名到内容库 id：先查本表别名，再查内容库精确名 / 库内别名。
 * 未解析返回空串。内容库未装载（contents 为空）时别名表仍可解析；
 * 精确名需库已装载（鸿蒙内容库为同步种子数据，详情页构建时即齐备）。
 */
export function resolvePlanExerciseId(name: string, contents: PlanExerciseContentRef[]): string {
  for (let index = 0; index < PLAN_EXERCISE_ALIASES.length; index++) {
    if (PLAN_EXERCISE_ALIASES[index].name === name) {
      return PLAN_EXERCISE_ALIASES[index].exerciseId
    }
  }
  for (let index = 0; index < contents.length; index++) {
    const content: PlanExerciseContentRef = contents[index]
    if (content.nameZh === name) {
      return content.exerciseId
    }
    for (let aliasIndex = 0; aliasIndex < content.aliases.length; aliasIndex++) {
      if (content.aliases[aliasIndex] === name) {
        return content.exerciseId
      }
    }
  }
  return ''
}

/** 整套计划是否全行可点：全部动作名都能解析才开启，任一未解析整表静态。 */
export function allPlanExercisesResolvable(names: string[], contents: PlanExerciseContentRef[]): boolean {
  if (names.length === 0) {
    return false
  }
  for (let index = 0; index < names.length; index++) {
    if (resolvePlanExerciseId(names[index], contents).length === 0) {
      return false
    }
  }
  return true
}
