@file:OptIn(ExperimentalSharedTransitionApi::class)
package com.fittracker.app.ui.screens.library

import android.content.Context
import android.os.Build
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionLayout
import androidx.compose.animation.SharedTransitionScope
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.fittracker.app.R
import com.fittracker.app.data.service.ContentRepository
import com.fittracker.app.ui.components.FtBackButton
import com.fittracker.app.ui.components.clickableNoRipple
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtMotion
import com.fittracker.app.ui.theme.FtShape
import com.fittracker.app.ui.theme.FtType
import coil.ImageLoader
import coil.compose.SubcomposeAsyncImage
import coil.decode.GifDecoder
import coil.decode.ImageDecoderDecoder
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * 动作库屏（原型 `fittracker-exercise-library.html` 的 `screen-exercise-library` 帧，L554-628）。
 *
 * 画布 390×844 直绘（`.phone { width:390px; height:844px }` L123-126 + `.st-frame { inset:0 }` L142）。
 * **无底栏**（非 Tab 一级路由，见 [com.fittracker.app.nav.FtRoutes]）。
 *
 * 版式来源（原型 CSS 行号）：
 * `.st-top`/`.st-back`/`.st-title` L149-173 · `.st-scroll`/`.st-scroll-inner`/`.st-foot-note` L175-184 ·
 * `.lib-fav-filter` L187-206 · `.lib-search` L208-234 · `.cat-row`/`.cat-chip` L236-258 ·
 * `.eq-group`/`.eq-title` L260-269 · `.lib-grid`/`.lib-card` L272-291 · `.lib-media`/`.lib-fav` L293-333 ·
 * `.lib-body`/`.lib-card-name` L335-344 · `.lib-empty*` L346-352 ·
 * `.lib-sheet*` L354-469 · `.st-toast` L471-490。
 *
 * 态与交互（原型脚本 L694-898）：
 * 搜索/部位/肌群/收藏四路过滤实时重算（`render()` L732-765）；点卡片弹动作详情底部弹层
 * （`openDetail` L767-788）；心形切收藏时**不**触发卡片（`data-fav` 分支先行，L837-843）；
 * 主按钮点击后置灰 1600ms（L885-886）并弹浮层（L887）；返回键导航到 `profile`（`FT_APP.routes` L897）。
 *
 * 三处**以源码为准**的取舍：
 * 1. 原型弹层的入场位移动画（`transform: translateY(100%)→0`，L375-381）与遮罩淡入（L357-363）
 *    **未复刻**——与同仓 `ReviewScreen.GoalModal` 既有取舍一致（弹层直接出现）。
 * 2. 演示 GIF（`assets/exercise-gifs/<id>.gif`，L705）**已接入**（W2-2）：卡片（4/3）与详情弹层（16/9）
 *    命中素材时用 Coil 播放动图（见 [ExerciseGif]）；未命中 / 加载失败一律回落**同尺寸占位块**
 *    （媒体的 `aspect-ratio` 盒 + 原型自带的居中线稿图标，见 [MediaPlaceholder]），不动布局。
 * 3. 主按钮的 `:active { scale(.985) }`（L468）未复刻（同仓仅 `CompleteScreen` 的 CTA 做了按压缩放）。
 */
