package com.fittracker.app.ui.theme

import androidx.compose.ui.graphics.Color

/**
 * CSS 颜色换算工具。
 *
 * 原型以 `rgba(r,g,b,a)` 声明颜色，Compose 需要 `0xAARRGGBB`。
 * 换算规则：`AA = round(a * 255)`。
 */
object FtColorUtil {

    /** `a` 通道（0.0–1.0）换算为 0–255 整数，四舍五入。 */
    fun alpha(a: Double): Int = Math.round(a * 255.0).toInt()

    /** `rgba(r,g,b,a)` → `0xAARRGGBB` 长整型。 */
    fun rgba(r: Int, g: Int, b: Int, a: Double): Long =
        (alpha(a).toLong() shl 24) or
            (r.toLong() shl 16) or
            (g.toLong() shl 8) or
            b.toLong()
}

/**
 * FitTracker 颜色令牌。
 *
 * 取值来源：原型各屏 `:root` 的 CSS 变量，规范值汇总见
 * `design/06_prototype_redraw/TOKENS.md`。
 * 跨屏存在极少数漂移（`--bg` / `--hairline` / `--surface` 等），此处一律取**多数屏的规范值**；
 * 单屏专属值以屏名前缀命名，避免污染全局语义。
 */
object FtColor {

    // ── 强调色 ────────────────────────────────────────────────
    val accent: Color = Color(0xFF50ECA7)
    val accentDeep: Color = Color(0xFF45C9A1)
    val accentSoft: Color = Color(0xFF8CEBCC)
    val onAccent: Color = Color(0xFF07100B)
    val onAccent2: Color = Color(0xFF08110D)
    val accent07: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.07))
    val accent10: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.10))
    val accent12: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.12))
    val accent17: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.17))
    val accent18: Color = Color(FtColorUtil.rgba(69, 201, 161, 0.18))
    val accent20: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.20))
    val accent32: Color = Color(FtColorUtil.rgba(69, 201, 161, 0.32))
    val accent40: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.40))

    // ── CTA 渐变 ──────────────────────────────────────────────
    val ctaA: Color = Color(0xFF47D994)
    val ctaB: Color = Color(0xFF53E7A5)
    val ctaHoverA: Color = Color(0xFF5BE3A5)
    val ctaHoverB: Color = Color(0xFF6BEDB5)

    // ── 表面四级（设计系统 v2，docs/ui/design-system-v2.md §2）────────────
    // 深色去色相（R=G=B），只变亮：每级比所坐的面亮一阶；结构不描边。
    // 与鸿蒙 ColorTokens.SURFACE_LEVEL_* 同值，改一端必须改另一端。
    /** 页：脚手架底、Sheet 底。 */
    val levelPage: Color = Color(0xFF0F0F0F)
    /** 卡：卡片、分组行组。 */
    val levelCard: Color = Color(0xFF171717)
    /** 块：卡内的未选段、磁贴、输入井；悬浮物同级。 */
    val levelBlock: Color = Color(0xFF1F1F1F)
    /** 内嵌：块内的小标记、徽章、轨道；其上不放三级小字。 */
    val levelInset: Color = Color(0xFF242424)
    /** 悬浮：菜单/弹窗/Dock 实底。 */
    val levelFloating: Color = Color(0xFF1F1F1F)
    /** 分隔线：只分同一表面内的行，不勾勒轮廓。 */
    val divider: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.08))

    // ── 背景层（v2 别名，勿在新代码引用）──────────────────────────────
    val bg: Color = levelPage
    val ink0: Color = levelPage
    val ink1: Color = levelPage
    val inkWelcome0: Color = levelPage
    val surface: Color = levelCard
    val surface2: Color = levelBlock

    // ── 文本 ──────────────────────────────────────────────────
    val txtHi: Color = Color(0xFFF7FBF8)
    val txtBody: Color = Color(0xFFEDF6F2)

    // ── 导航 ──────────────────────────────────────────────────
    /**
     * 底栏「滑块盖住的那一枚」图标的颜色。与鸿蒙 `ColorTokens.NAV_ACTIVE` 同值。
     *
     * 归属规则：只有滑块中心落在的那一格用它，其余一律 [navInactive]——选中态只由滑块表达
     * （F1：滑块下纯白、其余 62% 白）。**不要**改成按 `currentRouteId` 上色：
     * 那会让「滑块已到第 2 格、第 1 枚还亮」，同时读出两个选中信号。见 `navLitTabIndex`。
     *
     * F1：选中纯白、未选中 62% 白，绿色只给训练圆钮。
     */
    /** F1 选中图标纯白 / 未选中 72% 白（2026-12-27 可见性反馈由 62% 提升）；Tab 不再用绿色。 */
    val navActive: Color = Color(0xFFF7FBF8)
    val navInactive: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.72))

    /** 胶囊轨道底色（鸿蒙 `ColorTokens.NAV_CAPSULE_FILL` 同值）。 */
    /** F1 毛玻璃近似底色（安卓无真背景模糊：半透明 + 柔阴影 + 壳层底部 scrim）。
     *  2026-12-27 可见性反馈：不透明度 0.62 → 0.82，压住回顾页卡面/热力格透过胶囊的噪声；
     *  仍保留透感，不回退描边。 */
    val navCapsuleFill: Color = Color(FtColorUtil.rgba(40, 46, 52, 0.82))

    /** 选中滑块底色（鸿蒙 `ColorTokens.NAV_INDICATOR_FILL` 同值）。 */
    /** F1 选中滑块：白色 16%。 */
    val navIndicatorFill: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.16))

    /** 按下态滑块底色：同色相加深一档（鸿蒙 `NAV_INDICATOR_FILL_PRESSED` 同值）。 */
    /** F1 按下态滑块：白色加深一档（规格未给按下值，沿用既有加深逻辑）。 */
    val navIndicatorFillPressed: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.24))

    /** 已弃用（2026-12-26 去描边，底栏不再引用）：原 F1 胶囊 1dp 边框白色 12%，保留 token 防未知引用断裂。 */
    val navCapsuleBorder: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.12))

    /** 已弃用（2026-12-26 去描边，底栏不再引用）：原训练键内描边，保留 token 防未知引用断裂。 */
    val navWorkoutRim: Color = Color(FtColorUtil.rgba(9, 16, 15, 0.20))

    /**
     * 已弃用（2026-12-29 返回钮改 A 极简大 Chevron、无容器，不再引用；
     * 保留 token 防未知引用断裂，勿在新代码使用）。
     * 原顶栏返回玻璃圆钮填充（2026-12-27 可见性加强，不改底栏 [navCapsuleFill]）。
     * 与胶囊同蓝灰色相、提亮一档并提高不透明度：页底 #0F0F0F 上合成约
     * (55,62,69)，与页底差约 40–54（旧 rgba(40,46,52,0.82) 合成约 (36,40,45)，
     * 差仅约 21–30，真机近乎融进底色）；92% 不透明压得住彩色封面，
     * 白 90% chevron 在其上恒可辨。
     */
    val backGlassFill: Color = Color(FtColorUtil.rgba(58, 66, 74, 0.92))

    /** 已弃用（2026-12-29 同上）：原返回圆钮高光边白 28%。 */
    val backGlassBorder: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.28))

    /** 已弃用（2026-12-29 同上）：原返回圆钮顶部高光白 14%。 */
    val backGlassHighlight: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.14))

    // ── 视觉卡 / 装饰 ─────────────────────────────────────────
    val visualA: Color = levelInset
    val visualB: Color = levelCard
    val ringInner: Color = levelPage

    // ── 首页本周进度环（与鸿蒙 `RingTokens` 逐值同源） ──────────
    // 环为自绘分层弧：玻璃包边 → 轨道 → 远晕 → 近晕 → 主弧。
    // 光晕用两层更宽的半透明弧衰减而非 blur，两端可同构、无 GPU 滤镜依赖。
    val ringTrack: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.12))
    /** 达成态轨道淡出，让闭环本身更亮 */
    val ringTrackDone: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.06))
    val ringGlass: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.05))
    val ringGlowNear: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.16))
    val ringGlowFar: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.10))
    /** 达成态光晕：常态 ×1.4 */
    val ringGlowNearDone: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.224))
    val ringGlowFarDone: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.14))
    val ringInnerBorder: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.06))

    // ── 玻璃与描边 ────────────────────────────────────────────
    // v2：结构边框退化为发丝分隔（只分行、不勾轮廓），见 design-system-v2.md §2。
    val hairline: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.06))
    val line10: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.06))
    val line14: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.06))
    val line16: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.10))
    val glass4: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.04))
    val glass6: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.06))
    val glass8: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.08))
    val glass10: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.10))

    // ── 半透明白阶 ────────────────────────────────────────────
    /** 浮层/弹层卡片底（v2）：悬浮级，与鸿蒙 SURFACE_LEVEL_FLOATING 同值。 */
    val menuSurface: Color = levelFloating

    /** 10% 白（字面白阶；v2 起不再作浮层描边用）。 */
    val white10: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.10))

    val white32: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.32))
    val white40: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.40))
    val white48: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.478))
    val white54: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.54))
    val white56: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.561))
    val white60: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.60))
    val white62: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.62))
    val white65: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.65))
    val white70: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.70))
    val white87: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.87))
    val white90: Color = Color(FtColorUtil.rgba(243, 251, 247, 0.90))
    /** 92% 白：文字按钮按下态（docs/ui/buttons.md §2）。 */
    val white92: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.92))

    // ── 按钮（docs/ui/buttons.md 三变体，两端同值） ───────────────
    /** 次操作常态面（v2）：10% 白。去描边后靠面本身立住，故由 6% 上调。 */
    val buttonSecondary: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.10))
    /** 次操作按下态面（v2）：16% 白。 */
    val buttonSecondaryPressed: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.16))
    /** 次操作禁用面（v2）：4% 白。 */
    val buttonSecondaryDisabled: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.04))
    /** v2 已弃用：次操作不再描边，保留名防引用断裂。 */
    val buttonSecondaryBorder: Color = Color(FtColorUtil.rgba(0, 0, 0, 0.0))
    /** v2 已弃用：同上。 */
    val buttonSecondaryBorderDisabled: Color = Color(FtColorUtil.rgba(0, 0, 0, 0.0))
    /** 获焦描边：accent 60%。 */
    val buttonFocusBorder: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.60))
    /** 获焦外圈：accent 30%，2dp。 */
    val buttonFocusRing: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.30))

    // ── 训练完成页专属 ────────────────────────────────────────
    val completeBg: Color = levelPage
    val completeCheck: Color = Color(0xFF7EF0CB)
    val completeCircle: Color = levelInset
    val completeCircleBorder: Color = Color(FtColorUtil.rgba(80, 236, 167, 0.23))
    val completeSub: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.72))

    // ── 首页 / 回顾页专属 ─────────────────────────────────────
    val tabPill: Color = levelBlock
    val tabPillActive: Color = levelInset
    val statBg: Color = levelCard
    val streakBg: Color = levelBlock
    val streakSurface: Color = levelBlock
    val streakDayOn: Color = Color(0xFF50ECA7)
    val streakDayOff: Color = Color(FtColorUtil.rgba(255, 255, 255, 0.078))
    val surfaceStat: Color = levelBlock

    // ── 状态 / 稀有强调 ───────────────────────────────────────
    val warn: Color = Color(0xFFFFD7C5)
    val warnBorder: Color = Color(FtColorUtil.rgba(255, 176, 150, 0.55))
    val gold: Color = Color(0xFFD3B487)
    val gold12: Color = Color(FtColorUtil.rgba(211, 180, 135, 0.12))

    // ── 计划执行时间轴（回顾页候选 C，与鸿蒙同值）─────────────────
    /** 轴线：#343434（白 14% 级不透明值）。 */
    val planTimelineTrack: Color = Color(0xFF343434)
    /** 未练（MISSED）大节点填充：暖灰褐 #3A302C。 */
    val planTimelineMissed: Color = Color(0xFF3A302C)
    /** 未练大节点中心点：#D6A48C。 */
    val planTimelineMissedDot: Color = Color(0xFFD6A48C)
    /** 计划日练非本计划（TRAINED_OFF_PLAN）大节点填充：深绿 #264034。 */
    val planTimelineOffPlan: Color = Color(0xFF264034)
    /** 非计划日休息（REST）小点：#5F5F5F。 */
    val planTimelineRestDot: Color = Color(0xFF5F5F5F)
    /** 未到期描边环 + 节点下非今天标签：#7D7D7D（白 45% 级不透明值）。 */
    val planTimelineMuted: Color = Color(0xFF7D7D7D)
}
