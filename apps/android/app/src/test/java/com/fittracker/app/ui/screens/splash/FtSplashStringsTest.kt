package com.fittracker.app.ui.screens.splash

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.fittracker.app.R
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * 启动域文案资源的**逐字真源**断言。
 *
 * 2026-12-29 启动页 A「极简环标」改为品名锁版：「菲特」为主名、
 * 「FITTRACKER」为辅名，双 locale 同值（品牌锁版，不随语言变化），
 * 故 zh / en 两侧断言同值。无标语、副标语与页脚文案。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "zh-rCN")
class FtSplashStringsTest {

    private val context: Context get() = ApplicationProvider.getApplicationContext()

    @Test
    fun `启动域品名锁版逐字（zh 默认区域）`() {
        assertEquals("菲特", context.getString(R.string.splash_brand))
        assertEquals("FITTRACKER", context.getString(R.string.splash_brand_aux))
    }

    /** English 资源生效（方法级区域限定符覆盖类级 `zh-rCN`）——品名锁版 zh/en 同值。 */
    @Test
    @Config(sdk = [34], qualifiers = "en-rUS")
    fun `英文资源在 en 区域生效`() {
        assertEquals("菲特", context.getString(R.string.splash_brand))
        assertEquals("FITTRACKER", context.getString(R.string.splash_brand_aux))
    }
}