@OptIn(ExperimentalSharedTransitionApi::class)
@Composable
fun LibraryScreen(
    onNavigate: (String) -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var part by remember { mutableStateOf(FtLibraryModel.ALL_PARTS) }
    var partExpanded by remember { mutableStateOf(false) }
    val partListState = rememberLazyListState()
    val scope = rememberCoroutineScope()
    var muscle by remember { mutableStateOf(FtLibraryModel.ALL_MUSCLES) }
    var query by remember { mutableStateOf("") }
    var favOnly by remember { mutableStateOf(false) }
    // 状态持有者显式留名：供下方 remember 的稳定回调捕获（捕获 by 委托的局部 var 不可靠），
    // 使 onToggleFav / onOpenExercise 跨重组同实例，卡片才有机会跳过重组。
    val favoritesState = remember { mutableStateOf(emptySet<String>()) }
    var favorites by favoritesState
    val detailState = remember { mutableStateOf<FtLibraryExercise?>(null) }
    var detail by detailState
    // 面板是否处于「展开」态：关闭时先置 false 让共享元素反向缩回，
    // 待转场结束再清空 detail 把面板移出组件树（KDoc 要求 caller 自行移除 exiting 元素）。
    val detailVisibleState = remember { mutableStateOf(false) }
    var detailVisible by detailVisibleState
    var addedToPlan by remember { mutableStateOf(false) }
    var toast by remember { mutableStateOf<String?>(null) }

    // Wave 4 资料域接线：动作库接 [ContentRepository]（assets 真实 50 动作）。
    // 动作 GIF 经 [FtLibraryModel.gifAssetFor] 反查（命中即播放），未命中素材回落同尺寸占位块
    // （见本文件头取舍 2）。
    //
    // 首帧不使用原型样例 [FtLibraryModel.EXERCISES]——重新进入本屏会重建组件，
    // `remember` 状态复位后先渲染样例、再由 LaunchedEffect 翻成真数据，表现为「闪一下别的数据」。
    // 改为：初值直接**同步**取已装载的内容库（`ContentRepository` 的读取 API 同步，
    // 且 `MainActivity` 启动时已 `ensureLoaded` 预热）——已装载时首帧即真数据，零翻转；
    // 未装载时为**空态**（而非样例假数据），待 `LaunchedEffect` 装载后替换。
    val context = LocalContext.current
    val resources = LocalResources.current
    var allExercises by remember {
        mutableStateOf(
            if (ContentRepository.isLoaded) {
                ContentRepository.exercises().map { FtLibraryModel.toLibraryExercise(it) }
            } else {
                emptyList()
            },
        )
    }
    // 只补装载、不重装载：此前每次进屏都 load() 全量重读重解析 JSON（且在主线程），
    // 再把新实例清单赋回 allExercises，触发全屏卡片重组。已预热时首帧即真数据，
    // 这里什么都不做；未预热时 ensureLoaded 装一次后补齐空态。
    LaunchedEffect(Unit) {
        if (allExercises.isEmpty()) {
            runCatching { ContentRepository.ensureLoaded(context) }
            if (ContentRepository.isLoaded) {
                val mapped = ContentRepository.exercises().map { FtLibraryModel.toLibraryExercise(it) }
                if (mapped.isNotEmpty()) allExercises = mapped
            }
        }
    }

    // 原型 `showToast` 的 `setTimeout(…, 1900)`（L692）
    LaunchedEffect(toast) {
        if (toast != null) {
            delay(1900)
            toast = null
        }
    }
    // 主按钮置灰 1600ms 后复原（原型 L886）
    LaunchedEffect(addedToPlan) {
        if (addedToPlan) {
            delay(1600)
            addedToPlan = false
        }
    }

    // 过滤/分组/分行只在输入变化时重算；此前每次重组（打字、收藏、弹层开关）都全量重跑，
    // 且产出新 List 实例，连带下游 item 全部失效。
    val list = remember(allExercises, part, muscle, favOnly, favorites, query) {
        FtLibraryModel.filterSource(allExercises, part, muscle, favOnly, favorites, query)
    }
    val groups = remember(list) { groupExercises(list) }
    val groupRows = remember(groups) { groups.map { it to it.items.chunked(3) } }
    val muscleChips = remember(part, allExercises) {
        FtLibraryModel.muscleChipsFrom(part, allExercises)
    }
    val onToggleFav = remember {
        { id: String ->
            favoritesState.value =
                if (id in favoritesState.value) favoritesState.value - id else favoritesState.value + id
        }
    }
    val onOpenExercise = remember {
        { exercise: FtLibraryExercise ->
            detailState.value = exercise
            detailVisibleState.value = true
        }
    }

    // 共享元素转场作用域：卡片（网格）与详情面板绑定同一 key，
    // 打开时面板从卡片原位放大到居中，关闭时反向缩回（对应鸿蒙端 geometryTransition）。
    SharedTransitionLayout(
        modifier = modifier
            .fillMaxSize()
            .background(FtColor.ink0), // `.st-frame { background: var(--ink-0) }`
    ) {
        val sharedScope: SharedTransitionScope = this
        Box(modifier = Modifier.fillMaxSize()) {
        Column(modifier = Modifier.fillMaxSize()) {
            TopBar(
                favOnly = favOnly,
                onBack = onBack, // 原型 FT_APP.routes：父屏 profile
                onToggleFav = { favOnly = !favOnly },
            )

            // `.st-scroll > .st-scroll-inner`：gap 14、内边距 8/16/30
            LazyColumn(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth(),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 30.dp),
                // 间距不再靠 spacedBy(14)：卡片行已拆成独立 lazy item（见下），
                // 组内行距 10、组间 0 与头部 14 三种间距并存，统一 spacedBy 表达不了。
                // 改为各 item 自带 padding，数值与原 spacedBy(14)+组内 spacedBy(10) 逐项等价。
                verticalArrangement = Arrangement.spacedBy(0.dp),
            ) {
                item(key = "search", contentType = "header") {
                    SearchBar(
                        query = query,
                        onQuery = { query = it },
                        modifier = Modifier.padding(bottom = 14.dp),
                    )
                }
                item(key = "parts", contentType = "header") {
                    CategoryRow(
                        ids = FtLibraryModel.PART_IDS,
                        selected = part,
                        labelOf = { id ->
                            if (id == FtLibraryModel.ALL_PARTS) {
                                stringResource(FtLibraryModel.PART_ALL_RES)
                            } else {
                                ContentRepository.getMuscleName(id)
                            }
                        },
                        onSelect = { id ->
                            part = id
                            muscle = FtLibraryModel.ALL_MUSCLES // 原型切部位时重置肌群（L801）
                            partExpanded = false
                            // 收回后把选中项滚到单行中央；索引取自 PART_IDS（哨兵在首位，
                            // 故直接 indexOf 与 LazyRow 项位一致）。
                            val idx = FtLibraryModel.PART_IDS.indexOf(id)
                            if (idx >= 0) {
                                scope.launch {
                                    // 对齐鸿蒙端 ScrollAlign.CENTER。onSelect 同一帧内把网格收回单行，
                                    // 单行 LazyRow 此时尚未 attach/布局，直接调用会无效——先等一帧。
                                    withFrameNanos { }
                                    partListState.scrollToItem(idx)
                                    // scrollToItem 后 layoutInfo 仍需一帧才反映新偏移，再等一帧取实测位置。
                                    withFrameNanos { }
                                    val li = partListState.layoutInfo
                                    val info = li.visibleItemsInfo.firstOrNull { it.index == idx }
                                    if (info != null) {
                                        val viewport = li.viewportEndOffset - li.viewportStartOffset
                                        val delta = viewport / 2 - (info.offset + info.size / 2)
                                        if (delta != 0) partListState.scrollToItem(idx, -delta)
                                    }
                                }
                            }
                        },
                        modifier = Modifier.padding(bottom = 14.dp),
                        expanded = partExpanded,
                        onToggleExpand = { partExpanded = !partExpanded },
                        listState = partListState,
                    )
                }
                if (part != FtLibraryModel.ALL_PARTS) {
                    item(key = "muscles", contentType = "header") {
                        CategoryRow(
                            ids = muscleChips,
                            selected = muscle,
                            labelOf = { id ->
                                if (id == FtLibraryModel.ALL_MUSCLES) {
                                    stringResource(FtLibraryModel.MUSCLE_ALL_RES)
                                } else {
                                    ContentRepository.getMuscleName(id)
                                }
                            },
                            onSelect = { muscle = it },
                            small = true,
                            // `.cat-row[data-muscle-row] { margin-top: -6px }`；bottom 14 承接原 item 间距
                            modifier = Modifier.offset(y = (-6).dp).padding(bottom = 14.dp),
                        )
                    }
                }
                // 仅当**有数据但被筛选条件过滤空**时才显示空态。
                // 未装载（`allExercises` 为空、`ContentRepository` 未 loaded）时不显示——
                // 否则会误报「该部位暂无动作」，而实情是内容库尚未装载（该窗口极短：
                // `MainActivity.onCreate` 已 `ensureLoaded` 预热）。
                if (list.isEmpty() && allExercises.isNotEmpty()) {
                    item(key = "empty", contentType = "empty") {
                        // 空态上方 28px = 原 item 间距 14 + 原型 `.lib-groups` 空 div 占的一份 gap 14（L755-756）
                        EmptyState(
                            favOnly = favOnly,
                            query = query,
                            modifier = Modifier.padding(top = 28.dp),
                        )
                    }
                } else if (groups.isEmpty()) {
                    // 内容库未装载的瞬时空态：原「groups 空 Column」占 0 高、上下各一份 14 间距；
                    // 此处以 14 高占位 + foot 的 top 14 复刻，页脚位置不跳。
                    item(key = "groups-empty", contentType = "spacer") {
                        Spacer(modifier = Modifier.height(14.dp))
                    }
                } else {
                    // 分组标题与每行 3 卡各为独立 lazy item（key + contentType）：
                    // 此前整表塞在一个 item 的 Column 里，111 张卡（含各自的 GIF 解码与
                    // 共享元素注册）进屏首帧全量组合/布局，屏外卡片的动图也在跑——
                    // 这是进屏与切筛选卡顿的主因。拆开后只组合可见行 ± 预取行。
                    // 间距等价关系：标题 bottom 10（原 `.eq-group { gap: 10px }`）、
                    // 行 bottom 10、组末行 bottom 0（组间无间隙，原验收口径不变）。
                    groupRows.forEach { (group, rows) ->
                        item(key = "group-" + group.equipment, contentType = "group-title") {
                            Text(
                                text = group.equipment,
                                style = FtType.natural(14f, 700), // `.eq-title`
                                color = FtColor.txtHi,
                                modifier = Modifier.padding(bottom = 10.dp),
                            )
                        }
                        items(
                            count = rows.size,
                            key = { rowIndex -> "row-" + rows[rowIndex].first().id },
                            contentType = { "exercise-row" },
                        ) { rowIndex ->
                            ExerciseRow(
                                rowItems = rows[rowIndex],
                                favorites = favorites,
                                onToggleFav = onToggleFav,
                                onOpen = onOpenExercise,
                                sharedScope = sharedScope,
                                openId = if (detailVisible) detail?.id else null,
                                modifier = Modifier.padding(
                                    bottom = if (rowIndex == rows.lastIndex) 0.dp else 10.dp,
                                ),
                            )
                        }
                    }
                }
                item(key = "foot", contentType = "foot") {
                    FootNote(modifier = Modifier.padding(top = 14.dp))
                }
            }
        }

        // 关闭后保留面板至转场结束，再移出组件树，避免「缩回」动画被截断。
        // 该保留窗口须 ≥ FtMotion.DURATION_OVERLAY（遮罩淡出 220ms）：ExerciseDetailSheet 内的
        // 遮罩透明度过渡依赖组件仍在树中，提前移出会让淡出被硬切。
        LaunchedEffect(detailVisible, detail) {
            if (detail != null && !detailVisible) {
                delay(400)
                if (!detailVisible) detail = null
            }
        }

        detail?.let { exercise ->
            ExerciseDetailSheet(
                exercise = exercise,
                addedToPlan = addedToPlan,
                visible = detailVisible,
                sharedScope = sharedScope,
                onClose = { detailVisible = false },
                onAddToPlan = {
                    addedToPlan = true
                    toast = resources.getString(FtLibraryModel.TOAST_ADDED_RES, exercise.name)
                },
            )
        }

        // `.st-toast { bottom: 30px; left: 50% }`
        ScreenToast(
            message = toast,
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(bottom = 30.dp),
        )
        }
    }
}

