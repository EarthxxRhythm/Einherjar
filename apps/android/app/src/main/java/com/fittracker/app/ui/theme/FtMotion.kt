package com.fittracker.app.ui.theme

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing

/**
 * 动效令牌。
 *
 * 时长与曲线取自 `design/06_prototype_redraw/TOKENS.md` §4.2（由原型 CSS 解析得出），
 * 曲线字面值来自各屏 `@keyframes` / `transition` 声明。
 * 屏内禁止散落魔法时长，一律引用本表。
 */
object FtMotion {

    // ── 时长（毫秒） ──────────────────────────────────────────
    const val DURATION_PRESS = 120          // .12s 按压
    const val DURATION_COLOR_FAST = 160     // .16s 色/边框
    const val DURATION_COLOR_BASE = 180     // .18s 色
    const val DURATION_OVERLAY = 220        // .22s backdrop / modal / veil
    const val DURATION_MODAL = 200          // .2s 全模态面板进场（训练预览覆盖层，对齐鸿蒙 PencilAppShell）
    const val DURATION_PANEL = 280          // .28s ~ .3s sheet
    const val DURATION_CHROME = 220         // 头部/底栏收起（沿用 OVERLAY 语汇，单列便于调参）
    const val DURATION_SEG_SLIDE = 220      // 分段控件选中块滑动（与鸿蒙 DURATION_SEG_SLIDE 同值）
    // Tab 内容切换交叉淡入（FlClash 口径）：220ms easeInOut 纯透明度，新旧页同时
    // 淡入淡出，无位移、无缩放。消费点 FtNavTransitions（tab↔tab）；减动效时直接
    // 落位（Enter/ExitTransition.None），不走 DURATION_NAV_REDUCED 的 120ms 降级。
    const val DURATION_TAB_CROSSFADE = 220
    const val DURATION_RECORD = 180         // recordIn .18s
    const val DURATION_MARKER = 300         // markerPop .3s
    const val DURATION_PROGRESS = 350       // .goal-fill width .35s（TOKENS §5 建议补入）
    const val DURATION_CORE = 460           // coreIn .46s
    const val DURATION_SEG_POP = 460        // segPop .46s
    // 本动作录满后的完成态停留（与鸿蒙 ADVANCE_HOLD_MS 同值）：让 Dock 的「已完成」与满格胶囊
    // 先被看见，再翻到下一个动作。不进 DURATION_* 的「动画时长」语汇——它等的是可读性，不是动画。
    const val DURATION_ADVANCE_HOLD = 800
    const val DURATION_CF_POP = 500         // cf-pop .5s
    const val DURATION_CF_RISE_FAST = 450   // cf-rise .45s
    const val DURATION_CF_RISE_BASE = 500   // cf-rise .5s
    const val DURATION_CONFETTI_FLY = 1100  // confettiFly 1.1s
    const val DURATION_CONFETTI_FALL = 2600 // cf-fall 2.6s
    const val DURATION_PULSE = 1600         // livePulse 1.6s

    // ── 字段校验失败的「左右抖动」（原型 CSS `@keyframes shake` 的等价物） ──
    //
    // 数值与 Harmony 侧 `common/utils/FieldShake.ets` + `MotionTokens.SHAKE_*` 逐值一致，
    // 保证双端观感相同：峰值 10、10 段 × 50ms（总 500ms）。
    // 设计基准 430 空间下 1px = 1dp——画布缩放由 FtCanvas 统一施加。
    const val SHAKE_AMPLITUDE = 10f
    const val DURATION_SHAKE_STEP = 50

    /**
     * 抖动位移序列（[SHAKE_AMPLITUDE] 的倍数），逐段对应 CSS `@keyframes shake`：
     * 10%→-1 20%→+1 30%→-0.8 40%→+0.6 50%→-1
     * 60%→+1 70%→-0.8 80%→+0.6 90%→-0.4 100%→0。
     *
     * 50% 处回到满幅 -1——CSS 是「两轮满幅 + 尾部收敛」，不是单向衰减；末项为 0 保证回到原位。
     */
    val SHAKE_STEPS: List<Float> = listOf(-1f, 1f, -0.8f, 0.6f, -1f, 1f, -0.8f, 0.6f, -0.4f, 0f)

