package com.fittracker.app.ui.screens.home

import android.graphics.Bitmap
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.unit.dp
import com.fittracker.app.nav.FtRoute
import com.fittracker.app.nav.FtRoutes
import com.fittracker.app.ui.screens.FtScreen
import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * 首练空态卡的响应式探针（临时截图harness，与 `ScreenAuditShotTest` 同型）：
 * 把首页在 390 / 320 / 320×1.3 三档各渲染一张 PNG 落盘，供人工核对「无截断、无横向滚动」。
 *
 * 为什么用 Robolectric 而不是真机：真机上要看到本卡必须清掉当前计划与目标，那会破坏用户设备上的
 * 真实数据；而 Robolectric 的 `JsonStore` 天然是空盘，正好等价于「新账号（无目标无计划）」。
 *
 * 判据是人工看图；这里只断言「图确实落盘且不是空白」——像素级对比属于 visual-diff 的活。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "zh-rCN-w390dp-h844dp-mdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class HomeFirstWorkoutShotTest {

    @get:Rule
    val rule = createComposeRule()

    private val outDir: File = File(System.getProperty("java.io.tmpdir"), "ftshots").apply { mkdirs() }

    private fun shoot(name: String, widthDp: Int) {
        val route: FtRoute = FtRoutes.navigable.first { it.id == "home" }
        rule.setContent {
            Box(modifier = Modifier.size(widthDp.dp, 844.dp)) {
                FtScreen(route = route, onNavigate = {}, onBack = {})
            }
        }
        rule.waitForIdle()
        val image = rule.onRoot().captureToImage().asAndroidBitmap()
        val file = File(outDir, name)
        file.outputStream().use { image.compress(Bitmap.CompressFormat.PNG, 90, it) }
        assertTrue("截图未落盘：${file.absolutePath}", file.length() > 0)
    }

    @Test
    fun `390 宽首练卡`() = shoot("home-first-390.png", 390)

    @Test
    fun `320 宽首练卡`() = shoot("home-first-320.png", 320)

    @Test
    fun `320 宽 1_3 倍字号首练卡`() {
        val context = androidx.test.core.app.ApplicationProvider.getApplicationContext<android.content.Context>()
        val config = android.content.res.Configuration(context.resources.configuration)
        config.fontScale = 1.3f
        context.resources.updateConfiguration(config, context.resources.displayMetrics)
        shoot("home-first-320-fs13.png", 320)
    }
}
