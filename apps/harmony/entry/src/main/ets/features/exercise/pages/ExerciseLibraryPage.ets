/**
 * ExerciseLibraryPage —— 动作库主页面（视觉主线重写）。
 *
 * GIF 网格 + 部位/肌群两级筛选 + 收藏 + 底部详情弹层。
 * 卡片点击打开底部弹层（ExerciseDetailSheet，与计划详情共用）；
 * 收藏经 FavoriteExerciseService 持久化。
 */
import { MotionTokens } from '../../../common/styles/DesignTokens'
import { BackButton } from '../../../components/BackButton'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'
import FavoriteExerciseService from '../../../common/services/FavoriteExerciseService'
import ContentRepository, { ExerciseLibraryItem } from '../../../shared/services/ContentRepository'
import {
  createExerciseGroupView,
  ExerciseGroupView,
  ExerciseItem,
  ExerciseLibraryUiState,
  ExerciseList
} from '../components/ExerciseList'
import { ExerciseDetailSheet } from '../components/ExerciseDetailSheet'
import { window } from '@kit.ArkUI'

// ---------------------------------------------------------------------------
// 配色（Cold Emerald，就地集中声明）
// ---------------------------------------------------------------------------
// 本页私有调色板。**与 PrototypeTokens 同值的成员一律委托**，不重复写值——
// 见下方 `// 委托` 标注。独有值（本页专有的玻璃层/收藏按钮/遮罩等）就地声明。
// 详见 `design/06_prototype_redraw/TOKENS.md` 与 收口计划的 §5。
class LibPalette {
  // ── 与 PrototypeTokens 同值 -> 委托（值一字不改）────────────────────
  static readonly BG_BASE: string = PrototypeTokens.BG_INK              // 委托
  static readonly ACCENT: string = PrototypeTokens.ACCENT               // 委托
  static readonly TEXT_HI: string = PrototypeTokens.TEXT_HI             // 委托
  static readonly STROKE: string = PrototypeTokens.WHITE_A10            // 委托
  static readonly WHITE_70: string = PrototypeTokens.WHITE_A70          // 委托
  static readonly WHITE_54: string = PrototypeTokens.WHITE_A54          // 委托
  static readonly WHITE_40: string = PrototypeTokens.WHITE_A40          // 委托
  static readonly WHITE_32: string = PrototypeTokens.WHITE_A32          // 委托
  // ── 本页独有值（原型中为裸值或本页特例，就地声明）──────────────────
  static readonly GLASS_BTN_BG: string = 'rgba(255,255,255,0.047)'
  static readonly GLASS_BTN_BORDER: string = 'rgba(255,255,255,0.08)'
  static readonly CHIP_BG: string = 'rgba(255,255,255,0.04)'
  static readonly CHIP_BORDER: string = 'rgba(255,255,255,0.10)'
  static readonly CHIP_ACTIVE_BG: string = 'rgba(80,236,167,0.15)'
  static readonly CHIP_ACTIVE_BORDER: string = 'rgba(80,236,167,0.45)'
  static readonly CARD_BG: string = 'rgba(255,255,255,0.031)'
  static readonly FAV_BG_ACTIVE: string = 'rgba(7,10,12,0.72)'
  static readonly FAV_BORDER: string = 'rgba(255,255,255,0.16)'
  static readonly TOAST_BG: string = 'rgba(13,17,23,0.94)'
  static readonly FOCUS_GLOW: string = 'rgba(80,236,167,0.22)'
  static readonly TAG_BORDER: string = 'rgba(80,236,167,0.30)'
  static readonly FAV_FILTER_ON_BG: string = 'rgba(80,236,167,0.12)'
}

// ---------------------------------------------------------------------------
// 数据模型与动作库装配
// ---------------------------------------------------------------------------
/**
 * 内容库动作 → 页面 `ExerciseItem` 的映射。
 *
 * 内容库的 `primaryMuscleName` 恰好与 [PART_OPTIONS] 同取值（胸部/背部/腿部/肩部/手臂/核心），
 * 故 `part` 直接取该字段；`muscle` 同源（供肌群二级筛选，其候选由 [PART_MUSCLES] 给出）。
 * `muscles` 与 `tip` 由详情能力补充（步骤/要点），此处用主肌群与首条要点合成展示文案。
 */