    // ── 曲线 ──────────────────────────────────────────────────
    /** 原型全局 `--ease`：cubic-bezier(.2, .7, .2, 1) */
    val EASE_MOTION: Easing = CubicBezierEasing(0.2f, 0.7f, 0.2f, 1f)

    /** 面板 / sheet：cubic-bezier(.32, .72, .3, 1) */
    val EASE_PANEL: Easing = CubicBezierEasing(0.32f, 0.72f, 0.3f, 1f)

    /** 彩带飞散：cubic-bezier(.16, .7, .3, 1) */
    val EASE_FLY: Easing = CubicBezierEasing(0.16f, 0.7f, 0.3f, 1f)

    /** 彩带下落：cubic-bezier(.2, .55, .35, 1) */
    val EASE_FALL: Easing = CubicBezierEasing(0.2f, 0.55f, 0.35f, 1f)

    /**
     * 入场曲线：cubic-bezier(.2, .8, .2, 1) —— 起步快、收尾稳。
     *
     * 与按压语汇 [EASE_MOTION] 不同：按压要「立刻给反馈」，入场要「柔和落位」。
     * 用于卡片入场、页面元素错峰出现。
     */
    val EASE_ENTER: Easing = CubicBezierEasing(0.2f, 0.8f, 0.2f, 1f)

    /** 入场时长（卡片淡入 + 上移落位）。 */
    const val DURATION_ENTER = 320

    /** 列表项错峰间隔。 */
    const val DURATION_STAGGER = 40

    /**
     * 首页今日卡环形进度补间：环的扫过角度与中心数字在同一 1200ms 内从 0 走到目标。
     *
     * 与鸿蒙 `MotionTokens.DURATION_RING_FILL` 同值，曲线同为 [EASE_ENTER]——
     * 两端都由「一个缓动后的完成度」同时驱动环和数字，同步不是两条动画的巧合。
     */
    const val DURATION_RING_FILL = 1200

    // ── 居中模态弹窗（首页体重 gate）进场弹簧 ──────────────────────────
    //
    // 与鸿蒙 `MotionTokens.SPRING_MODAL_IN = curves.springMotion(0.42, 0.72)` 同源：
    // dampingFraction 0.72 → 有可见过冲；response 0.42s → stiffness = (2π / 0.42)² ≈ 224。
    /** 进场缩放起点（鸿蒙 `MotionTokens.MODAL_GATE_SCALE` 同值）。 */
    const val GATE_ENTER_SCALE = 0.86f

    /** 阻尼比：< 1 才有回弹（对齐鸿蒙 springMotion 第二参）。 */
    const val GATE_SPRING_DAMPING = 0.72f

    /** 刚度：由鸿蒙 response 0.42s 换算 (2π / 0.42)² ≈ 224。 */
    const val GATE_SPRING_STIFFNESS = 224f

    // ── 体重记录底部面板（对齐鸿蒙 WeightRecordDialog） ──────────────
    /** 面板自屏外升起（用户指定 0.5s）。 */
    const val DURATION_PANEL_RAISE = 500

    /** 面板内平滑曲线绘制 / 末端数字滚动（用户指定 1.2s）。 */
    const val DURATION_CHART_DRAW = 1200

    /**
     * 抖动曲线：CSS `ease-in-out` 的等价贝塞尔 (0.42, 0, 0.58, 1)。
     *
     * 不复用 [EASE_MOTION]——那是按压语汇（更快收束）；抖动需在每段关键帧间隔内缓入缓出。
     * 与 Harmony 侧 `MotionTokens.EASE_SHAKE` 同值。
     */
    val EASE_SHAKE: Easing = CubicBezierEasing(0.42f, 0f, 0.58f, 1f)

    /**
     * Tab 交叉淡入曲线（FlClash 口径）：CSS `ease-in-out` 等价贝塞尔 (0.42, 0, 0.58, 1)。
     *
     * 与 [EASE_SHAKE] 同值不同义：抖动是逐段关键帧缓入缓出，Tab 切换是整段
     * [DURATION_TAB_CROSSFADE] 的纯透明度交叉。单列 token 免得日后调一处误伤另一处。
     */
    val EASE_TAB_CROSSFADE: Easing = CubicBezierEasing(0.42f, 0f, 0.58f, 1f)

    // ── 按压缩放系数（原型多处 `.985` / `.96` / `.98` / `.94`） ──
    const val PRESS_SCALE_CTA = 0.985f

