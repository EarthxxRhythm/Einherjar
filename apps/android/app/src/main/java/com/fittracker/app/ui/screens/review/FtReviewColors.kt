package com.fittracker.app.ui.screens.review

import androidx.compose.ui.graphics.Color
import com.fittracker.app.ui.theme.FtColor

/**
 * 回顾屏的**预计算色值**——原型的 `color-mix()` 一律不运行时混色，全部算成静态常量。
 *
 * 换算规则：`color-mix(in srgb, A p%, B (100−p)%)` 按 **premultiplied alpha** 插值
 * （CSS Color 5 的默认），即先 `(r·a, g·a, b·a, a)` 加权、再除回 alpha。
 * 两个操作数都不透明时它就退化成普通加权平均（本文件多数取值属于这种）。
 *
 * 来源：原型 `fittracker-review.html` 的 `.openstats` 作用域 token（L905-940 区段）。
 */
internal object FtReviewColors {

    // ── openstats 作用域 token（原型 L905-940） ──────────────────
    /** `--surface`（`--bg-el` 之上的分层底色） */
    val surface = FtColor.levelCard

    /** `--surface-2` */
    val surface2 = FtColor.levelBlock

    /** `--label` */
    val label = Color(0xFFF7FBF8)

    /** `--label-2` = rgba(243,251,247,.62) */
    val label2 = Color(0x9EF3FBF7)

    /** `--label-3` = rgba(243,251,247,.40) */
    val label3 = Color(0x66F3FBF7)

    val acc = FtColor.accent
    val red = Color(0xFFF0A48A)
    val orange = Color(0xFFE5B878)
    val yellow = Color(0xFFD9C86B)

    // ── 肌肉地图填充 ──────────────────────────────────────────────

    /** `--bm-base: color-mix(label 11%, surface)` → (48,53,59) */
    val bmBase = Color(0xFF2A2A2A)

    /** `.bm-sil: color-mix(label 18%, surface)` → (63,69,74) */
    val bmSil = Color(0xFF333333)

    /** 肌肉轮廓描边 `.bm-v path { stroke: var(--surface) }` */
    val bmStroke = surface

    /** 选中描边 `.bm-m.sel { stroke: var(--label); stroke-width: 7 }` */
    val bmSelStroke = label

    /** `.bm-v path { stroke-width: 2.5 }`（设计空间单位） */
    const val BM_STROKE_W = 2.5f

    /** `.bm-m.sel { stroke-width: 7 }` */
    const val BM_SEL_STROKE_W = 7f

    /**
     * 距上次训练天数的着色等级（[MuscleState.level]）：
     * 0 未练过（灰）/ 1 ≥14 天（警示橙）/ 2 7–13 天（黄）/
     * 3 3–6 天（绿）/ 4 ≤2 天（品牌绿）。越久越警示、越新越亮。
     * 旧平衡/疲劳/力量三模式共用同一份组数造假，已删除。
     */
    fun recencyFill(level: Int): Color = recencyLevels[level.coerceIn(0, 4)]

    /** 3 级 = color-mix(acc 78%, --bm-base) 近似。 */
    private val recency3 = Color(0xFF49C48F)

    /** 1 级警示橙（久未练），压暗避免与品牌绿同等醒目。 */
    private val recency1 = Color(0xFF8A5A3B)

    private val recencyLevels = listOf(bmBase, recency1, yellow, recency3, acc)

    /** 图例方块与身体图同源同色，图例才可辨五档。 */
    fun recencyLegendFill(level: Int): Color = recencyFill(level)
}
