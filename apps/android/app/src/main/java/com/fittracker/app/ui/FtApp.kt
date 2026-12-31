package com.fittracker.app.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.activity.compose.LocalActivity
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigationevent.NavigationEventDispatcher
import androidx.navigationevent.NavigationEventDispatcherOwner
import androidx.navigationevent.NavigationEventHandler
import androidx.navigationevent.NavigationEventInfo
import com.fittracker.app.nav.FtNavHost
import com.fittracker.app.nav.FtNavTransitions
import com.fittracker.app.nav.FtRoutes
import com.fittracker.app.nav.navigateToTab
import com.fittracker.app.data.persist.JsonStore
import com.fittracker.app.data.persist.appDataStore
import com.fittracker.app.data.service.SettingsService
import com.fittracker.app.data.service.WorkoutDraftService
import com.fittracker.app.ui.components.FtBottomTabBar
import com.fittracker.app.ui.components.rememberReduceMotion
import com.fittracker.app.ui.components.FtTelemetryNotice
import com.fittracker.app.ui.components.ResumeDraftSummary
import com.fittracker.app.ui.components.ResumeWorkoutBar
import com.fittracker.app.ui.components.WeightGateDialog
import com.fittracker.app.ui.screens.workout.WorkoutPreviewScreen
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtMotion
import com.fittracker.app.ui.theme.FtTheme
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// Tab 内容切换动效不在本文件定义：FlClash 口径 220ms easeInOut 纯交叉淡入的
// token 在 FtMotion（DURATION_TAB_CROSSFADE / EASE_TAB_CROSSFADE），动画本体在
// FtNavTransitions.enter/exit(from, to, reduceMotion)。壳层只负责读减动效与
// 交叉期触摸阻断（见 FtApp 内 tabCrossfadeActive）。

/**
 * 应用外壳。
 *
 * 底部 Tab 栏**仅在 Tab 一级路由上出现**——与原型一致：`fittracker-welcome-home.html`
 * 里 `.appshell`（含 `.tabbar`）只包住 home/plan/workout/review/profile 五个 pane，
 * 而 login / active / settings 等屏是独立整屏，不带 Tab 栏。
 */