    /**
     * 平面按钮按下态缩放（docs/ui/buttons.md §2）。
     *
     * 按钮已从「厚底 + 下沉」改为平面按压：按下只做 0.99 的轻微内收 + 面色阶变化，
     * 时长 [DURATION_PRESS] 120ms。与鸿蒙 `MotionTokens.PRESS_CTA_SCALE` 同值。
     */
    const val PRESS_CTA_SCALE = 0.99f
    const val PRESS_SCALE_CARD = 0.98f
    const val PRESS_SCALE_TAB_CENTER = 0.96f
    const val PRESS_SCALE_ICON_BTN = 0.94f

    /**
     * 按压回弹弹簧（对齐鸿蒙 `MotionTokens.SPRING_PRESS` = `curves.springMotion(0.28, 0.85)`）。
     *
     * response 0.28s → stiffness = (2π / 0.28)² ≈ 504；dampingFraction 0.85 → 轻微过冲。
     * 与上方 `GATE_SPRING_*` 同一换算式，但取「快而脆」而非 0.42s 的慢弹簧。
     */
    const val PRESS_SPRING_DAMPING = 0.85f

    /** 刚度：由鸿蒙 response 0.28s 换算 (2π / 0.28)² ≈ 504。 */
    const val PRESS_SPRING_STIFFNESS = 504f

    /** 按压收起比例（鸿蒙 `MotionTokens.PRESS_CLOSE` 同值）。比 `PRESS_SCALE_ICON_BTN`(0.94) 更收。 */
    const val PRESS_CLOSE_SCALE = 0.86f

    // ── 底部导航 v2 弹簧（与鸿蒙 `MotionTokens.NAV_SPRING_*` 同值，两侧改一边必须改另一边）──
    //
    // 口径：Compose `spring(dampingRatio, stiffness)`；鸿蒙是 `springMotion(T, ζ)`，T 为自然周期。
    // 换算（质量归一）：k = 4π²/T²。下表两列就是同一枚弹簧的两种写法：
    //
    // | 用途 | 鸿蒙 springMotion(T, ζ) | Android spring(ζ, k) | FlClash 原始值 |
    // | --- | --- | --- | --- |
    // | 滑块跨格 | (0.40, 0.85) | (0.85, 246.7) | k=246.7 ζ=0.85 |
    // | 拖动跟手 | (0.20, 0.90) | (0.90, 1024) | k=1024 ζ=0.9 |
    // | 轨道鼓起 | (0.36, 0.60) | (0.60, 311) | k=311 ζ=0.593 |
    // | 抬起/回落 | (0.25, 1.0) | (1.0, 631.7) | k=631.7 ζ=1.0 |
    // | jelly 形变 | (0.63, 0.40) | (0.40, 100) | k=100 ζ=0.4 |
    // | 橡皮筋跟手 | (0.12, 1.0) | (1.0, 2741.6) | k=2741.6 ζ=1.0 |
    //
    // 两列的 2–4% 差额不是笔误：鸿蒙侧写的是四舍五入后的 T（0.36 / 0.20），
    // 安卓侧直接沿用 FlClash 的 k（311 / 1024）。方向一致、量级一致，观感无差；
    // `tools/check-nav-parity.test.mjs` 按 5% 容差比对这两列。

    /** 滑块跨格移动：主运动，收尾轻弹。 */
    const val NAV_SPRING_TRAVEL_DAMPING = 0.85f
    const val NAV_SPRING_TRAVEL_STIFFNESS = 246.7f

    /** 拖动跟手：极硬，跟手不飘靠这一条。 */
    const val NAV_SPRING_FOLLOW_DAMPING = 0.90f
    const val NAV_SPRING_FOLLOW_STIFFNESS = 1024f

    /** 轨道按下鼓起 / 松手回落。 */
    const val NAV_SPRING_PRESS_DAMPING = 0.60f
    const val NAV_SPRING_PRESS_STIFFNESS = 311f

    /** 滑块按下放大 / 到位后回落：临界阻尼，干脆不过冲。 */
    const val NAV_SPRING_LIFT_DAMPING = 1.0f
    const val NAV_SPRING_LIFT_STIFFNESS = 631.7f

    /** jelly 形变：ζ 明显 < 1 → 液体感的余振。 */
    const val NAV_SPRING_JELLY_DAMPING = 0.40f
    const val NAV_SPRING_JELLY_STIFFNESS = 100f

