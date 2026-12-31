package com.fittracker.app.ui.components

import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationSpec
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.fittracker.app.R
import com.fittracker.app.nav.FtRoute
import com.fittracker.app.nav.FtRoutes
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtMotion
import com.fittracker.app.ui.theme.FtShape
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * 底部主导航：**4 图标胶囊轨道 + 右侧独立训练键**。
 *
 * 与鸿蒙 `BottomTabBar.ets` 同构（几何 `FtNavGeometry` / 动效 `FtMotion.NAV_SPRING_*`）。
 * 几何、状态、动效、a11y 的完整口径见 `design/04_component_specs/bottom_nav.md`。
 *
 * ── 为什么不是 Material NavigationBar ────────────────────────
 * 选中态是一个**会滑、会被拖、会变形**的实体（48 正圆滑块，F1 白色 16%），
 * 不是一个逐格换色的按钮。位移是主信号，图标变色（62% 白 → 纯白）是辅信号；
 * 强调绿只给训练圆钮。安卓无真背景模糊：胶囊用半透明底 + 描边 + 阴影近似毛玻璃。
 *
 * ── 手势为什么自己写 ──────────────────────────────────────
 * `detectDragGestures` 要等越过 slop 才回调首次拖动，而规格要求**按下即把滑块目标设为
 * 手指所在格**（不等抬手）。所以用 `awaitEachGesture` + `awaitFirstDown` 自己收
 * down/move/up 三段：down 就驱动滑块，move 判 slop 后转「跟手」，up 做甩动投影。
 *
 * ── 轻点为什么交给子节点的 clickable ─────────────────────────
 * 点击语义必须留在「每一格」上，屏幕朗读才有可聚焦的 Tab。父层只处理拖动提交
 * （`drag == true` 时在 up 里 onSelect），两条路径不会重复导航。
 */