// ── 页头 ────────────────────────────────────────────────────────

/** `.st-top` L149-173：50/16/12 内边距、44px 返回键、居中标题、44px 收藏筛选。 */
@Composable
private fun TopBar(favOnly: Boolean, onBack: () -> Unit, onToggleFav: () -> Unit) {
    val favFilterDesc = stringResource(R.string.library_a11y_fav_filter)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 16.dp, end = 16.dp, top = 50.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp), // `.st-top { gap: 10px }`
    ) {
        FtBackButton(onClick = onBack)

        Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
            Text(
                text = stringResource(R.string.library_title),
                style = FtType.natural(18f, 700),
                color = FtColor.txtHi,
                maxLines = 1,
            )
        }

        // 收藏筛选：`.on` 时走翡翠（原型 `.lib-fav-filter.on` L205）
        Box(
            modifier = Modifier
                .size(44.dp)
                .clip(FtShape.pill)
                .background(if (favOnly) FtColor.accent12 else CircleGlassFill)
                .semantics { contentDescription = favFilterDesc } // 原型 aria-label（L568）
                .clickableNoRipple(onClick = onToggleFav),
            contentAlignment = Alignment.Center,
        ) {
            HeartIcon(
                filled = favOnly,
                modifier = Modifier.size(20.dp),
                color = if (favOnly) FtColor.accent else FtColor.white70,
            )
        }
    }
}