    /** 越界橡皮筋跟随：最快的一条，橡皮筋才有「即时」手感。 */
    const val NAV_SPRING_TRACK_DAMPING = 1.0f
    const val NAV_SPRING_TRACK_STIFFNESS = 2741.6f

    /** 减少动画降级时长（与鸿蒙 `MotionTokens.DURATION_NAV_REDUCED` 同值，规格要求 ≤150ms）。 */
    const val DURATION_NAV_REDUCED = 120

    // ── 设计系统 v2 统一弹簧（FlClash/prism_ui 实测值，docs/ui/design-system-v2.md §3）──
    // 与鸿蒙 MotionTokens.SPRING_* 逐值对应：鸿蒙 springMotion(T, ζ)，T=2π/√k。
    // 规则：位移/缩放一律弹簧、可打断继承速度；只有纯透明度可用 200–220ms easeInOut。
    // 训练输入等高频控件保留内收按压（PRESS_*），膨胀只给导航/分段/按钮类控件。

    /** 按压膨胀（不是缩小）：小控件最多放大 1.25 倍、总生长上限 16dp。 */
    const val SWELL_SPRING_DAMPING = 0.59f
    const val SWELL_SPRING_STIFFNESS = 311f
    const val SWELL_MAX_GROWTH_DP = 16f
    const val SWELL_MAX_SCALE = 1.25f
    /** 拖动拉扯上限 = 短边 × 7/32，拉力走橡皮筋衰减。 */
    const val PULL_LIMIT_RATIO = 0.21875f

    /** 分段控件滑块滑移：过冲约 0.6%。 */
    const val SEG_SLIDE_SPRING_DAMPING = 0.85f
    const val SEG_SLIDE_SPRING_STIFFNESS = 240f
    /** 分段透镜按下抬起外扩：临界阻尼。 */
    const val SEG_LIFT_SPRING_DAMPING = 1.0f
    const val SEG_LIFT_SPRING_STIFFNESS = 600f
    /** 分段透镜拖动跟手：硬跟手不飘，落位才换 SEG_SLIDE。 */
    const val SEG_FOLLOW_SPRING_DAMPING = 0.87f
    const val SEG_FOLLOW_SPRING_STIFFNESS = 500f
    /** 透镜抬起外扩比例：横向微扩、纵向冲出轨道（与鸿蒙同值）。 */
    const val LENS_LIFT_SCALE_X = 1.04f
    const val LENS_LIFT_SCALE_Y = 1.18f

    /** 底部 Sheet 吸附/呈现：临界阻尼，档位 56%/90%。 */
    const val SHEET_SPRING_DAMPING = 1.0f
    const val SHEET_SPRING_STIFFNESS = 322f

    /** 锚点菜单打开（从控件长出）：峰值过冲约 2.8%。 */
    const val POPUP_OPEN_SPRING_DAMPING = 0.75f
    const val POPUP_OPEN_SPRING_STIFFNESS = 400f
    /** 锚点菜单关闭（缩回控件）：内容先模糊淡出。 */
    const val POPUP_CLOSE_SPRING_DAMPING = 0.80f
    const val POPUP_CLOSE_SPRING_STIFFNESS = 165f

    /** 居中弹窗进场：scale 1.2→1，临界阻尼；退出只淡出不缩放。 */
    const val ALERT_SPRING_DAMPING = 1.0f
    const val ALERT_SPRING_STIFFNESS = 522f
    const val ALERT_ENTER_SCALE = 1.2f

    /** 页面推进：临界阻尼，旧页后退 30% 并变暗 10%。 */
    const val PAGE_PUSH_SPRING_DAMPING = 1.0f
    const val PAGE_PUSH_SPRING_STIFFNESS = 439f

    /** 分组展开/折叠：整块抽出，不淡入不交错。 */
    const val UNFOLD_SPRING_DAMPING = 1.0f
    const val UNFOLD_SPRING_STIFFNESS = 632f

    /** 搜索框形变展开。 */
    const val SEARCH_SPRING_DAMPING = 0.75f
    const val SEARCH_SPRING_STIFFNESS = 390f

    /** 内容 blur+fade 的模糊量（dp）：出现 4→0，消失先糊后缩。 */
    const val CONTENT_BLUR_DP = 4f
}