@Composable
fun FtBottomTabBar(
    currentRouteId: String,
    onSelect: (String) -> Unit,
    onWorkout: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val tabs: List<FtRoute> = FtRoutes.tabs
    val selectedIndex = tabs.indexOfFirst { it.id == currentRouteId }
    val reduceMotion = rememberReduceMotion()
    val haptic = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current.density

    // 动效状态。全部是槽位/dp 单位，与 `FtNavGeometry` 的坐标系一致。
    val position = remember { Animatable(selectedIndex.coerceAtLeast(0).toFloat()) }
    val lift = remember { Animatable(1f) }
    val jelly = remember { Animatable(0f) }
    val trackScale = remember { Animatable(1f) }
    /** 0 = 常态填充（白 .16），1 = 按下填充（白 .24）。用**比例**而不是两个颜色做动画。 */
    val pressFill = remember { Animatable(0f) }
    var gestureActive by remember { mutableStateOf(false) }
    var jellyResetJob by remember { mutableStateOf<Job?>(null) }
    var liftJob by remember { mutableStateOf<Job?>(null) }
    /**
     * 应该染成主色的那一格 = 滑块中心所在格。
     *
     * 用 `derivedStateOf` 包一层：`position.value` 每帧都变，但取整后的**下标**只在跨格时变，
     * 这样拖动过程中只有 4 次重组，而不是每帧重排四个 Icon。
     */
    val litIndex by remember {
        derivedStateOf { navLitTabIndex(position.value) }
    }

    // 弹簧 / 降级时长。降级时一律 120ms 线性，且不产生形变。
    val travelSpec: AnimationSpec<Float> = if (reduceMotion) {
        tween(FtMotion.DURATION_NAV_REDUCED)
    } else {
        spring(FtMotion.NAV_SPRING_TRAVEL_DAMPING, FtMotion.NAV_SPRING_TRAVEL_STIFFNESS)
    }
    val followSpec: AnimationSpec<Float> = if (reduceMotion) {
        tween(FtMotion.DURATION_NAV_REDUCED)
    } else {
        spring(FtMotion.NAV_SPRING_FOLLOW_DAMPING, FtMotion.NAV_SPRING_FOLLOW_STIFFNESS)
    }
    val pressSpec: AnimationSpec<Float> = if (reduceMotion) {
        tween(FtMotion.DURATION_NAV_REDUCED)
    } else {
        spring(FtMotion.NAV_SPRING_PRESS_DAMPING, FtMotion.NAV_SPRING_PRESS_STIFFNESS)
    }
    val liftSpec: AnimationSpec<Float> = if (reduceMotion) {
        tween(FtMotion.DURATION_NAV_REDUCED)
    } else {
        spring(FtMotion.NAV_SPRING_LIFT_DAMPING, FtMotion.NAV_SPRING_LIFT_STIFFNESS)
    }
    val jellySpec: AnimationSpec<Float> = if (reduceMotion) {
        tween(FtMotion.DURATION_NAV_REDUCED)
    } else {
        spring(FtMotion.NAV_SPRING_JELLY_DAMPING, FtMotion.NAV_SPRING_JELLY_STIFFNESS)
    }

    /**
     * 外部路由变化（Tab 保栈切换、返回键、深链）→ 滑块跟过去。
     * 手势期间不抢：抬手时按手指位置提交（与鸿蒙 `onCurrentKeyChanged` 同判据）。
     */
    LaunchedEffect(selectedIndex) {
        if (selectedIndex < 0 || gestureActive) return@LaunchedEffect
        if (abs(position.value - selectedIndex) < FtNavMetrics.SETTLE_EPSILON) return@LaunchedEffect
        position.animateTo(selectedIndex.toFloat(), travelSpec)
    }

    // 「整组居中 + 窄屏压格子」需要可用宽度：BoxWithConstraints 给 maxWidth，
    // 解算全在 `navResolveLayout`（纯函数、JVM 可测），这里只把结果喂下去。
    BoxWithConstraints(modifier = modifier.fillMaxWidth()) {
    val layout = remember(maxWidth) { navResolveLayout(maxWidth.value) }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            // 底栏区域本身透明：轨道与训练键是两枚悬浮实体，方色块会让圆角浮不起来。
            // 系统手势条区由 navigationBarsPadding 兜底。
            .navigationBarsPadding()
            // 组居中：侧边距由布局解算给出（390dp → 29，320dp → 16）。
            // 距底 F1 22dp（navigationBarsPadding 再叠系统手势条安全区）。
            .padding(
                start = layout.sideInset.dp,
                end = layout.sideInset.dp,
                top = 8.dp,
                bottom = FtNavMetrics.BOTTOM_INSET.dp,
            ),
        // 轨道↔训练键的间距**固定 10**（F1），不再 SpaceBetween 弹性拉伸。
        horizontalArrangement = Arrangement.spacedBy(layout.gap.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // ── 胶囊轨道 ──────────────────────────────────────────────
        Box(
            modifier = Modifier
                .width(layout.trackWidth.dp)
                .height(layout.trackHeight.dp)
                .graphicsLayer {
                    scaleX = trackScale.value
                    scaleY = trackScale.value
                }
                // 胶囊柔阴影（2026-12-26 去描边；2026-12-27 可见性反馈加深）：offset (0, 12)、blur 32、black 45%。
                // 更大模糊 + 更低下移 + 更低不透明度，边界靠阴影渐变而不是描边硬线。
                // Compose 的 `Modifier.shadow` 没有 offsetY 参数，且默认向下投的阴影在贴屏底时
                // 几乎看不见；胶囊与卡片同色阶（18 vs 23）后，这条阴影是「胶囊浮起来」的唯一依据。
                .drawBehind {
                    drawIntoCanvas { canvas ->
                        val paint = Paint()
                        val framework = paint.asFrameworkPaint()
                        framework.isAntiAlias = true
                        framework.color = android.graphics.Color.BLACK
                        framework.setShadowLayer(
                            32.dp.toPx(), 0f, 12.dp.toPx(),
                            // 2026-12-27 可见性反馈：黑 35% → 45%（alpha 115），与鸿蒙 ShadowTokens.NAV 同值。
                            android.graphics.Color.argb(115, 0, 0, 0),
                        )
                        val radius = size.height / 2f
                        canvas.nativeCanvas.drawRoundRect(
                            0f, 0f, size.width, size.height, radius, radius, framework,
                        )
                    }
                }
                .background(FtColor.navCapsuleFill, FtShape.pill)
                // 轨道尺寸全部来自 `layout`（390dp：262×60；320dp 压格子后 218），
                // 内边距算在组件尺寸内：内容宽 = trackWidth − 2×CAPSULE_PAD，
                // 恰好等于 slotWidth × 4。这里的数字不要写死——改屏宽就会变。
                // 2026-12-26 真机反馈去描边：边界靠上方柔阴影，不再画 1dp 白边。
                .pointerInput(reduceMotion, layout) {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        val startXDp = (down.position.x / density) - CONTENT_INSET
                        val startIndex = navSlotIndexOf(startXDp, layout.slotWidth)

                        gestureActive = true
                        scope.launch { trackScale.animateTo(FtNavMetrics.TRACK_PRESS_SCALE, pressSpec) }
                        scope.launch { pressFill.animateTo(1f, pressSpec) }
                        scope.launch { lift.animateTo(FtNavMetrics.INDICATOR_LIFT_SCALE, liftSpec) }
                        // 按下即走：手指落在哪一格，滑块立刻往哪一格去。
                        scope.launch { position.animateTo(startIndex.toFloat(), travelSpec) }

                        var lastX = startXDp
                        var lastTime = down.uptimeMillis
                        var velocity = 0f
                        var dragging = false
                        var crossedIndex = startIndex

                        while (true) {
                            val event = awaitPointerEvent()
                            val change: PointerInputChange =
                                event.changes.firstOrNull { it.id == down.id } ?: break
                            val xDp = (change.position.x / density) - CONTENT_INSET

                            if (change.pressed) {
                                // 时间戳差 → 瞬时速度（格/秒）；下限 1/240s 防除零与尖峰。
                                val seconds = ((change.uptimeMillis - lastTime).coerceAtLeast(1)) / 1000f
                                val instant = (xDp - lastX) / seconds / layout.slotWidth
                                val previous = velocity
                                velocity = instant * 0.6f + previous * 0.4f

                                if (!dragging && abs(xDp - startXDp) > FtNavMetrics.DRAG_SLOP) {
                                    dragging = true
                                }
                                if (dragging) {
                                    val raw = navSlotPositionAt(xDp, layout.slotWidth)
                                    val clamped = navClampWithRubberBand(raw, layout.slotWidth)
                                    scope.launch { position.animateTo(clamped, followSpec) }
                                    val crossed = clamped.roundToInt()
                                    if (crossed != crossedIndex) {
                                        crossedIndex = crossed
                                        if (!reduceMotion) {
                                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                        }
                                    }
                                    if (!reduceMotion) {
                                        val braking = ((abs(previous) - abs(velocity)) / seconds).coerceAtLeast(0f)
                                        val target = navJellyStretch(velocity, braking)
                                        scope.launch { jelly.animateTo(target, jellySpec) }
                                        // 手指停住后不再有 MOVE 事件 → 用空闲定时器把形变归零。
                                        jellyResetJob?.cancel()
                                        jellyResetJob = scope.launch {
                                            delay(60)
                                            jelly.animateTo(0f, jellySpec)
                                        }
                                    }
                                }
                                lastX = xDp
                                lastTime = change.uptimeMillis
                            } else {
                                // ── 抬起 ────────────────────────────────────
                                gestureActive = false
                                val fingerPosition = navSlotPositionAt(xDp, layout.slotWidth)
                                var target = navSlotIndexOf(xDp, layout.slotWidth)
                                if (dragging && !reduceMotion) {
                                    target = navProjectThrow(fingerPosition, velocity)
                                }
                                scope.launch { trackScale.animateTo(1f, pressSpec) }
                                scope.launch { pressFill.animateTo(0f, pressSpec) }
                                scope.launch { jelly.animateTo(0f, jellySpec) }
                                scope.launch { position.animateTo(target.toFloat(), travelSpec) }
                                // 高亮等滑块到位再落：窗口按跨了几格缩放（单格 220ms、两格及以上封顶 400ms）。
                                // 先取消上一个回落 job——连点时旧窗口不能把新高亮提前拍下去。
                                liftJob?.cancel()
                                if (reduceMotion) {
                                    scope.launch { lift.animateTo(1f, liftSpec) }
                                } else {
                                    val holdMs = highlightHoldMs(target - fingerPosition).toLong()
                                    liftJob = scope.launch {
                                        delay(holdMs)
                                        lift.animateTo(1f, liftSpec)
                                    }
                                }
                                // 只有拖动由父层提交；轻点由每格的 clickable 提交。
                                if (dragging) {
                                    tabs.getOrNull(target)?.let { route ->
                                        if (route.id != currentRouteId) onSelect(route.id)
                                    }
                                }
                                break
                            }
                        }
                    }
                },
        ) {
            // 选中滑块：位移（px，由 Animatable 驱动）+ 抬起缩放 + 形变（宽 ×(1+s)、高 ×(1−1.4s)）。
            if (selectedIndex >= 0) {
                val jellyValue = jelly.value
                Box(
                    modifier = Modifier
                        .offset {
                            IntOffset(
                                x = navIndicatorOffsetX(position.value, layout.slotWidth).dp.roundToPx(),
                                // Compose 的 offset 原点是 Box 左上角（没有 padding），
                                // 所以按**轨道高**居中：(60 − 48) / 2 = 6。
                                // 旧写法 (contentHeight − indicatorSize)/2 = −2 少加了 CONTENT_INSET(5)，
                                // 真机实测滑块中心比轨道中心高 5.04dp、上缘冲出胶囊 2dp。
                                y = ((layout.trackHeight - layout.indicatorSize) / 2f)
                                    .dp.roundToPx(),
                            )
                        }
                        .size(layout.indicatorSize.dp)
                        .graphicsLayer {
                            // 竖向恒为 lift（高度固定 48，永不出条）；横向仍随速度拉伸，
                            // 但夹到不超格宽（320dp 格只有 51，拉伸几乎被压平）。
                            val maxStretch = navMaxStretch(
                                lift.value, layout.indicatorSize, layout.slotWidth,
                            )
                            scaleX = lift.value * (1f + jellyValue.coerceAtMost(maxStretch))
                            scaleY = lift.value
                        }
                        .background(
                            color = lerp(FtColor.navIndicatorFill, FtColor.navIndicatorFillPressed, pressFill.value),
                            shape = CircleShape,
                        )

                )
            }

            // 4 枚纯图标按钮：点击语义与无障碍焦点都在这一层（滑块不参与点击）。
            Row(
                modifier = Modifier
                    .fillMaxHeight()
                    // 与滑块同一内缩：描边 + 内边距（Compose 的 border 不吃布局，故手算）。
                    .padding(horizontal = CONTENT_INSET.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                tabs.forEachIndexed { index, route ->
                    val active = route.id == currentRouteId
                    Box(
                        modifier = Modifier
                            .width(layout.slotWidth.dp)
                            .height(layout.contentHeight().dp)
                            // 焦点目标只由一个 modifier 提供：`clickable` 本身就会让节点可获焦。
                            // 再叠 `.focusable()` 会产生**两个焦点目标**（TAB 每隔一格停在
                            // 无语义的重复目标上）。v4（2026-12-05 用户定）不做焦点环视觉，
                            // 但焦点可达与遍历序仍由 `FtBottomTabBarFocusTest` 守着。
                            .clickable(
                                interactionSource = remember { MutableInteractionSource() },
                                indication = null,
                                role = Role.Tab,
                                onClick = { if (!active) onSelect(route.id) },
                            )
                            .semantics {
                                selected = active
                                role = Role.Tab
                                contentDescription =
                                    (route.tabLabel ?: route.label) + if (active) "，已选中" else ""
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            painter = painterResource(tabIconRes(route.id)),
                            contentDescription = null,
                            modifier = Modifier.size(layout.iconSize.dp),
                            // 只有滑块盖住的那一枚是纯白，其余 62% 白（F1）。
                            // 归属看滑块位置而不是 currentRouteId——后者会让「已到第 2 格、
                            // 第 1 枚还绿」出现两个选中信号。
                            tint = if (index == litIndex) FtColor.navActive else FtColor.navInactive,
                        )
                    }
                }
            }
        }

        // ── 训练键（动作入口，不属于轨道） ─────────────────────────
        Box(
            modifier = Modifier
                .size(layout.workoutSize.dp)
                // 训练圆钮柔阴影（2026-12-26 同步柔化）：0 12 32 rgba(80,236,167,0.20)。
                .drawBehind {
                    drawIntoCanvas { canvas ->
                        val paint = Paint()
                        val framework = paint.asFrameworkPaint()
                        framework.isAntiAlias = true
                        framework.color = android.graphics.Color.argb(255, 80, 236, 167)
                        framework.setShadowLayer(
                            32.dp.toPx(), 0f, 12.dp.toPx(),
                            android.graphics.Color.argb(51, 80, 236, 167),
                        )
                        val radius = size.height / 2f
                        canvas.nativeCanvas.drawRoundRect(
                            0f, 0f, size.width, size.height, radius, radius, framework,
                        )
                    }
                }
                .background(FtColor.accent, CircleShape)
                // 2026-12-26 去描边：训练圆钮同样不描边，靠柔化的绿色阴影与色差分界。
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    role = Role.Button,
                    onClick = onWorkout,
                )
                .semantics { contentDescription = "训练" },
            contentAlignment = Alignment.Center,
        ) {
            // 训练图标是生图裁切位图（2026-12-26 用户选定，矢量描摹作废）：
            // 深色已烘焙进 PNG，不染色（tint 会把片心绿环一起染掉）。
            Image(
                painter = painterResource(R.drawable.ic_tab_workout),
                contentDescription = null,
                modifier = Modifier.size(FtNavMetrics.WORKOUT_ICON_SIZE.dp),
            )
        }
    }
    }
}