function toExerciseItem(item: ExerciseLibraryItem, tip: string): ExerciseItem {
  const result: ExerciseItem = {
    id: item.exerciseId,
    name: item.name,
    part: item.primaryMuscleName,
    muscle: item.primaryMuscleName,
    equipment: item.equipmentText,
    level: item.difficultyText,
    muscles: item.primaryMuscleName,
    tip: tip
  }
  return result
}

/**
 * 从内容库装配动作列表（取代此前的 23 条写死常量）。
 *
 * `tip` 取动作详情的首条要点（内容库的 `cues`），无详情时留空。
 */
function loadExercisesFromContent(): ExerciseItem[] {
  const items: ExerciseItem[] = []
  const libraryItems: ExerciseLibraryItem[] = ContentRepository.getExerciseLibraryItems()
  for (let index = 0; index < libraryItems.length; index++) {
    const libraryItem: ExerciseLibraryItem = libraryItems[index]
    // 只需要首条要点：此前逐条构建完整详情 ViewModel（线性查找 + 多个数组拷贝 +
    // 替代动作名解析），111 条在 aboutToAppear 同步跑完才出首帧。
    items.push(toExerciseItem(libraryItem, ContentRepository.getFirstCue(libraryItem.exerciseId)))
  }
  return items
}

/**
 * 二级肌群筛选不再用写死清单：内容库肌群只有一层部位级名（胸部/背部/腿部/肩部/手臂/核心），
 * 原型期的细分肌群表（胸大肌/背阔肌/…）与真实数据永不等值，选中任一 chip 会把列表筛成空。
 * 修复与 Android 端 muscleChipsFrom 同口径：候选从已装配动作按所选部位派生，真实数据下每个
 * 部位只有 1 个值，渲染层据此自动隐藏二级肌群行，不再产生空结果。
 */

/**
 * 器械分组不再用写死清单：内容库真实器械名是杠铃 / 哑铃 / 绳索 / 固定器械 / 徒手 / 弹力带 / 壶铃，
 * 旧的「器械」「自重」是原型样例名，与实际数据对不上会整组不显示。分组口径与 Android 端
 * `groupExercises` 一致：按动作的**首个**器械归类，分组顺序取过滤结果中的首次出现序。
 */

@Entry
@Component
export struct ExerciseLibraryPage {
  @State @Watch('onQueryChanged') private query: string = ''
  /** 动作列表（由内容库装配；取代此前的 23 条写死常量）。 */
  @State private exercises: ExerciseItem[] = []
  @State private selectedPart: string = '全部'
  @State private partExpanded: boolean = false
  @State private selectedMuscle: string = '全部肌群'
  @State private favOnly: boolean = false
  @State private favoriteIds: string[] = []
  @State private sheetVisible: boolean = false
  @State private selectedId: string = ''
  @State private ctaBusy: boolean = false
  @State private toastVisible: boolean = false
  @State private toastMessage: string = ''
  @State private pressedFavFilter: boolean = false
  @State private topInset: number = 50
  @State private bottomInset: number = 0
  /**
   * 派生结果缓存（分组 / 肌群候选 / 是否为空）：只在筛选条件变化时重算。
   * 此前 build() 里每次都重跑 exerciseGroups()（逐组重复 filteredExercises，
   * 约分组数+2 遍全量过滤）并生成全新数组引用，弹层/toast/避让区变化
   * 也会让列表整表重绘。引用稳定后 LazyForEach 行不重建、GIF 不重解码。
   */
  @State private groups: ExerciseGroupView[] = []
  @State private muscleOptionsState: string[] = ['全部肌群']
  @State private filteredEmpty: boolean = true
  /** 下发给卡片的行外状态（收藏/失败/弹层选中），卡片以 @ObjectLink 观察。 */
  @State private uiState: ExerciseLibraryUiState = new ExerciseLibraryUiState()
  private win: window.Window | null = null
  private toastTimer: number = -1
  private ctaTimer: number = -1

  aboutToAppear(): void {
    this.loadFavorites()
    // 从内容库装配动作列表（内容库是动作数据的唯一事实源）。
    this.exercises = loadExercisesFromContent()
    this.refreshDerived()
    const host = this.getUIContext().getHostContext()
    if (host === undefined) {
      return
    }
    window.getLastWindow(host).then((win: window.Window) => {
      this.win = win
      win.setWindowLayoutFullScreen(true).then(() => {
        this.readAvoidAreas()
        win.on('avoidAreaChange', this.handleAvoidAreaChange)
      })
    })
  }

