package com.fittracker.app.ui.screens.library

/**
 * 动作演示框画幅按姿势分档（2026-12-29 用户定，素材生产同口径）：
 * 站立（含悬垂）3:4 竖屏、坐姿（含器械坐姿/半躺）1:1 方屏、躺卧（含仰卧/俯卧）16:9 横屏。
 * 分类表与鸿蒙端 ExerciseDemoAspect.ets 逐条一致；新增动作须两端同步登记，
 * 未登记默认站立档。详情弹层展示框按此自适应，高度上限见 ExerciseDetailSheet。
 */
object ExerciseDemoAspect {
    const val STANDING: Float = 3f / 4f
    const val SITTING: Float = 1f
    const val LYING: Float = 16f / 9f

    private val SITTING_IDS: Set<String> = setOf(
        "ex_lat_pulldown",
        "ex_machine_leg_press",
        "ex_chest_supported_row",
        "ex_seated_cable_row",
        "ex_machine_shoulder_press",
        "ex_incline_machine_press",
        "ex_reverse_grip_lat_pulldown",
        "ex_leg_press_single",
        "ex_machine_chest_press",
        "ex_machine_chest_fly",
        "ex_close_grip_lat_pulldown",
        "ex_leg_extensions",
        "ex_seated_calf_raise",
        "ex_seated_barbell_shoulder_press",
        "ex_seated_rear_delt_raise",
        "ex_preacher_curl",
        "ex_concentration_curls",
        "ex_cable_crunch",
        "ex_neutral_grip_lat_pulldown",
        "ex_one_arm_machine_row",
        "ex_seated_elbow_out_cable_row",
        "ex_seated_leg_curl",
        "ex_hip_abduction_machine",
    )

    private val LYING_IDS: Set<String> = setOf(
        "ex_barbell_bench_press",
        "ex_dumbbell_bench_press",
        "ex_push_up",
        "ex_plank",
        "ex_dead_bug",
        "ex_incline_dumbbell_press",
        "ex_close_grip_push_up",
        "ex_side_plank",
        "ex_dumbbell_pullover",
        "ex_dumbbell_skullcrusher",
        "ex_bird_dog",
        "ex_mountain_climber",
        "ex_bodyweight_glute_bridge",
        "ex_barbell_incline_bench_press",
        "ex_decline_barbell_bench_press",
        "ex_decline_dumbbell_bench_press",
        "ex_dumbbell_flyes",
        "ex_incline_dumbbell_flyes",
        "ex_wide_push_up",
        "ex_incline_push_up",
        "ex_lying_leg_curls",
        "ex_barbell_hip_thrust",
        "ex_reverse_flyes",
        "ex_close_grip_barbell_bench_press",
        "ex_lying_triceps_press",
        "ex_three_quarter_sit_up",
        "ex_crunches",
        "ex_flutter_kicks",
        "ex_hyperextension",
        "ex_australian_pull_up",
        "ex_copenhagen_plank",
        "ex_nordic_curl",
    )

    // 站立档为默认档（未登记即站立），以下新动作显式登记备查：
    // ex_cable_kickback、ex_tibialis_raise、ex_cable_woodchopper

    fun aspectFor(exerciseId: String): Float {
        // 内容库 id 为 ex_*；原型降级清单用 kebab id，归一化后同表查询。
        val id = if (exerciseId.startsWith("ex_")) exerciseId
            else "ex_" + exerciseId.replace('-', '_')
        return when (id) {
            in SITTING_IDS -> SITTING
            in LYING_IDS -> LYING
            else -> STANDING
        }
    }
}