// ── 搜索栏 ──────────────────────────────────────────────────────

/** `.lib-search` L208-234：44 高、圆角 14、左侧图标 + 无边框输入。 */
@Composable
private fun SearchBar(query: String, onQuery: (String) -> Unit, modifier: Modifier = Modifier) {
    var focused by remember { mutableStateOf(false) }
    val searchDesc = stringResource(R.string.library_a11y_search)
    val shape = RoundedCornerShape(14.dp)
    val ring = 3.dp
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(44.dp)
            .drawBehind {
                // `.lib-search:focus-within { box-shadow: 0 0 0 3px rgba(80,236,167,.22) }`（L227）
                if (focused) {
                    val inset = ring.toPx()
                    drawRoundRect(
                        color = SearchRing,
                        topLeft = Offset(-inset, -inset),
                        size = Size(size.width + inset * 2f, size.height + inset * 2f),
                        cornerRadius = CornerRadius(17.dp.toPx(), 17.dp.toPx()), // 14 + 3
                        style = Stroke(width = inset),
                    )
                }
            }
            .clip(shape)
            .background(SearchFill) // rgba(255,255,255,.04)
            .border(1.dp, if (focused) FtColor.accent else FtColor.line10, shape)
            .padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(9.dp), // `.lib-search { gap: 9px }`
    ) {
        SearchIcon(modifier = Modifier.size(17.dp), color = FtColor.white40)
        BasicTextField(
            value = query,
            onValueChange = onQuery,
            modifier = Modifier
                .weight(1f)
                .onFocusChanged { focused = it.isFocused }
                .semantics { contentDescription = searchDesc }, // 原型 aria-label（L577）
            singleLine = true,
            textStyle = TextStyle(
                fontFamily = FtType.cn,
                fontSize = 14.sp,
                fontWeight = FontWeight.Normal,
                color = FtColor.txtHi,
            ),
            cursorBrush = SolidColor(FtColor.accent),
            decorationBox = { inner ->
                Box(contentAlignment = Alignment.CenterStart) {
                    if (query.isEmpty()) {
                        Text(
                            text = stringResource(FtLibraryModel.SEARCH_HINT_RES),
                            style = FtType.natural(14f),
                            color = FtColor.white40,
                        )
                    }
                    inner()
                }
            },
        )
    }
}

// ── 筛选条 ──────────────────────────────────────────────────────

/**
 * `.cat-row` L236-258：横向滚动的胶囊筛选条。
 *
 * 部位行与肌群行共用；肌群行按 [small] 走更小的内边距与字号（原型
 * `.cat-row[data-muscle-row] .cat-chip { padding: 6px 12px; font-size: 12px }`，L257）。
 *
 * [ids] 是**匹配键**（部位 / 肌群 id 或哨兵）；[labelOf] 把它解析成展示名——
 * 哨兵 → 资源（[FtLibraryModel.PART_ALL_RES] / [FtLibraryModel.MUSCLE_ALL_RES]），
 * 肌群 id → `ContentRepository.getMuscleName`（随当前语言变化）。
 */
@Composable
private fun CategoryRow(
    ids: List<String>,
    selected: String,
    labelOf: @Composable (String) -> String,
    onSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
    small: Boolean = false,
    expanded: Boolean = false,
    onToggleExpand: (() -> Unit)? = null,
    listState: LazyListState? = null,
) {
    if (expanded) {
        // 展开态：网格铺满行宽，7 个部位一屏可见（FlowRow 换行语义，同设置页 `.chip-row`）。
        Column(modifier = modifier.fillMaxWidth()) {
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                ids.forEach { id ->
                    CategoryChip(
                        label = labelOf(id),
                        active = id == selected,
                        small = small,
                        onClick = { onSelect(id) },
                    )
                }
            }
            if (onToggleExpand != null) {
                Row(
                    modifier = Modifier
                        .padding(top = 8.dp)
                        .clip(FtShape.pill)
                        .background(SearchFill)
                        .clickableNoRipple(onClick = onToggleExpand)
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = stringResource(R.string.library_part_collapse),
                        style = FtType.natural(12f, 500),
                        color = FtColor.white70,
                    )
                    Spacer(Modifier.width(4.dp))
                    ChevronUpIcon(modifier = Modifier.size(13.dp), color = FtColor.white70)
                }
            }
        }
    } else {
        Row(
            modifier = modifier
                .fillMaxWidth()
                .offset(x = (-2).dp) // `.cat-row { margin: 0 -2px }`
                .padding(vertical = 2.dp), // `.cat-row { padding: 2px }`
            verticalAlignment = Alignment.CenterVertically,
        ) {
            LazyRow(
                state = listState ?: rememberLazyListState(),
                modifier = Modifier
                    .weight(1f)
                    .padding(horizontal = 2.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp), // `.cat-row { gap: 8px }`
            ) {
                items(ids.size, key = { ids[it] }) { i ->
                    val id = ids[i]
                    CategoryChip(
                        label = labelOf(id),
                        active = id == selected,
                        small = small,
                        onClick = { onSelect(id) },
                    )
                }
            }
            if (onToggleExpand != null) {
                // 尾部展开键：单行右端固定，不参与横向滚动。
                Box(
                    modifier = Modifier
                        .padding(start = 8.dp)
                        .size(if (small) 30.dp else 36.dp)
                        .clip(FtShape.pill)
                        .background(ChipActiveFill)
                        .clickableNoRipple(onClick = onToggleExpand),
                    contentAlignment = Alignment.Center,
                ) {
                    ChevronDownIcon(modifier = Modifier.size(14.dp), color = FtColor.accent)
                }
            }
        }
    }
}