  aboutToDisappear(): void {
    if (this.win) {
      this.win.off('avoidAreaChange', this.handleAvoidAreaChange)
      this.win.setWindowLayoutFullScreen(false)
      this.win = null
    }
    if (this.toastTimer >= 0) {
      clearTimeout(this.toastTimer)
      this.toastTimer = -1
    }
    if (this.ctaTimer >= 0) {
      clearTimeout(this.ctaTimer)
      this.ctaTimer = -1
    }
  }

  private handleAvoidAreaChange = (data: window.AvoidAreaOptions): void => {
    this.readAvoidAreas()
  }

  private readAvoidAreas(): void {
    if (!this.win) {
      return
    }
    const systemArea: window.AvoidArea = this.win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
    const topPx: number = systemArea.topRect.height
    if (topPx > 0) {
      this.topInset = this.getUIContext().px2vp(topPx)
    }
    const navArea: window.AvoidArea = this.win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR)
    const bottomPx: number = navArea.bottomRect.height
    if (bottomPx > 0) {
      this.bottomInset = this.getUIContext().px2vp(bottomPx)
    }
  }

  // -------------------------------------------------------------------------
  // 收藏
  // -------------------------------------------------------------------------
  private async loadFavorites(): Promise<void> {
    try {
      await FavoriteExerciseService.load()
    } catch (e) {
      // 持久化失败不影响主流程。
    }
    this.favoriteIds = FavoriteExerciseService.getFavoriteIds()
    this.uiState.favoriteIds = this.favoriteIds
    // 收藏只影响「只看收藏」下的分组；非该模式不重算，避免异步加载完成时列表闪重建。
    if (this.favOnly) {
      this.refreshDerived()
    }
  }

  private toggleFav(id: string): void {
    FavoriteExerciseService.toggleFavorite(id)
    this.favoriteIds = FavoriteExerciseService.getFavoriteIds()
    this.uiState.favoriteIds = this.favoriteIds
    if (this.favOnly) {
      this.refreshDerived()
    }
  }

  private markGifFailed(id: string): void {
    if (this.uiState.failedGifIds.indexOf(id) === -1) {
      // 换新引用而非原地 push：@ObjectLink 卡片靠字段变化感知。
      this.uiState.failedGifIds = this.uiState.failedGifIds.concat([id])
    }
  }

  /** 弹层大图与列表卡共用一个失败集合（列表侧经 @ObjectLink 读取）。 */
  private isGifFailed(id: string): boolean {
    return this.uiState.failedGifIds.indexOf(id) !== -1
  }

  // -------------------------------------------------------------------------
  // 筛选
  // -------------------------------------------------------------------------
  private matchesFilters(item: ExerciseItem): boolean {
    if (this.favOnly && this.favoriteIds.indexOf(item.id) < 0) {
      return false
    }
    if (this.selectedPart !== '全部' && item.part !== this.selectedPart) {
      return false
    }
    if (this.selectedMuscle !== '全部肌群' && item.muscle !== this.selectedMuscle) {
      return false
    }
    const normalizedQuery: string = this.query.trim()
    if (normalizedQuery.length > 0) {
      const haystack: string =
        item.name + ' ' + item.part + ' ' + item.muscle + ' ' + item.equipment + ' ' + item.muscles
      if (haystack.indexOf(normalizedQuery) < 0) {
        return false
      }
    }
    return true
  }

  /**
   * 动作的归类器械名：`equipmentText` 在多器械时是「A / B」拼接，取第一段与 Android 端
   * `equipmentIds.firstOrNull()` 同口径，避免多器械动作在两个分组重复出现。
   */
  private primaryEquipmentOf(item: ExerciseItem): string {
    const separatorIndex: number = item.equipment.indexOf(' / ')
    if (separatorIndex < 0) {
      return item.equipment
    }
    return item.equipment.substring(0, separatorIndex)
  }

  /**
   * 单遍重算派生结果：过滤 + 按首个器械分组（顺序取过滤结果首次出现序，
   * 与 Android 端 groupExercises 同口径）+ 肌群候选，一次遍历完成。
   * 只由筛选条件变化触发（query/部位/肌群/只看收藏/收藏变化且只看收藏时）。
   */
  private refreshDerived(): void {
    const equipments: string[] = []
    const groupedItems: ExerciseItem[][] = []
    const muscleOptions: string[] = ['全部肌群']
    let filteredCount: number = 0
    for (let index = 0; index < this.exercises.length; index++) {
      const item: ExerciseItem = this.exercises[index]
      // 肌群候选从已装配动作按所选部位派生（与 Android 端 muscleChipsFrom 同口径）：
      // 真实数据下每个部位只有部位本身 1 个值，渲染层据此自动隐藏二级肌群行。
      if ((this.selectedPart === '全部' || item.part === this.selectedPart) &&
        item.muscle !== '' && muscleOptions.indexOf(item.muscle) < 0) {
        muscleOptions.push(item.muscle)
      }
      if (!this.matchesFilters(item)) {
        continue
      }
      filteredCount += 1
      const equipment: string = this.primaryEquipmentOf(item)
      let groupIndex: number = equipments.indexOf(equipment)
      if (groupIndex < 0) {
        equipments.push(equipment)
        groupedItems.push([])
        groupIndex = equipments.length - 1
      }
      groupedItems[groupIndex].push(item)
    }
    const groups: ExerciseGroupView[] = []
    for (let index = 0; index < equipments.length; index++) {
      groups.push(createExerciseGroupView(equipments[index], groupedItems[index]))
    }
    this.groups = groups
    this.muscleOptionsState = muscleOptions
    this.filteredEmpty = filteredCount === 0
  }

  private onQueryChanged(): void {
    this.refreshDerived()
  }

  /**
   * 选中部位：重置肌群、收回网格。回到单行后的滚动居中由 ExerciseFilterBar 内部负责
   * （Scroller 与计时器随它搬迁），本页只持有筛选条件。
   */
  private selectPart(part: string, index: number): void {
    this.selectedPart = part
    this.selectedMuscle = '全部肌群'
    this.partExpanded = false
    this.refreshDerived()
  }

  private togglePartExpanded(): void {
    this.partExpanded = !this.partExpanded
  }

  private selectMuscle(muscle: string): void {
    this.selectedMuscle = muscle
    this.refreshDerived()
  }

  private toggleFavOnly(): void {
    this.favOnly = !this.favOnly
    this.refreshDerived()
  }

  // -------------------------------------------------------------------------
  // 弹层 / toast
  // -------------------------------------------------------------------------
  private currentExercise(): ExerciseItem | undefined {
    const selectedId: string = this.selectedId
    for (let index = 0; index < this.exercises.length; index++) {
      if (this.exercises[index].id === selectedId) {
        return this.exercises[index]
      }
    }
    // 内容库为空或 id 失配时返回 undefined（调用方渲染空态，不再回落写死样例行）。
    return this.exercises.length > 0 ? this.exercises[0] : undefined
  }

  private openSheet(id: string): void {
    this.ctaBusy = false
    // geometryTransition 只认 animateTo 驱动；动效时长/曲线取自此处配置。
    this.getUIContext().animateTo({
      duration: MotionTokens.DURATION_MODAL_POP,
      curve: MotionTokens.EASE_PANEL
    }, () => {
      this.selectedId = id
      this.sheetVisible = true
      this.uiState.selectedId = id
      this.uiState.sheetVisible = true
    })
  }

  private closeSheet(): void {
    if (!this.sheetVisible) {
      return
    }
    this.getUIContext().animateTo({
      duration: MotionTokens.DURATION_MODAL_POP,
      curve: MotionTokens.EASE_PANEL
    }, () => {
      this.sheetVisible = false
      this.uiState.sheetVisible = false
    })
    try {
      this.getUIContext().getFocusController().requestFocus('lib-card-' + this.selectedId)
    } catch (e) {
      // 焦点还原失败不影响主流程。
    }
  }

  private showToast(message: string): void {
    this.toastMessage = message
    this.toastVisible = true
    if (this.toastTimer >= 0) {
      clearTimeout(this.toastTimer)
    }
    this.toastTimer = setTimeout(() => {
      this.toastVisible = false
    }, 1900)
  }

  private addToPlan(): void {
    if (this.ctaBusy) {
      return
    }
    this.ctaBusy = true
    const current: ExerciseItem | undefined = this.currentExercise()
    const name: string = current !== undefined ? current.name : ''
    if (this.ctaTimer >= 0) {
      clearTimeout(this.ctaTimer)
    }
    this.ctaTimer = setTimeout(() => {
      this.ctaBusy = false
      this.showToast('已把「' + name + '」加入今日计划')
    }, 1600)
  }

  private goBack(): void {
    try {
      this.getUIContext().getRouter().back()
    } catch (e) {
      // 无历史栈时留在当前页。
    }
  }

  // 详情弹层打开时，系统返回键先关闭弹层，不退出动作库（与计划详情同口径）。
  onBackPress(): boolean {
    if (this.sheetVisible) {
      this.closeSheet()
      return true
    }
    return false
  }

  // -------------------------------------------------------------------------
  // 构建
  // -------------------------------------------------------------------------
  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(LibPalette.BG_BASE)

      Column() {
        this.buildTopBar()

        // 列表自带 List 滚动（搜索/筛选头与页脚是静态 ListItem，卡片行 LazyForEach）。
        // 此前整页 Scroll + 全量 ForEach，111 张 GIF 卡进页即全部挂载解码。
        Column() {
          ExerciseList({
            groups: this.groups,
            empty: this.filteredEmpty,
            uiState: this.uiState,
            query: $query,
            selectedPart: this.selectedPart,
            selectedMuscle: this.selectedMuscle,
            partExpanded: this.partExpanded,
            muscleOptions: this.muscleOptionsState,
            bottomInset: this.bottomInset,
            emptyTitle: this.emptyTitle(),
            emptyHint: this.emptyHint(),
            onSelectPart: (part: string, index: number) => {
              this.selectPart(part, index)
            },
            onToggleExpanded: () => {
              this.togglePartExpanded()
            },
            onSelectMuscle: (muscle: string) => {
              this.selectMuscle(muscle)
            },
            onOpenSheet: (id: string) => {
              this.openSheet(id)
            },
            onToggleFav: (id: string) => {
              this.toggleFav(id)
            },
            onGifFailed: (id: string) => {
              this.markGifFailed(id)
            }
          })
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')

      if (this.sheetVisible) {
        ExerciseDetailSheet({
          exerciseId: this.selectedId,
          geometryId: 'lib-card-' + this.selectedId,
          showCta: true,
          ctaBusy: this.ctaBusy,
          gifFailed: this.isGifFailed(this.selectedId),
          onClose: () => {
            this.closeSheet()
          },
          onCta: () => {
            this.addToPlan()
          },
          onGifFailed: () => {
            this.markGifFailed(this.selectedId)
          }
        })
      }

      if (this.toastVisible) {
        Row() {
          Text(this.toastMessage)
            .fontSize(13)
            .lineHeight(18)
            .fontColor(LibPalette.TEXT_HI)
            .textAlign(TextAlign.Center)
        }
        .padding({ left: 16, right: 16, top: 10, bottom: 10 })
        .constraintSize({ maxWidth: 320 })
        .backgroundColor(LibPalette.TOAST_BG)
        .borderRadius(999)
        .margin({ bottom: 30 + this.bottomInset })
        .transition(TransitionEffect.OPACITY
          .combine(TransitionEffect.translate({ y: 10 }))
          .animation({
            duration: MotionTokens.DURATION_COLOR_BASE,
            curve: MotionTokens.EASE_MOTION
          }))
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private buildTopBar() {
    Row() {
      BackButton({ onBack: () => { this.goBack() } })

      Text('动作库')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(LibPalette.TEXT_HI)

      Column() {
        if (this.favOnly) {
          SymbolGlyph($r('sys.symbol.heart_fill'))
            .fontSize(20)
            .fontColor([LibPalette.ACCENT])
        } else {
          SymbolGlyph($r('sys.symbol.heart'))
            .fontSize(20)
            .fontColor([LibPalette.WHITE_70])
        }
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.favOnly ? LibPalette.FAV_FILTER_ON_BG : LibPalette.GLASS_BTN_BG)
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressedFavFilter = true
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressedFavFilter = false
        }
      })
      .scale({
        x: this.pressedFavFilter ? MotionTokens.PRESS_BACK : 1,
        y: this.pressedFavFilter ? MotionTokens.PRESS_BACK : 1
      })
      .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
      .onClick(() => {
        this.toggleFavOnly()
      })
    }
    .width('100%')
    .padding({ top: this.topInset, left: 16, right: 16, bottom: 12 })
  }

  // 搜索框 / 筛选栏 / 列表渲染已拆到 ../components。

  private emptyTitle(): string {
    if (this.favOnly) {
      return '暂无收藏'
    }
    if (this.query.trim().length > 0) {
      return '没有匹配的动作'
    }
    return '该部位暂无动作'
  }

  private emptyHint(): string {
    if (this.favOnly) {
      return '点右上角心形，收藏常用动作'
    }
    if (this.query.trim().length > 0) {
      return '换个关键词试试'
    }
    return '换个部位或肌群筛选试试'
  }
}
