package com.fittracker.app.ui.screens.splash

import android.provider.Settings
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.fittracker.app.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.withContext
import com.fittracker.app.data.auth.AuthService
import com.fittracker.app.data.persist.JsonStore
import com.fittracker.app.data.persist.appDataStore
import com.fittracker.app.data.service.AvatarImageService
import com.fittracker.app.data.sync.SyncOrchestrator
import com.fittracker.app.ui.components.FtBrandMark
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtType

/**
 * 启动页 A「极简环标」（2026-12-29 用户拍板；候选参数 390×844）。
 *
 * 版式：纯色底 `#0F0F0F`（设计系统 v2 页级 [FtColor.levelPage]），整体垂直居中后上移 7.5
 * （390×844 候选图环心 y=368；纯居中时品牌块高 201、环心 y=375.5，差 7.5）——
 * 环标外径 108 → 间隔 30 →「菲特」36 Bold / 行高 43 / `#F5F7FA`
 * → 间隔 7 →「FITTRACKER」11 Bold / 行高 13 / 字距 3.2 / `#6F7C87`。
 * 无标语、副标语、页脚、CTA、光晕与同心圆。
 *
 * 动效 2 级（750ms 封顶，时间线见 [FtSplashTimeline]）：环 0 → 270° 描绘约 550ms，
 * 圆点随后弹出（过冲落回），品名（主名 + 辅名）淡入，750ms 到终帧（与静态版逐值一致）。
 * 登录检查与动画并行，跳转取较晚者（最短展示约 750ms）；检查更慢时停终帧等待、不循环。
 * 减动效（系统动画缩放为 0）直接终帧且不强制等待，检查出结果即按原逻辑跳转。
 *
 * 环标外径算法：[FtBrandMark] 以 108 视口绘制，环外半径 26、环外径仅 52
 * （画布 108 时外径 52）。故布局占位保持 108×108，绘制层以
 * `graphicsLayer` 放大 `108 / 52 ≈ 2.0769` 倍（等效画布约 224.3），
 * 渲染环外径 = 52 × 108 / 52 = 108，环心与占位盒中心重合；
 * 缺口圆点随之同比放大（点径 21.6、点心距环心 48.6，与候选图比例一致），
 * 点顶高出环外缘约 5.4，属标志本身形状，不计入占位。
 *
 * 启动分流：未登录 → login（强制登录门槛）；已登录 → home（主壳）。
 * 跳转采用 replace 语义（splash 出栈）——由 `FtNavHost` 对
 * 「从 splash 出发」的跳转统一清栈实现。
 */
@Composable
fun SplashScreen(
    onNavigate: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val store = remember { JsonStore(context.appDataStore) }

    // 减动效：系统动画缩放为 0 时直接终帧（与底栏 isReduceMotion 同口径）
    val reduceMotion = remember(context) {
        val scale = runCatching {
            Settings.Global.getFloat(
                context.contentResolver,
                Settings.Global.ANIMATOR_DURATION_SCALE,
                1f,
            )
        }.getOrDefault(1f)
        FtSplashTimeline.isReduceMotion(scale)
    }
    var elapsedMs by remember(reduceMotion) {
        mutableLongStateOf(if (reduceMotion) FtSplashTimeline.TOTAL_MS else 0L)
    }
    val frame = FtSplashTimeline.frameAt(elapsedMs, reduceMotion)

    // 启动分流（`StartupDecision.getInitialRoute`）：未登录 → login；已登录 → home。
    // 鸿蒙侧为 replaceUrl（替换当前页）；安卓侧由 FtNavHost 对 splash 出发的跳转清栈等效。
    LaunchedEffect(Unit) {
        // 登录检查与描绘动画并行启动，跳转取较晚者（门控见 FtSplashTimeline.shouldNavigate）：
        // 检查先完也要等满 750ms 最短展示；检查更慢则停在终帧等它，不循环重播。
        // 减动效时动画侧立即完成，不强制等待。
        val loginCheck = async { AuthService.isLoggedIn(store) }
        val animation = async {
            if (!reduceMotion) {
                var startFrameMs = -1L
                while (elapsedMs < FtSplashTimeline.TOTAL_MS) {
                    withFrameMillis { frameMs ->
                        if (startFrameMs < 0L) startFrameMs = frameMs
                        elapsedMs = (frameMs - startFrameMs)
                            .coerceIn(0L, FtSplashTimeline.TOTAL_MS)
                    }
                }
            }
        }
        val loggedIn: Boolean = loginCheck.await()
        animation.await()
        if (loggedIn) {
            // 冷启动已登录：后台静默同步（源 `requestBackgroundSync`——自动同步开启时生效，
            // 失败不抛出；隐私政策第五节「冷启动已登录」上行时机的实现点）
            SyncOrchestrator.requestBackgroundSync(
                store,
                SyncOrchestrator.forFilesDir(context.filesDir),
                AvatarImageService.resolveDir(context),
            )
        }
        // 导航必须在主线程：instrumented 环境下 Compose UI test 的
        // FrameDeferringContinuationInterceptor 会把 LaunchedEffect 的 resume 移到测试线程，
        // navigate 的 popUpTo(splash) 同步 pop → LifecycleRegistry.setCurrentState 崩
        // 「must be called on the main thread」（AppStartsSmokeTest 实测复现）。
        withContext(Dispatchers.Main) {
            onNavigate(if (loggedIn) "home" else "login")
        }
    }

    Column(
        modifier = modifier
            .fillMaxSize()
            .background(FtColor.levelPage)
            // 候选图（390×844）环心 y=368；品牌块高 108+30+43+7+13=201，
            // 纯垂直居中时环心 y=(844-201)/2+54=375.5，需整体上移 7.5。
            // 底部 padding 15 使居中区高减 15、中心上移 7.5（等效 offset -7.5），
            // 但不移背景（padding 在 background 之后，底色仍铺满全屏），
            // 也不改子项布局/触控语义；无交互元素，触控不受影响。
            .padding(bottom = 15.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        // 环标：占位 108×108，绘制放大 108/52 使环外径恰为 108（算法见类注释）
        FtBrandMark(
            modifier = Modifier
                .size(108.dp)
                .graphicsLayer {
                    scaleX = 108f / 52f
                    scaleY = 108f / 52f
                },
            ringProgress = frame.ringProgress,
            dotProgress = frame.dotScale,
        )

        Spacer(modifier = Modifier.height(30.dp))

        // 品名主名：36 Bold / 行高 43；与辅名共用淡入 alpha（终帧 1）
        Text(
            text = stringResource(R.string.splash_brand),
            style = FtType.ft(36f, 700, lineHeight = 43f),
            color = Color(0xFFF5F7FA),
            textAlign = TextAlign.Center,
            modifier = Modifier.graphicsLayer { alpha = frame.nameAlpha },
        )

        Spacer(modifier = Modifier.height(7.dp))

        // 品名辅名：11 Bold / 行高 13 / 字距 3.2。
        // letterSpacing 对行尾字符也生效，右移半个字距（1.6）使字形视觉居中。
        Text(
            text = stringResource(R.string.splash_brand_aux),
            style = FtType.ft(11f, 700, lineHeight = 13f).copy(letterSpacing = 3.2.sp),
            color = Color(0xFF6F7C87),
            textAlign = TextAlign.Center,
            modifier = Modifier
                .offset(x = 1.6.dp)
                .graphicsLayer { alpha = frame.nameAlpha },
        )
    }
}
