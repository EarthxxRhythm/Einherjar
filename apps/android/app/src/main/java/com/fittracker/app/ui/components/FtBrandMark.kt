package com.fittracker.app.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke

/**
 * 品牌标志（2026-10-09 按用户设计稿）：C 形圆环（开口朝上约 90°、圆头端点）+ 缺口中央实心圆点。
 *
 * 比例与启动图标（`ic_launcher_foreground.xml`）一致（基于 108 视口的同参数）：
 * 环外半径 ≈ 画布 48%（26/54）、环粗 ≈ 外径 14%（7.3）、点半径 ≈ 外径 20%（5.2）、
 * 点圆心距环心 ≈ 外径 45%（23.4）。默认品牌绿 #50ECA7。
 *
 * @param modifier 尺寸由调用方给定（正方形区域，绘制自适应短边）
 * @param ringProgress 环描绘进度 0..1（扫角 = 270° × 此值），默认 1 = 终帧静态环；
 *   启动页描绘动效传入，Welcome / Auth 等旧调用不传即原样
 * @param dotProgress 圆点点径比例，默认 1 = 终帧点径；0 = 不绘制，
 *   弹出过冲时可略大于 1（上限钳制 1.2）
 */
@Composable
fun FtBrandMark(
    modifier: Modifier = Modifier,
    color: Color = Color(0xFF50ECA7),
    ringProgress: Float = 1f,
    dotProgress: Float = 1f,
) {
    Canvas(modifier = modifier) {
        val k = size.minDimension / 108f // 与矢量资源同坐标系
        val cx = size.width / 2f
        val cy = size.height / 2f
        val outerR = 26f * k
        val strokeW = 7.3f * k
        val ringR = outerR - strokeW / 2f // 弧的中心线半径
        val dotR = 5.2f * k
        val dotC = 23.4f * k

        // 环：Compose 角度 0°=3 点钟、顺时针；缺口朝上 90° → 自 315°（右上）顺时针扫 270° 至 225°（左上）。
        // 描绘进度只缩短扫角（起点固定 315°）；进度 0 时不绘制，避免圆头端点留下孤点。
        val ring = ringProgress.coerceIn(0f, 1f)
        if (ring > 0f) {
            drawArc(
                color = color,
                startAngle = 315f,
                sweepAngle = 270f * ring,
                useCenter = false,
                topLeft = Offset(cx - ringR, cy - ringR),
                size = Size(ringR * 2f, ringR * 2f),
                style = Stroke(width = strokeW, cap = StrokeCap.Round),
            )
        }
        // 点：缺口中央（环心正上方 dotC 处）；点径比例 0 时不绘制，过冲上限钳制 1.2
        val dot = dotProgress.coerceIn(0f, 1.2f)
        if (dot > 0f) {
            drawCircle(color = color, radius = dotR * dot, center = Offset(cx, cy - dotC))
        }
    }
}
