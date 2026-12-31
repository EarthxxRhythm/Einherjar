package com.fittracker.app.ui.screens.plangroup

import com.fittracker.app.data.model.ExerciseContent

/**
 * 预置计划动作名 → 内容库动作 id 的别名映射（安卓侧副本，只服务计划组详情）。
 *
 * 背景（F-deep-spec 数据核对）：预置 43 个不同动作名中，内容库
 * （`exercise-content.json`，当时 102 个动作）精确命中 17、别名命中 6、未命中 20。
 * 本表只补**同义 / 词序 / 通用名**的 10 个——映射目标与原名是同一个动作：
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
 * 其余 10 个名字原无同动作条目，2026-12-27 已给内容库补齐 9 个条目
 * （保加利亚分腿蹲条目 aliases 含「保加利亚蹲」，一并覆盖两个名字），
 * 内容库 102 → 111 条，四套计划全部动作可解析、全行可点进动作详情。
 * 门槛仍为「整套计划全部动作可解析」，不做部分行可点的混合态。
 */
internal object PlanExerciseAlias {

    /** 未命中 20 个中可同义映射的 10 个：计划动作名 → 内容库 exerciseId。 */
    val ALIASES: Map<String, String> = mapOf(
        "杠铃平板卧推" to "ex_barbell_bench_press",
        "哑铃推举" to "ex_dumbbell_shoulder_press",
        "侧平举" to "ex_dumbbell_lateral_raise",
        "提踵" to "ex_standing_calf_raises",
        "腿伸展" to "ex_leg_extensions",
        "哑铃上斜卧推" to "ex_incline_dumbbell_press",
        "单腿硬拉" to "ex_single_leg_romanian_deadlift",
        "坐姿划船" to "ex_seated_cable_row",
        "俯身飞鸟" to "ex_reverse_flyes",
        "哑铃锤式弯举" to "ex_alternate_hammer_curl",
    )

    /** 未补清单：2026-12-27 内容库补齐 9 条后清零，保留供测试核对。 */
    val UNRESOLVED: List<String> = emptyList()

    /**
     * 解析计划动作名到内容库 id：先查本表别名，再查内容库精确名 / 库内别名。
     * 内容库未装载（[contents] 为空）时别名表仍可解析；精确名需库已装载，
     * 调用方应在内容库预热后重组（详情页以装载态为键重算）。
     */
    fun resolve(name: String, contents: List<ExerciseContent>): String? {
        ALIASES[name]?.let { return it }
        return contents.firstOrNull { it.nameZh == name || name in it.aliases }
            ?.exerciseId
    }

    /** 整套计划是否全行可点：全部动作名都能解析才开启，任一未解析整表静态。 */
    fun allResolvable(names: List<String>, contents: List<ExerciseContent>): Boolean =
        names.isNotEmpty() && names.all { resolve(it, contents) != null }
}