/** `.cat-chip`：胶囊筛选标签，选中态用翡翠描边/填充（原型 L245）。 */
@Composable
private fun CategoryChip(
    label: String,
    active: Boolean,
    small: Boolean,
    onClick: () -> Unit,
) {
    Box(
        modifier = Modifier
            .clip(FtShape.pill)
            .background(if (active) ChipActiveFill else SearchFill)
            .clickableNoRipple(onClick = onClick)
            .padding(
                horizontal = if (small) 12.dp else 14.dp,
                vertical = if (small) 6.dp else 8.dp,
            ),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            // `.cat-chip.active { font-weight: 600 }`（L255），默认 500
            style = FtType.natural(if (small) 12f else 13f, if (active) 600 else 500),
            color = if (active) FtColor.accent else FtColor.white70,
            maxLines = 1,
        )
    }
}

// ── 分组与卡片 ──────────────────────────────────────────────────

/**
 * `.lib-grid` L272 的一行：三列卡片（`grid-template-columns: repeat(3, 1fr); gap: 10px`）。
 * 分组标题由 LazyColumn 的独立 item 承载（见调用处），本函数只渲染一行，
 * 使屏外行不组合、其 GIF 不解码。
 */
@Composable
private fun ExerciseRow(
    rowItems: List<FtLibraryExercise>,
    favorites: Set<String>,
    onToggleFav: (String) -> Unit,
    onOpen: (FtLibraryExercise) -> Unit,
    sharedScope: SharedTransitionScope,
    openId: String?,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        rowItems.forEach { exercise ->
            ExerciseCard(
                exercise = exercise,
                favorite = exercise.id in favorites,
                onToggleFav = onToggleFav,
                onOpen = onOpen,
                sharedScope = sharedScope,
                opening = openId == exercise.id,
                modifier = Modifier.weight(1f),
            )
        }
        // 补齐末行空位，使不满 3 张时卡片宽度与满行一致
        repeat(3 - rowItems.size) {
            Box(modifier = Modifier.weight(1f))
        }
    }
}

/** `.lib-card` L275-291：媒体区（4/3）+ 名称条。 */
@Composable
private fun ExerciseCard(
    exercise: FtLibraryExercise,
    favorite: Boolean,
    onToggleFav: (String) -> Unit,
    onOpen: (FtLibraryExercise) -> Unit,
    sharedScope: SharedTransitionScope,
    opening: Boolean,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(14.dp)
    val cardDesc = stringResource(R.string.library_a11y_card, exercise.name) // 原型 aria-label（L702）
    // 收藏 / 取消收藏 + 动作名（原型 aria-label，L706）
    val favDesc = stringResource(
        if (favorite) R.string.library_a11y_fav_remove else R.string.library_a11y_fav_add,
        exercise.name,
    )
    val cardShape = if (opening) RoundedCornerShape(0.dp) else shape
    Column(
        modifier = modifier
            // 共享元素必须置于 clip/background/border 之前：这些视觉修饰作为它的「子」
            // 才会被带入共享渲染，否则过渡中只见卡片内容、不见卡片底板。
            .then(
                with(sharedScope) {
                    Modifier.sharedElementWithCallerManagedVisibility(
                        rememberSharedContentState(key = "lib-card-" + exercise.id),
                        visible = !opening,
                    )
                }
            )
            .clip(cardShape)
            .background(CardFill) // rgba(255,255,255,.031)
            .semantics { contentDescription = cardDesc }
            .clickableNoRipple(onClick = { onOpen(exercise) }),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(4f / 3f) // `.lib-media { aspect-ratio: 4 / 3 }`
                // 固定 4:3 框 + Fit：三列等高网格不允许按姿势变高（行对齐），
                // Crop 会裁站立 3:4 素材头脚；Fit 留白由 #171717 素材同色底融合。
                .background(Color(0xFF171717)),
        ) {
            ExerciseGif(
                gifAsset = FtLibraryModel.gifAssetFor(exercise),
                iconSize = 30.dp,
                fill = MediaFill, // rgba(255,255,255,.04)
                contentScale = ContentScale.Fit,
                contentDescription = stringResource(R.string.library_a11y_demo_gif, exercise.name),
            )
            // `.lib-fav { top:8px; right:8px; 30×30 }`
            Box(
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(top = 8.dp, end = 8.dp)
                    .size(30.dp)
                    .clip(FtShape.pill)
                    .background(if (favorite) FavChipOnFill else FavChipFill)
                    .semantics {
                        // 原型 aria-label（L706）：收藏 / 取消收藏 + 动作名
                        contentDescription = favDesc
                    }
                    .clickableNoRipple(onClick = { onToggleFav(exercise.id) }),
                contentAlignment = Alignment.Center,
            ) {
                HeartIcon(
                    filled = favorite,
                    modifier = Modifier.size(16.dp),
                    color = if (favorite) FtColor.accent else FtColor.white70,
                )
            }
        }
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 8.dp, end = 8.dp, top = 8.dp, bottom = 9.dp), // `.lib-body { padding: 8px 8px 9px }`
        ) {
            Text(
                text = exercise.name,
                style = FtType.natural(12f, 600).copy(lineHeight = 15.sp), // 1.25 × 12px（原型显式声明）
                color = FtColor.txtHi,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis, // `.lib-card-name { white-space: nowrap; text-overflow: ellipsis }`
            )
        }
    }
}

