package com.fittracker.app.nav

import androidx.activity.compose.LocalActivity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.navArgument
import androidx.navigation.navDeepLink
import androidx.navigationevent.NavigationEventDispatcherOwner
import androidx.navigationevent.compose.LocalNavigationEventDispatcherOwner
import com.fittracker.app.ui.screens.FtScreen
import com.fittracker.app.ui.screens.legal.LegalDocScreen
import com.fittracker.app.ui.screens.plangroup.PlanGroupScreen

/**
 * 导航宿主：原型 15 路由 + 原型外 4 条（splash / legal / trainingPreferences / profileEdit）。
 *
 * 注册来源是 [FtRoutes.navigable]；`legal` 因带 `kind` 查询参数单独注册（对齐鸿蒙
 * `LegalDocParams` 的缺失回退语义）。其余路由与原型 `fittracker-webapp.html` 的
 * ROUTE_ORDER 逐项对应（保真断言见 `FtRoutesTest`）。
 *
 * 每条路由同时注册 `fittracker://<routeId>` 深链接，用于外部直达与验收脚本：
 * `adb shell am start -a android.intent.action.VIEW -d "fittracker://home"`
 */
@Composable
fun FtNavHost(
    navController: NavHostController,
    onOpenPreview: () -> Unit = {},
    onStartWorkout: () -> Unit = {},
    // 系统减动效（壳层 FtApp 读 rememberReduceMotion 后传入）：tab↔tab 交叉淡入
    // 在减动效下直接落位。其余转场不读它——推进动画的减动效不在本轮范围。
    reduceMotion: Boolean = false,
    modifier: Modifier = Modifier,
) {
    // 修复（真机启动崩溃 "No NavigationEventDispatcher was provided via LocalNavigationEventDispatcherOwner"）：
    // AppCompat 宿主下 ViewTree 的 owner 不被 navigation-compose 的桥发现 → 显式把 Activity
    // （ComponentActivity 实现 NavigationEventDispatcherOwner）provide 给局部变量；幂等（就近覆盖）。
    val dispatcherOwner = LocalActivity.current as NavigationEventDispatcherOwner

    // 训练预览收敛点：`workout` 不再是主流程要推入的帧，而是壳层之上的一层覆盖
    // （对齐鸿蒙 `PencilAppShell` 的 `showPreview`）。各屏与 planGroup 的转发都走这里，
    // 免得每个调用点自己判断。`workout` 路由本身保留给深链 `fittracker://workout`。
    val navigate: (String) -> Unit = { target ->
        if (target == "workout") {
            onOpenPreview()
        } else if (target == "start-workout") {
            // 首页「开始训练」不再直进 active：先过体重记录 gate，确认后才开预览
            // （对齐鸿蒙 HomeContent.startWorkout → PencilAppShell.showWeightGate）。
            onStartWorkout()
        } else {
            navController.navigate(target) {
                // 从 splash 出发的跳转 = `replaceUrl` 语义（对齐鸿蒙 PencilSplashPage）：
                // 分流后 splash 出栈，返回键不会回到启动画面。
                if (navController.currentDestination?.route == "splash") {
                    popUpTo("splash") { inclusive = true }
                }
            }
        }
    }

    CompositionLocalProvider(LocalNavigationEventDispatcherOwner provides dispatcherOwner) {
    NavHost(
        navController = navController,
        startDestination = FtRoutes.START,
        modifier = modifier,
        // 转场：方向由 [FtNavTransitions.navDir] 判定——forward 推入 / back 镜像 /
        // instant 无层级。导航库对所有跳转默认套 fadeIn/fadeOut(tween(700))，必须
        // 显式覆盖。instant 再分一层：tab↔tab 走 FlClash 口径 220ms easeInOut 纯
        // 交叉淡入（新旧页同时淡入淡出、无位移缩放；底栏是壳层浮层不参与，不重影；
        // 减动效直接落位），其余 instant（splash/login 分流等）仍静止。pop 同口径：
        // 返回键 tab→tab 同样交叉淡入，子页→父页仍是 back 镜像。
        // initialState 是退出屏、targetState 是进入屏（push/pop 皆然）。
        enterTransition = {
            FtNavTransitions.enter(initialState.ftRouteId(), targetState.ftRouteId(), reduceMotion)
        },
        exitTransition = {
            FtNavTransitions.exit(initialState.ftRouteId(), targetState.ftRouteId(), reduceMotion)
        },
        popEnterTransition = {
            FtNavTransitions.enter(initialState.ftRouteId(), targetState.ftRouteId(), reduceMotion)
        },
        popExitTransition = {
            FtNavTransitions.exit(initialState.ftRouteId(), targetState.ftRouteId(), reduceMotion)
        },
    ) {
        FtRoutes.navigable.filter { it.id != "legal" && it.id != "planGroup" }.forEach { route ->
            composable(
                route = route.id,
                deepLinks = listOf(navDeepLink { uriPattern = "${FtRoutes.DEEP_LINK_SCHEME}://${route.id}" }),
            ) {
                FtScreen(
                    route = route,
                    onNavigate = navigate,
                    onBack = { navController.ftBack(route.id) },
                )
            }
        }

        // legal 特判：带 `kind` 查询参数（对齐鸿蒙 `LegalDocPage` 的 `LegalDocParams`——
        // 缺失/非法回退 "privacy"）。其余路由无需参数，保持循环注册。
        composable(
            route = "legal?kind={kind}",
            arguments = listOf(navArgument("kind") { defaultValue = "privacy" }),
            deepLinks = listOf(
                navDeepLink { uriPattern = "${FtRoutes.DEEP_LINK_SCHEME}://legal" },
                navDeepLink { uriPattern = "${FtRoutes.DEEP_LINK_SCHEME}://legal?kind={kind}" },
            ),
        ) { backStackEntry ->
            LegalDocScreen(
                kind = backStackEntry.arguments?.getString("kind") ?: "privacy",
                onBack = { navController.ftBack("legal") },
            )
        }

        // planGroup 特判：带 `planId` 查询参数（缺失回退空串 → 屏内渲染「未找到计划」空态）。
        // 列表页经 `onNavigate("planGroup?planId=preset_ppl")` 传入（对齐鸿蒙
        // `PlansContent.ets:317-321` 的 `pushUrl(params:{planId})`）；深链亦可直达。
        composable(
            route = "planGroup?planId={planId}",
            arguments = listOf(navArgument("planId") { defaultValue = "" }),
            deepLinks = listOf(
                navDeepLink { uriPattern = "${FtRoutes.DEEP_LINK_SCHEME}://planGroup" },
                navDeepLink { uriPattern = "${FtRoutes.DEEP_LINK_SCHEME}://planGroup?planId={planId}" },
            ),
        ) { backStackEntry ->
            PlanGroupScreen(
                planId = backStackEntry.arguments?.getString("planId") ?: "",
                onBack = { navController.ftBack("planGroup") },
            )
        }
    }
    }
}