@Composable
fun FtApp() {
    FtTheme {
        val navController = rememberNavController()
        val backStackEntry by navController.currentBackStackEntryAsState()
        val currentId = backStackEntry?.destination?.route ?: FtRoutes.START
        // 底栏按**帧**判定，而非按路由的 Tab 属性：
        // `workout` 在 ROUTES 里确实是 Tab 一级入口（tabbar 中央胶囊就是它），
        // 但它加载的 `fittracker-training-preview.html` 是整屏帧
        // （`.pv-frame { position:absolute; inset:0 }`，文件内**没有** `.tabbar`），
        // 故该屏不渲染底栏——否则内容区矮一个底栏高，与原型参照帧对不齐。
        val onTab = FtRoutes.tabs.any { it.id == currentId } && currentId != "workout"

        // ── chrome 收起状态（内容屏写、壳层读） ─────────────────────────────
        // 回顾页向下滚动时置 true：底栏滑出、屏内头部收缩。离开任何 Tab 帧时强制复位，
        // 避免「在回顾页收起后进入设置/登录，底栏状态仍残留」。
        val chrome = remember { FtChromeState() }

        // ── 训练预览覆盖层（对齐鸿蒙：中央 Tab 只叠一层，不切帧） ───────────────
        // 鸿蒙 `PencilAppShell` 里 `showPreview` 只是 `Stack` 上的一个条件分支：底栏不动、
        // 当前 Tab 不变、不产生返回栈。这里用同样的模型，`workout` 路由仅保留给深链。
        var showPreview by remember { mutableStateOf(false) }
    // 首页「开始训练」前置的体重记录弹窗（居中，缩放 + 弹簧进场）。
    // 与 showPreview 同为壳层状态：底栏中央训练键也要走同一个 gate。
    var showWeightGate by remember { mutableStateOf(false) }

        // ── 训练进行中悬浮条（草稿 → 底栏上沿常驻入口） ─────────────────────
        // 每次路由变化（含从训练页返回）重读一次草稿：训练中记录组不推进这里，
        // 因为悬浮条只在训练页之外显示；回到主壳时 currentId 必变，够用。
        val appContext = LocalContext.current
        val draftStore = remember { JsonStore(appContext.appDataStore) }
        // ── 隐私条款变更的一次性提示（「匿名使用数据」新增条款的应用内告知） ────
        // 政策写明「条款变更会在应用内告知」，所以这是一条**必须兑现**的承诺，不是装饰。
        // 只出现一次：键带内容版本号（`SettingsService.isPrivacyNoticePending`）。
        val noticeStore = remember { JsonStore(appContext.appDataStore) }
        val noticeScope = rememberCoroutineScope()
        var privacyNoticePending by remember { mutableStateOf(false) }
        // 进程内只问一次：`aboutToAppear` 等价的重复组合不应重读、重弹（读失败按未看过时更明显）。
        var noticeDecided by remember { mutableStateOf(false) }
        LaunchedEffect(Unit) {
            if (!noticeDecided) {
                noticeDecided = true
                privacyNoticePending = SettingsService.isPrivacyNoticePending(noticeStore)
            }
        }

        var resumeDraft by remember { mutableStateOf<ResumeDraftSummary?>(null) }

        // ── Tab 切换交叉淡入（FlClash 口径）的壳层职责 ──────────────────────
        // 动画本体在 FtNavTransitions：tab↔tab 220ms easeInOut 纯透明度交叉，
        // NavHost 转场期同时组合新旧两页（旧的 contentSettle「瞬时换屏 + 新页
        // 160ms 侧偏 8dp/微缩 .99/压暗 .88 回弹」已移除，无滑动无缩放）。
        // 壳层只做两件事：
        // 1) 读系统减动效传给 FtNavHost——减动效时交叉淡入直接落位（None）；
        // 2) 交叉期触摸阻断（下方 tabCrossfadeActive 阻断层）：旧页淡出期间
        //    不可交互；新页同在阻断层下，一并等 220ms。底栏在阻断层之上，
        //    快速连点 / 中途反向照常提交，由 NavHost Transition 从当前不透明度
        //    重新定向，不 snap 回起点。
        val reduceMotion = rememberReduceMotion()
        var previousTabId by remember { mutableStateOf<String?>(null) }
        var tabCrossfadeActive by remember { mutableStateOf(false) }
        var tabCrossfadeJob by remember { mutableStateOf<Job?>(null) }
        val tabScope = rememberCoroutineScope()

        LaunchedEffect(currentId) {
            // chrome 复位与 Tab 动效共用一次订阅：**任何**帧切换都复位。
            //
            // 旧实现只在「离开 Tab 帧」时复位，漏掉了 Tab↔Tab：在回顾页下滑收起后
            // 切到 home / plan，底栏继续保持收起；而 `<review>` 的 `rememberScrollState`
            // 会把中途位置一起恢复，切回来时头部与底栏双双隐藏，且没有滚动事件能把
            // 它复位（见 ReviewScreen 的 `observeChromeOnScroll`）。用户看到的就是
            // 「回顾页没回顶就切回来，上下直接没了」。
            chrome.updateCollapsed(false)

            // 交叉期阻断的开关先于读盘判定：loadResumeDraft 是挂起 IO，
            // 若排在它后面，阻断层会迟到数帧，旧页在淡出初段仍可点。
            val from = previousTabId
            previousTabId = currentId
            if (!reduceMotion && FtNavTransitions.isTabCrossfade(from, currentId)) {
                tabCrossfadeActive = true
                // 快速连点/反向：取消上一段计时、从本次切换重新计 220ms，
                // 阻断层连续覆盖整段交叉，不在中途闪开。
                tabCrossfadeJob?.cancel()
                tabCrossfadeJob = tabScope.launch {
                    delay(FtMotion.DURATION_TAB_CROSSFADE.toLong())
                    tabCrossfadeActive = false
                }
            } else {
                tabCrossfadeJob?.cancel()
                tabCrossfadeActive = false
            }

            // 与 chrome 复位、Tab 动效共用一次订阅：不另起 LaunchedEffect，
            // 否则每次 Tab 切换会多一次协程与一次读盘。
            resumeDraft = loadResumeDraft(draftStore)
        }

        // 内容区尾部要让出的高度：胶囊总高 + 系统手势区 + 8 呼吸。
        // 逐屏取用（`LocalDockInset`）而不是在这里统一 padding——统一 padding 会把整页上推，
        // 那正是「内容到不了胶囊下方」的老毛病。
        val navBarInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
        // F1：dock 留白 = 距底 22 + 胶囊 60 + 14 呼吸 = 96（再叠系统手势区）。
        val dockInset = BOTTOM_BAR_STACK_HEIGHT_DP.dp + 14.dp + navBarInset
        CompositionLocalProvider(LocalFtChrome provides chrome, LocalDockInset provides dockInset) {
            // 覆盖层必须在 Scaffold **外面**：Scaffold 的 content 受 `.padding(inner)` 约束，
            // 训练预览要像鸿蒙 `PencilAppShell` 那样整屏盖住底栏，只能挂在它之上。
            Box(modifier = Modifier.fillMaxSize()) {
                Scaffold(
                    containerColor = FtColor.bg,
                    // 关键：原型画布是**不含系统栏**的 390×844 整屏。
                    // Scaffold 默认会按 systemBars 内缩内容区，导致 FtCanvas 的可用高变小、
                    // fitScale 被算小（实测有效缩放 0.855 vs 原型 0.90698，且整体下移一个状态栏）。
                    // 故显式清零 insets，让内容真正 edge-to-edge。
                    contentWindowInsets = WindowInsets(0),
                    // 底栏不再是 bottomBar：那会让 Scaffold 把内容区整体缩短（真机实测 89dp 死区，
                    // 内容根本到不了胶囊下方）。现在它是浮层，内容 edge-to-edge 穿到屏幕底，
                    // 由各屏自己用 `LocalDockInset` 给可滚动内容补尾部留白。
                ) { inner ->
                    FtNavHost(
                        navController = navController,
                        onOpenPreview = { showPreview = true },
                        onStartWorkout = {
                            // 兜底：即便首页 CTA 的文案还停在「开始训练」（ViewModel 只在
                            // 冷启动读过一次草稿），只要草稿在就直达训练页——绝不能让预览页
                            // 用今日计划把它覆盖掉（那会丢进度、换错动作）。
                            if (resumeDraft != null) {
                                navController.navigate("active")
                            } else {
                                showWeightGate = true
                            }
                        },
                        // Tab 交叉淡入只作用于内容区两页（NavHost 转场），底栏浮层
                        // 不参与；减动效在此传入，交叉淡入直接落位。
                        reduceMotion = reduceMotion,
                        modifier = Modifier.padding(inner),
                    )
                }

                // ── Tab 交叉淡入触摸阻断 ────────────────────────────────────
                // 覆盖内容区、位于底栏/scrim 之下：交叉 220ms 内吞掉内容区全部
                // 指针，旧页（及尚未落位的新页）不可交互；底栏在上层不受影响，
                // 快速连点/反向仍可提交。无 semantics 节点，不进无障碍树。
                if (tabCrossfadeActive) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .pointerInput(Unit) {
                                awaitPointerEventScope {
                                    while (true) {
                                        awaitPointerEvent(PointerEventPass.Initial)
                                            .changes.forEach { it.consume() }
                                    }
                                }
                            },
                    )
                }

                // ── 底栏 scrim（2026-12-27 可见性反馈） ─────────────────────────
                // 回顾页卡面/热力格滚过胶囊下方时边界糊：内容进入底栏区先被页面底色渐变压暗，
                // 胶囊（已提不透明度 0.82）再浮在其上。与鸿蒙 PencilAppShell 同几何同色阶：
                // 高 132、透明 → 页色 45%（55% 处）→ 页色 88%（底）。纯装饰，不拦截触摸；
                // 与底栏同显隐（收起/体重 gate 时一起淡出）。
                AnimatedVisibility(
                    visible = onTab && !chrome.collapsed && !showWeightGate,
                    enter = fadeIn(tween(FtMotion.DURATION_CHROME)),
                    exit = fadeOut(tween(FtMotion.DURATION_COLOR_FAST)),
                    modifier = Modifier.align(Alignment.BottomCenter),
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(132.dp)
                            .background(
                                Brush.verticalGradient(
                                    0f to Color.Transparent,
                                    0.55f to FtColor.bg.copy(alpha = 0.45f),
                                    1f to FtColor.bg.copy(alpha = 0.88f),
                                ),
                            ),
                    )
                }

                // ── 底部胶囊（浮层） ────────────────────────────────────────────
                // 盖在内容之上，内容从它两侧/上方穿过去。收起时整条滑出屏幕 + 淡出。
                AnimatedVisibility(
                    visible = onTab && !chrome.collapsed && !showWeightGate,
                    enter = slideInVertically(
                        animationSpec = tween(FtMotion.DURATION_CHROME, easing = FtMotion.EASE_PANEL),
                        initialOffsetY = { it },
                    ) + fadeIn(tween(FtMotion.DURATION_CHROME)),
                    exit = slideOutVertically(
                        animationSpec = tween(FtMotion.DURATION_CHROME, easing = FtMotion.EASE_PANEL),
                        targetOffsetY = { it },
                    ) + fadeOut(tween(FtMotion.DURATION_COLOR_FAST)),
                    modifier = Modifier.align(Alignment.BottomCenter),
                ) {
                    FtBottomTabBar(
                        currentRouteId = currentId,
                        // 四个目的地：走 `navigateToTab` 保留每个 Tab 的栈。
                        onSelect = { id -> navController.navigateToTab(id) },
                        // 训练键：动作入口，不是第 5 个 Tab——与鸿蒙 `PencilAppShell` 对齐，
                        // 它不开新帧，只覆盖预览层。
                        onWorkout = { showWeightGate = true },
                    )
                }

                // ── 训练进行中悬浮条（贴底栏上沿，跨 Tab 常驻） ────────────────────
                // 与鸿蒙 PencilAppShell.resumeWorkoutBar 同构。预览/体重 gate 打开时隐藏：
                // 那两层是覆盖式流程，悬浮条压在上面会遮住它们的底部按钮。
                val draftBar = resumeDraft
                AnimatedVisibility(
                    visible = draftBar != null && onTab && !chrome.collapsed && !showWeightGate && !showPreview,
                    // 出现：自下方上浮 + 缩放回弹 + 淡入。从训练页收起回来时胶囊「长」出来，
                    // 接住上一个动作的注意力，而不是硬切上来。
                    enter = slideInVertically(
                        animationSpec = tween(FtMotion.DURATION_ENTER, easing = FtMotion.EASE_ENTER),
                        initialOffsetY = { it / 2 },
                    ) + fadeIn(tween(FtMotion.DURATION_ENTER)) + scaleIn(
                        animationSpec = tween(FtMotion.DURATION_ENTER, easing = FtMotion.EASE_ENTER),
                        initialScale = RESUME_BAR_ENTER_SCALE,
                        transformOrigin = RESUME_BAR_TRANSFORM_ORIGIN,
                    ),
                    // 消失：比进场快（160ms）。草稿被清空是「状态没了」，不该慢吞吞。
                    exit = slideOutVertically(
                        animationSpec = tween(FtMotion.DURATION_COLOR_FAST, easing = FtMotion.EASE_MOTION),
                        targetOffsetY = { it / 2 },
                    ) + fadeOut(tween(FtMotion.DURATION_COLOR_FAST)),
                    // 只保留 align：**不能把内边距放在这一层**——AnimatedVisibility 不可见时
                    // 内容为空，但 modifier 的内边距仍占位，会留下一个约 130dp 高的透明节点
                    // 压在底栏上，把四个 Tab 的点击全部吞掉（真机实测：所有 Tab 无响应）。
                    modifier = Modifier.align(Alignment.BottomCenter),
                ) {
                    if (draftBar != null) {
                        ResumeWorkoutBar(
                            summary = draftBar,
                            onClick = { navController.navigate("active") },
                            // 避开系统栏 + 底栏：这层 padding 只在内容真正渲染时才存在
                            modifier = Modifier
                                .navigationBarsPadding()
                                .padding(bottom = BOTTOM_BAR_STACK_HEIGHT_DP.dp + 10.dp),
                        )
                    }
                }

                // ── 体重记录 gate（居中弹窗，遮罩淡入 + 卡片弹簧缩放） ──────────────
                // 压在预览覆盖层之下：确认后 showWeightGate=false → showPreview=true。
                if (showWeightGate) {
                    WeightGateDialog(
                        onCancel = { showWeightGate = false },
                        onConfirmed = {
                            showWeightGate = false
                            showPreview = true
                        },
                    )
                }

                // 条款告知浮条：贴在底栏上方，可关闭、不阻断（不是模态，底下的 Tab 照常可用）。
                if (privacyNoticePending) {
                    FtTelemetryNotice(
                        onDismiss = {
                            privacyNoticePending = false
                            noticeScope.launch { SettingsService.markPrivacyNoticeShown(noticeStore) }
                        },
                        modifier = Modifier
                            .align(Alignment.BottomCenter)
                            .padding(horizontal = 16.dp)
                            .padding(bottom = BOTTOM_BAR_STACK_HEIGHT_DP.dp + 10.dp),
                    )
                }

                // ── 训练预览覆盖层（对齐鸿蒙 PencilAppShell.ets:208-241） ────────────
                // 遮罩只淡入淡出，面板额外从 0.92 缩放落位、锚点底边中点——两者分开驱动，
                // 合并成一个 AnimatedVisibility 会让遮罩跟着缩。
                AnimatedVisibility(
                    visible = showPreview,
                    enter = fadeIn(tween(FtMotion.DURATION_COLOR_FAST)),
                    exit = fadeOut(tween(FtMotion.DURATION_COLOR_FAST)),
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(Color.Black.copy(alpha = PREVIEW_SCRIM_ALPHA)),
                    )
                }
                AnimatedVisibility(
                    visible = showPreview,
                    enter = fadeIn(tween(FtMotion.DURATION_MODAL, easing = FtMotion.EASE_PANEL)) +
                        scaleIn(
                            animationSpec = tween(FtMotion.DURATION_MODAL, easing = FtMotion.EASE_PANEL),
                            initialScale = PREVIEW_ENTER_SCALE,
                            transformOrigin = PREVIEW_TRANSFORM_ORIGIN,
                        ),
                    exit = fadeOut(tween(FtMotion.DURATION_MODAL, easing = FtMotion.EASE_PANEL)) +
                        scaleOut(
                            animationSpec = tween(FtMotion.DURATION_MODAL, easing = FtMotion.EASE_PANEL),
                            targetScale = PREVIEW_ENTER_SCALE,
                            transformOrigin = PREVIEW_TRANSFORM_ORIGIN,
                        ),
                ) {
                    WorkoutPreviewScreen(
                        onNavigate = { target ->
                            // 先关覆盖层再跳转（同鸿蒙 PencilPreviewPage 的 requestClose → pushUrl）：
                            // 覆盖层压在 Scaffold 之上，不关会盖住训练执行页直到退出动画结束。
                            showPreview = false
                            navController.navigate(target)
                        },
                        onBack = { showPreview = false },
                        modifier = Modifier.fillMaxSize(),
                    )
                }

                // 返回键优先级：覆盖层打开时，返回只关覆盖层，**不能**让底下的 NavHost 回退。
                //
                // 实测结论（navigationevent 1.1.2 反编译）：`NavigationEventProcessor` 把
                // handler 分成两档 —— `PRIORITY_OVERLAY(0)` 先于 `PRIORITY_DEFAULT(1)`；
                // 同档内后注册先执行。`NavHost` 注册的是默认档，而 compose 的
                // `NavigationBackHandler` **不暴露 priority 参数**，只能落在默认档，
                // 于是事件先被 NavHost 吃掉（真机表现：返回键把底层 Tab 从「计划」退回
                // 「首页」、预览不动；加日志后确认我们的回调一次都没触发）。
                // 故这里绕开 compose 封装，直接用核心库注册到 overlay 档。
                if (showPreview || showWeightGate) {
                    val dispatcherOwner = LocalActivity.current as NavigationEventDispatcherOwner
                    DisposableEffect(dispatcherOwner) {
                        val overlayBackHandler = object : NavigationEventHandler<NavigationEventInfo>(
                            NavigationEventInfo.None,
                            true,
                            false,
                        ) {
                            override fun onBackCompleted() {
                                // 体重 gate 叠在预览之上：返回键先关它
                                if (showWeightGate) showWeightGate = false else showPreview = false
                            }
                        }
                        overlayBackHandler.setInfo(
                            NavigationEventInfo.None,
                            listOf(NavigationEventInfo.None),
                            emptyList(),
                        )
                        dispatcherOwner.navigationEventDispatcher.addHandler(
                            overlayBackHandler,
                            NavigationEventDispatcher.PRIORITY_OVERLAY,
                        )
                        onDispose { overlayBackHandler.remove() }
                    }
                }
            }
        }
    }
}

