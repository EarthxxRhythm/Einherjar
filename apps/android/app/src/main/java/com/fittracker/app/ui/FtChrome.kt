package com.fittracker.app.ui

import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.unit.dp
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/**
 * Tab 一级路由的 chrome 收起状态。
 *
 * 内容屏（当前是回顾页）按滚动方向写入，壳层 [com.fittracker.app.ui.components.FtBottomTabBar]
 * 与屏内头部共同消费：`collapsed = true` 表示「向下浏览中」——底栏滑出、头部高度收缩并淡出。
 *
 * 用 CompositionLocal 传递而非逐层参数：`FtApp → FtNavHost → FtScreen → 屏` 链路很长，
 * 且只有个别屏写、只有壳与自身读。状态对象本身恒定（只改字段），故 `compositionLocalOf`
 * 的默认值不会在每个读取点新建实例。
 */
class FtChromeState {

    /** true = chrome 收起（浏览态）；false = 常驻（默认，含回顶）。 */
    var collapsed: Boolean by mutableStateOf(false)

    /** 幂等写入，避免无变化时触发无谓重组。 */
    fun updateCollapsed(value: Boolean) {
        if (collapsed != value) {
            collapsed = value
        }
    }
}

val LocalFtChrome = compositionLocalOf { FtChromeState() }

/**
 * 底部胶囊「dock」给滚动内容让出的高度（含系统手势区 + 8dp 呼吸）。
 *
 * 为什么要它：v5 起底栏是**浮层**（`FtApp` 不再用 Scaffold 的 bottomBar 占据布局），
 * 内容可以从胶囊下方、两侧穿过去；但**可滚动内容的末尾**必须补出这段高度，
 * 否则最后一张卡片会被胶囊压住。固定布局（如计划页）则把它加进底内边距，保证内容在胶囊之上。
 *
 * 取值 = 胶囊总高（79）+ 系统导航区 + 8。非 Tab 屏没有胶囊，读到它也不用（0 也无害）。
 */
val LocalDockInset = compositionLocalOf { 0.dp }