/**
 * 返回上一屏：优先出栈（与系统返回键行为一致）；栈内无可退（深链直达 / 唯一屏）时
 * 按 `PARENT` 表回退父屏（无父则 `home`），避免直接退出 App。
 */
fun NavHostController.ftBack(currentRouteId: String) {
    if (!popBackStack()) {
        navigate(FtNavTransitions.backTarget(currentRouteId))
    }
}

/**
 * Tab 间切换：单例栈 + 状态保留，回退不产生 Tab 堆叠。
 */
fun NavHostController.navigateToTab(routeId: String) {
    navigate(routeId) {
        // Tab 保栈锚：弹到主壳首屏 `home` 之上全清（单例栈 + 状态保留）。
        // 启动链改由 splash 分流后 startDestination（splash）会被清出栈，原
        // `popUpTo(graph.startDestinationId)` 对已不在栈的目标是空操作（tab 会堆叠），
        // 故锚显式改为主壳常驻首屏 `home`（未及进入主壳时同样为空操作）。
        popUpTo("home") { saveState = true }
        launchSingleTop = true
        restoreState = true
    }
    // restoreState 恢复保存态时会把该 tab 之前压在它上面的**整串嵌套帧**一并恢复
    // （探针实测：plan 保存 [plan, complete, review]，切回时栈顶成 review——用户报的
    // 「点计划跳到回顾」即此）。恢复后收敛到 tab 根：弹出目标 tab 之上的嵌套帧，
    // 保其 ViewModelStore 与 saveState 语义不变（NavigateToTabStackTest 守护）。
    popBackStack(routeId, inclusive = false)
}