/**
 * 底栏占高：胶囊/训练键 60 + 距底 22 = 82（F1；顶部 8 呼吸不计入贴底占高）。
 *
 * 它不再用于「给内容区让位」（v5 起底栏是浮层，内容穿到屏幕底），只用于两处：
 * 1. `LocalDockInset` 的基数——各屏可滚动内容按它补尾部留白；
 * 2. 训练进行中悬浮条的向上让位（`padding(bottom = 本值 + 10)`）。
 */
private const val BOTTOM_BAR_STACK_HEIGHT_DP = 82

/** 悬浮胶囊进场起点缩放（与鸿蒙 `TransitionEffect.scale(0.92)` 同值）。 */
private const val RESUME_BAR_ENTER_SCALE = 0.92f

/** 胶囊缩放锚点：底边中点——从底栏里「长」出来，不是从中心膨胀。 */
private val RESUME_BAR_TRANSFORM_ORIGIN = TransformOrigin(0.5f, 1f)

/**
 * 读取进行中训练的展示摘要；无草稿或无进度时返回 null。
 *
 * 判据经 `WorkoutDraftService.resumeSnapshot`（`hasWorkoutDraftProgress`，与 `ActiveScreen`
 * 恢复草稿同一份实现），不用 `completedSets > 0`：否则会出现「首页说有、点进去说没有」。
 */