/** 媒体占位块：`aspect-ratio` 盒（由调用方给定）内居中一枚线稿图标。 */
@Composable
private fun MediaPlaceholder(iconSize: androidx.compose.ui.unit.Dp, fill: Color) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(fill),
        contentAlignment = Alignment.Center,
    ) {
        WorkoutIcon(modifier = Modifier.size(iconSize), color = FtColor.white32)
    }
}

/**
 * 动作 GIF（W2-2）：命中素材时用 Coil 播放动画 GIF，加载中 / 失败 / 无素材一律回落 [fallback]。
 *
 * Coil 2 的 GIF 解码需**显式注册**（已核 `coil-gif` AAR：无 ServiceLoader / androidx.startup 声明），
 * 故自建 [ImageLoader]：API 28+ 用 [ImageDecoderDecoder]，24-27 回落 [GifDecoder]（基于 Movie）。
 */
@Composable
internal fun ExerciseGif(
    gifAsset: String?,
    iconSize: androidx.compose.ui.unit.Dp,
    fill: Color,
    contentDescription: String? = null,
    contentScale: ContentScale = ContentScale.Crop,
    fallback: @Composable () -> Unit = { MediaPlaceholder(iconSize, fill) },
) {
    if (gifAsset == null) {
        fallback()
        return
    }
    SubcomposeAsyncImage(
        model = "file:///android_asset/$gifAsset",
        imageLoader = rememberExerciseGifImageLoader(),
        contentDescription = contentDescription,
        contentScale = contentScale,
        modifier = Modifier.fillMaxSize(),
        loading = { fallback() },
        error = { fallback() },
    )
}

/**
 * 进程内**单例** GIF 感知 [ImageLoader]（API 28+ 优先 ImageDecoder，24-27 回落 GifDecoder）。
 *
 * 此前每张卡在自己的组合里 `remember { ImageLoader.Builder(...).build() }`——
 * 111 张卡即 111 个 ImageLoader，各自独立的内存缓存互不共享：切筛选/重进屏时
 * 卡片重建、缓存全冷，每张 GIF 都从 asset 重新解码。单例后缓存跨卡片、跨进屏复用，
 * 已解码的动图直接命中内存缓存。素材恒为本地 asset，磁盘缓存只添写读开销，故关闭。
 */
private object ExerciseGifImageLoader {
    @Volatile
    private var instance: ImageLoader? = null

    fun get(context: Context): ImageLoader =
        instance ?: synchronized(this) {
            instance ?: ImageLoader.Builder(context.applicationContext)
                .components {
                    if (Build.VERSION.SDK_INT >= 28) {
                        add(ImageDecoderDecoder.Factory())
                    } else {
                        add(GifDecoder.Factory())
                    }
                }
                .diskCache(null)
                .build()
                .also { instance = it }
        }
}

@Composable
private fun rememberExerciseGifImageLoader(): ImageLoader {
    val context = LocalContext.current
    return remember(context) { ExerciseGifImageLoader.get(context) }
}

// ── 空态与页脚 ──────────────────────────────────────────────────

/** `.lib-empty` L346-352：38/20/34 内边距、居中图标 + 标题 + 提示。 */
@Composable
private fun EmptyState(favOnly: Boolean, query: String, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(start = 20.dp, end = 20.dp, top = 38.dp, bottom = 34.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp), // `.lib-empty { gap: 6px }`
    ) {
        Box(
            modifier = Modifier
                .padding(bottom = 6.dp) // `.lib-empty-ic { margin-bottom: 6px }`
                .size(46.dp)
                .clip(FtShape.pill)
                .background(EmptyIconFill), // rgba(255,255,255,.05)
            contentAlignment = Alignment.Center,
        ) {
            LibraryIcon(modifier = Modifier.size(22.dp), color = FtColor.white40)
        }
        Text(
            text = stringResource(FtLibraryModel.emptyTitleRes(favOnly, query)),
            style = FtType.natural(14f, 600),
            color = FtColor.txtHi,
            textAlign = TextAlign.Center,
        )
        Text(
            text = stringResource(FtLibraryModel.emptyHintRes(favOnly, query)),
            style = FtType.natural(12f).copy(lineHeight = 18.sp), // 1.5 × 12px（原型显式声明）
            color = FtColor.white54,
            textAlign = TextAlign.Center,
        )
    }
}

/** `.st-foot-note` L184：居中说明文字。 */
@Composable
private fun FootNote(modifier: Modifier = Modifier) {
    Text(
        text = stringResource(FtLibraryModel.FOOT_NOTE_RES),
        modifier = modifier
            .fillMaxWidth()
            .padding(start = 6.dp, end = 6.dp, top = 2.dp), // `.st-foot-note { padding: 2px 6px 0 }`
        style = FtType.natural(11f).copy(lineHeight = 17.6.sp), // 1.6 × 11px（原型显式声明）
        color = FtColor.white54,
        textAlign = TextAlign.Center,
    )
}

// 动作详情弹层已抽为共享组件 ExerciseDetailSheet（同包 ExerciseDetailSheet.kt），
// 计划详情动作行共用同一份内容与语汇；本屏只保留卡片/筛选/收藏。

// ── 浮层提示 ────────────────────────────────────────────────────