/**
 * 轨道左/上边缘到内容区的距离 = 描边 + 内边距。
 *
 * 与鸿蒙 `BottomTabBar.CONTENT_INSET` 同值。触摸事件坐标以**边框盒**左上角为原点，
 * 故换算内容坐标、计算滑块偏移都要先减掉它（只减内边距会整体偏 1dp）。
 */
private val CONTENT_INSET: Float = FtNavMetrics.BORDER + FtNavMetrics.CAPSULE_PAD


/**
 * 减少动画判据：系统「动画程序时长缩放」为 0 时走静态。
 *
 * 抽成纯函数是为了能在 JVM 上断言（`FtNavGeometryTest`）——`DurationScale=0` 的语义
 * 是「不要动画」，与鸿蒙 `NavMotionGuard.reduceMotion` 同一降级口径。
 */
internal fun isReduceMotion(animatorDurationScale: Float): Boolean = animatorDurationScale == 0f

/**
 * 读系统动画缩放（`Settings.Global.ANIMATOR_DURATION_SCALE`，默认 1）。
 *
 * `internal` 而非 `private`：壳层 `FtApp` 的 Tab 交叉淡入共用同一减动效判据
 * （减动效时直接落位），不另写一份读法免得口径漂移。
 */
@Composable
internal fun rememberReduceMotion(): Boolean {
    val context = LocalContext.current
    return remember(context) {
        val scale = runCatching {
            Settings.Global.getFloat(
                context.contentResolver,
                Settings.Global.ANIMATOR_DURATION_SCALE,
                1f,
            )
        }.getOrDefault(1f)
        isReduceMotion(scale)
    }
}

/**
 * 路由 id → 图标资源。
 *
 * 五枚 VectorDrawable 的 pathData 与鸿蒙 `entry/src/main/resources/rawfile/pencil-tab-*.svg`
 * 逐字同源：双端底栏图标必须是同一枚图形，否则双端对等比不出结论。
 * 未知 id 退回首页图标（`FtRoutes.tabs` 只有这四项，这里是防御性兜底）。
 */
private fun tabIconRes(routeId: String): Int = when (routeId) {
    "plan" -> R.drawable.ic_tab_plan
    "review" -> R.drawable.ic_tab_review
    "profile" -> R.drawable.ic_tab_profile
    else -> R.drawable.ic_tab_home
}