internal suspend fun loadResumeDraft(store: JsonStore): ResumeDraftSummary? {
    val draft = WorkoutDraftService.resumeSnapshot(store) ?: return null
    // 当前动作 = 首个未录满的动作（全部录满时退到最后一个）——与 ActiveScreen 的选中口径
    // 同一判据，否则胶囊上的动作名会和点进去看到的那个对不上。
    val current = draft.exercises.firstOrNull { it.completedSets < it.targetSets }
        ?: draft.exercises.lastOrNull()
    return ResumeDraftSummary(
        completedSets = draft.completedSets,
        totalSets = draft.totalTargetSets,
        // 胶囊中栏时钟锚到这个时刻自己走（与 ActiveScreen 恢复分支同一字段）：
        // startedAt 是摘要里唯一的时间源，秒数由胶囊按 tick 现算，这里不再传快照。
        startedAt = draft.startedAt,
        exerciseName = current?.name ?: draft.currentExerciseName,
        exerciseCompletedSets = current?.completedSets ?: 0,
        exerciseTargetSets = current?.targetSets ?: 0,
    )
}

/** 鸿蒙 `.pv-backdrop { background: rgba(0,0,0,.6) }`。 */
private const val PREVIEW_SCRIM_ALPHA = 0.6f

/** 鸿蒙面板进场起点 `scale(.92)`。 */
private const val PREVIEW_ENTER_SCALE = 0.92f

/** 鸿蒙 `transform-origin: 50% 100%` —— 锚点底边中点。 */
private val PREVIEW_TRANSFORM_ORIGIN = TransformOrigin(0.5f, 1f)