/** `.st-toast` L471-490：底部居中胶囊，180ms 淡入 + 上移 10px。 */
@Composable
private fun ScreenToast(message: String?, modifier: Modifier = Modifier) {
    var shown by remember { mutableStateOf("") }
    if (message != null && message != shown) {
        shown = message
    }
    // 原型 `translateY(10px)`：入出场位移固定 10px，须在 Density 作用域内换算为 px
    val slideOffset = with(LocalDensity.current) { 10.dp.roundToPx() }
    androidx.compose.animation.AnimatedVisibility(
        visible = message != null,
        modifier = modifier,
        enter = androidx.compose.animation.fadeIn(
            androidx.compose.animation.core.tween(180),
        ) + androidx.compose.animation.slideInVertically(
            androidx.compose.animation.core.tween(180),
        ) { slideOffset },
        exit = androidx.compose.animation.fadeOut(
            androidx.compose.animation.core.tween(180),
        ) + androidx.compose.animation.slideOutVertically(
            androidx.compose.animation.core.tween(180),
        ) { slideOffset },
    ) {
        Box(
            modifier = Modifier
                .widthIn(max = 320.dp)
                .clip(FtShape.pill)
                .background(ToastFill) // rgba(13,17,23,.94)
                .padding(horizontal = 16.dp, vertical = 10.dp), // `padding: 10px 16px`
        ) {
            Text(
                text = shown,
                style = FtType.natural(13f).copy(lineHeight = 18.2.sp), // 1.4 × 13px（原型显式声明）
                color = FtColor.txtHi,
                textAlign = TextAlign.Center,
            )
        }
    }
}

// ── 图标（逐字取自本文件 `<symbol>`，L511-539） ──────────────────
//
// 与 `ui/components/FtIcons.kt` 里的四个图标机制不同：那个文件承载的是欢迎页的
// 图标；本屏的六个符号只在本 HTML 内定义，按「同一抽象第三次出现才提取」的纪律
// 暂留屏内私有实现。

private const val ICON_VIEW = 24f

/** 搜索（原型 `#i-search`，L516-519）：圆 r6.5 + 柄 `m16 16 4.5 4.5`，描边 1.8。 */
@Composable
private fun SearchIcon(modifier: Modifier = Modifier, color: Color = Color.Unspecified) {
    Canvas(modifier = modifier) {
        val k = size.minDimension / ICON_VIEW
        drawCircle(color, radius = 6.5f * k, center = Offset(11f * k, 11f * k), style = Stroke(1.8f * k))
        val p = Path().apply {
            moveTo(16f * k, 16f * k)
            lineTo(20.5f * k, 20.5f * k)
        }
        drawPath(p, color, style = Stroke(1.8f * k, cap = StrokeCap.Round))
    }
}

/**
 * 展开箭头（向下）：`M6 9.5l6 6 6-6`，描边 2、圆头圆角。
 * 无图标库依赖（libs.versions.toml 未引 material-icons-extended），故按本屏既有自绘机制画。
 */
