package com.fittracker.app.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.fittracker.app.R
import com.fittracker.app.ui.components.clickableNoRipple
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtShape

/**
 * 隐私条款变更的**一次性**提示条（浮在底栏上方，不阻断使用）。
 *
 * 为什么需要它：政策里写着「条款变更会在应用内告知」，而「匿名使用数据」正是新增条款；
 * 不做这条提示，那句承诺就没兑现。
 *
 * 约束（来自产品口径）：
 * - 文案只说「新增可选的匿名使用数据统计，默认关闭」，不展开、不诱导开启；
 * - 只出现一次（持久化键带内容版本号，见 `SettingsService.isPrivacyNoticePending`）；
 * - 可关闭、不阻断——它是一条浮条，不是模态，底下的 Tab 照常可用。
 */
@Composable
fun FtTelemetryNotice(onDismiss: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .background(FtColor.ink0.copy(alpha = 0.96f), RoundedCornerShape(16.dp))
            .border(1.dp, FtColor.line10, RoundedCornerShape(16.dp))
            .padding(start = 14.dp, end = 8.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(
            text = stringResource(R.string.privacy_notice_text),
            modifier = Modifier.weight(1f),
            color = FtColor.white62,
            fontSize = 12.sp,
            lineHeight = 17.sp,
        )
        Text(
            text = stringResource(R.string.privacy_notice_dismiss),
            modifier = Modifier
                .defaultMinSize(minHeight = 32.dp)
                .clickableNoRipple(onClick = onDismiss)
                .padding(horizontal = 10.dp, vertical = 6.dp),
            color = FtColor.accent,
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
        )
    }
}