@Composable
private fun ChevronDownIcon(modifier: Modifier = Modifier, color: Color = Color.Unspecified) {
    Canvas(modifier = modifier) {
        val k = size.minDimension / ICON_VIEW
        val p = Path().apply {
            moveTo(6f * k, 9.5f * k)
            lineTo(12f * k, 15.5f * k)
            lineTo(18f * k, 9.5f * k)
        }
        drawPath(p, color, style = Stroke(2f * k, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/** 收起箭头（向上）：`M6 14.5l6-6 6 6`，描边 2、圆头圆角。 */
@Composable
private fun ChevronUpIcon(modifier: Modifier = Modifier, color: Color = Color.Unspecified) {
    Canvas(modifier = modifier) {
        val k = size.minDimension / ICON_VIEW
        val p = Path().apply {
            moveTo(6f * k, 14.5f * k)
            lineTo(12f * k, 8.5f * k)
            lineTo(18f * k, 14.5f * k)
        }
        drawPath(p, color, style = Stroke(2f * k, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/**
 * 心形（原型 `#i-heart` L523-525 / `#i-heart-fill` L526-528）。
 *
 * 路径由两条**圆弧**与两段三次贝塞尔组成：`M12 20.5 S4 15.2 4 9.9 A4.4 4.4 0 0 1 12 6.9
 * a4.4 4.4 0 0 1 8 3 c0 5.3-8 10.6-8 10.6 z`。原型用 SVG 端点式圆弧语法，
 * 此处按半径 4.4 反解出圆心与起止角，改写成 Compose 的 `arcTo(rect, 起始角, 扫过角)`：
 * 左弧圆心 (8.369935, 9.386526)、起始角 173.29°、扫过 +152.33°；
 * 右弧为左弧关于 x=12 的镜像，圆心 (15.630065, 9.386526)、起始角 214.38°、扫过 +152.33°。
 */
@Composable
private fun HeartIcon(
    filled: Boolean,
    modifier: Modifier = Modifier,
    color: Color = Color.Unspecified,
) {
    Canvas(modifier = modifier) {
        val k = size.minDimension / ICON_VIEW
        fun x(v: Float) = v * k
        fun y(v: Float) = v * k
        val r = 4.4f * k
        val path = Path().apply {
            moveTo(x(12f), y(20.5f))
            // `S4 15.2 4 9.9`：前一条命令是 M，首控制点与当前点重合
            cubicTo(x(12f), y(20.5f), x(4f), y(15.2f), x(4f), y(9.9f))
            arcTo(arcRect(x(8.369935f), y(9.386526f), r), 173.29f, 152.33f, false)
            arcTo(arcRect(x(15.630065f), y(9.386526f), r), 214.38f, 152.33f, false)
            // `c0 5.3-8 10.6-8 10.6`：回到心尖
            cubicTo(x(20f), y(15.2f), x(12f), y(20.5f), x(12f), y(20.5f))
            close()
        }
        drawPath(
            path = path,
            color = color,
            style = Stroke(width = 1.8f * k, join = StrokeJoin.Round),
        )
        if (filled) drawPath(path, color)
    }
}

/** 由圆心与半径构造圆弧包围盒。 */
private fun arcRect(cx: Float, cy: Float, r: Float) =
    androidx.compose.ui.geometry.Rect(left = cx - r, top = cy - r, right = cx + r, bottom = cy + r)

/** 动作库占位（原型 `#i-library`，L529-534）：四个 rx2 圆角方块，描边 1.8。 */
@Composable
private fun LibraryIcon(modifier: Modifier = Modifier, color: Color = Color.Unspecified) {
    Canvas(modifier = modifier) {
        val k = size.minDimension / ICON_VIEW
        val w = 7f * k
        val cr = CornerRadius(2f * k, 2f * k)
        listOf(4f to 4f, 13f to 4f, 4f to 13f, 13f to 13f).forEach { (lx, ly) ->
            drawRoundRect(
                color = color,
                topLeft = Offset(lx * k, ly * k),
                size = Size(w, w),
                cornerRadius = cr,
                style = Stroke(1.8f * k),
            )
        }
    }
}

/**
 * 训练握铃（原型 `#i-workout`，L535-537）：五笔 `M7 5.5v13M17 5.5v13M7 12h10M3.5 9v6M20.5 9v6`，
 * 描边 2、圆头。
 */
@Composable
private fun WorkoutIcon(modifier: Modifier = Modifier, color: Color = Color.Unspecified) {
    Canvas(modifier = modifier) {
        val k = size.minDimension / ICON_VIEW
        val w = 2f * k
        fun line(x1: Float, y1: Float, x2: Float, y2: Float) =
            drawLine(color, Offset(x1 * k, y1 * k), Offset(x2 * k, y2 * k), strokeWidth = w, cap = StrokeCap.Round)
        line(7f, 5.5f, 7f, 18.5f)
        line(17f, 5.5f, 17f, 18.5f)
        line(7f, 12f, 17f, 12f)
        line(3.5f, 9f, 3.5f, 15f)
        line(20.5f, 9f, 20.5f, 15f)
    }
}

// ── 屏内常量与色值 ──────────────────────────────────────────────
//
// 换算规则 AA = round(alpha × 255)。同值令牌（line-10 / accent-12 / white70 等）直接用 FtColor。

/** `.lib-card` / Card Surface 底 `rgba(255,255,255,.031)` → round(7.905) = 8 = 0x08 */
private val CardFill = FtColor.levelCard // v2 卡级面

/** `.lib-search` / `.cat-chip` 底 `rgba(255,255,255,.04)` → round(10.2) = 10 = 0x0A */
private val SearchFill = Color(0x0AFFFFFF)

/** `.lib-media` 底 `rgba(255,255,255,.04)` */
private val MediaFill = Color(0x0AFFFFFF)

/** `.lib-fav-filter` 底 `rgba(255,255,255,.047)` → round(11.985) = 12 = 0x0C */
private val CircleGlassFill = Color(0x0CFFFFFF)

/** `.cat-chip.active` 底 `rgba(80,236,167,.15)` → round(38.25) = 38 = 0x26 */
private val ChipActiveFill = Color(0x2650ECA7)

/** `.cat-chip.active` / `.lib-fav-filter.on` 描边 `rgba(80,236,167,.45)` → round(114.75) = 115 = 0x73 */
private val ChipActiveBorder = Color(0x7350ECA7)

/** `.lib-search:focus-within` 外圈 `rgba(80,236,167,.22)` → round(56.1) = 56 = 0x38 */
private val SearchRing = Color(0x3850ECA7)

/** `.lib-fav` 底 `rgba(7,10,12,.62)` → round(158.1) = 158 = 0x9E */
private val FavChipFill = Color(0x9E070A0C)

/** `.lib-fav.on` 底 `rgba(7,10,12,.72)` → round(183.6) = 184 = 0xB8 */
private val FavChipOnFill = Color(0xB8070A0C)

/** `.lib-fav` / `.lib-sheet-media-tag` 描边 `rgba(255,255,255,.16)` → 0x29 */
private val FavChipBorder = Color(0x29FFFFFF)

/** `.lib-empty-ic` 底 `rgba(255,255,255,.05)` → round(12.75) = 13 = 0x0D */
private val EmptyIconFill = Color(0x0DFFFFFF)


/** `.st-toast` 底 `rgba(13,17,23,.94)` → round(239.7) = 240 = 0xF0 */
private val ToastFill = FtColor.levelFloating.copy(alpha = 0.94f) // 与共享 Toast 同值


// ── 真实内容适配（ContentRepository） ───────────────────────────────────
//
// 映射 / 二级肌群筛选 / 过滤三支逻辑已收编进 [FtLibraryModel]（纯函数、可单测）；
// 本文件只保留「按器械分组」——分组顺序口径与原型 `EQUIPMENT_ORDER` 不同
// （真实器械集为杠铃 / 哑铃 / 绳索 / 固定器械 / 徒手 / 弹力带）。

/** 按器械分组——顺序取清单内首次出现序（真实器械集与原型 `EQUIPMENT_ORDER` 不同）。 */
private fun groupExercises(items: List<FtLibraryExercise>): List<FtLibraryGroup> =
    // groupBy 保持键的首次出现序（LinkedHashMap），与原「先收集顺序再逐组 filter」同序，
    // 但单趟完成，不再每组全表扫描。
    items.groupBy { it.equipment }.map { (equipment, sub) -> FtLibraryGroup(equipment, sub) }
