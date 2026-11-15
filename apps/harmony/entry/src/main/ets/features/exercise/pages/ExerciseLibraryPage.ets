/**
 * ExerciseLibraryPage —— 动作库主页面（视觉主线重写）。
 *
 * GIF 网格 + 部位/肌群两级筛选 + 收藏 + 底部详情弹层。
 * 卡片点击打开底部弹层（不再跳转 ExerciseDetailPage）；
 * 收藏经 FavoriteExerciseService 持久化。
 */
import { MediaTokens, MotionTokens } from '../../../common/styles/DesignTokens'
import { ExerciseDemoImage } from '../../../components/ExerciseDemoImage'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'
import FavoriteExerciseService from '../../../common/services/FavoriteExerciseService'
import ContentRepository, { ExerciseLibraryItem, ExerciseDetailViewModel } from '../../../shared/services/ContentRepository'
import ExerciseGifCatalog from '../../../shared/services/ExerciseGifCatalog'
import {
  createExerciseGroupView,
  ExerciseGroupView,
  ExerciseItem,
  ExerciseList,
  makeExercise
} from '../components/ExerciseList'
import { ExerciseFilterBar } from '../components/ExerciseFilterBar'
import { ExerciseSearchBox } from '../components/ExerciseSearchBox'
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
  static readonly ON_ACCENT: string = PrototypeTokens.TEXT_ON_ACCENT    // 委托
  static readonly TEXT_HI: string = PrototypeTokens.TEXT_HI             // 委托
  static readonly STROKE: string = PrototypeTokens.WHITE_A10            // 委托
  static readonly WHITE_70: string = PrototypeTokens.WHITE_A70          // 委托
  static readonly WHITE_62: string = PrototypeTokens.WHITE_A62          // 委托
  static readonly WHITE_54: string = PrototypeTokens.WHITE_A54          // 委托
  static readonly WHITE_40: string = PrototypeTokens.WHITE_A40          // 委托
  static readonly WHITE_32: string = PrototypeTokens.WHITE_A32          // 委托
  static readonly HAIRLINE: string = PrototypeTokens.WHITE_A06          // 委托
  // ── 本页独有值（原型中为裸值或本页特例，就地声明）──────────────────
  static readonly SHEET_BG: string = '#0E1316'
  static readonly GLASS_BTN_BG: string = 'rgba(255,255,255,0.047)'
  static readonly GLASS_BTN_BORDER: string = 'rgba(255,255,255,0.08)'
  static readonly GLASS_CLOSE_BG: string = 'rgba(255,255,255,0.06)'
  static readonly CHIP_BG: string = 'rgba(255,255,255,0.04)'
  static readonly CHIP_BORDER: string = 'rgba(255,255,255,0.10)'
  static readonly CHIP_ACTIVE_BG: string = 'rgba(80,236,167,0.15)'
  static readonly CHIP_ACTIVE_BORDER: string = 'rgba(80,236,167,0.45)'
  static readonly CARD_BG: string = 'rgba(255,255,255,0.031)'
  static readonly FAV_BG: string = 'rgba(7,10,12,0.62)'
  static readonly FAV_BG_ACTIVE: string = 'rgba(7,10,12,0.72)'
  static readonly FAV_BORDER: string = 'rgba(255,255,255,0.16)'
  static readonly BACKDROP: string = 'rgba(4,7,9,0.55)'
  static readonly TOAST_BG: string = 'rgba(13,17,23,0.94)'
  static readonly FOCUS_GLOW: string = 'rgba(80,236,167,0.22)'
  static readonly TAG_BG: string = 'rgba(80,236,167,0.12)'
  static readonly TAG_BORDER: string = 'rgba(80,236,167,0.30)'
  static readonly FAV_FILTER_ON_BG: string = 'rgba(80,236,167,0.12)'

  static readonly MEDIA_BG_SHEET: string = 'rgba(255,255,255,0.045)'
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
    const detail: ExerciseDetailViewModel | undefined =
      ContentRepository.getExerciseDetailViewModel(libraryItem.exerciseId)
    let tip: string = ''
    if (detail !== undefined && detail.cues.length > 0) {
      tip = detail.cues[0]
    }
    items.push(toExerciseItem(libraryItem, tip))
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
  @State private query: string = ''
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
  @State private pressedBack: boolean = false
  @State private pressedFavFilter: boolean = false
  @State private pressedClose: boolean = false
  @State private pressedCta: boolean = false
  @State private topInset: number = 50
  @State private bottomInset: number = 0
  @State private failedGifIds: string[] = []
  private win: window.Window | null = null
  private toastTimer: number = -1
  private ctaTimer: number = -1

  aboutToAppear(): void {
    this.loadFavorites()
    // 从内容库装配动作列表（内容库是动作数据的唯一事实源）。
    this.exercises = loadExercisesFromContent()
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
  }

  private toggleFav(id: string): void {
    FavoriteExerciseService.toggleFavorite(id)
    this.favoriteIds = FavoriteExerciseService.getFavoriteIds()
  }

  private markGifFailed(id: string): void {
    if (this.failedGifIds.indexOf(id) === -1) {
      this.failedGifIds.push(id)
    }
  }

  /** 弹层大图与列表卡共用一个失败集合（列表侧经 @Prop 读取）。 */
  private isGifFailed(id: string): boolean {
    return this.failedGifIds.indexOf(id) !== -1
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

  private filteredExercises(): ExerciseItem[] {
    const result: ExerciseItem[] = []
    for (let index = 0; index < this.exercises.length; index++) {
      if (this.matchesFilters(this.exercises[index])) {
        result.push(this.exercises[index])
      }
    }
    return result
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

  private groupItems(equipment: string): ExerciseItem[] {
    const filtered: ExerciseItem[] = this.filteredExercises()
    const result: ExerciseItem[] = []
    for (let index = 0; index < filtered.length; index++) {
      if (this.primaryEquipmentOf(filtered[index]) === equipment) {
        result.push(filtered[index])
      }
    }
    return result
  }

  /** 器械分组顺序：取过滤结果的首次出现序，与 Android 端分组口径一致。 */
  private equipmentGroups(): string[] {
    const filtered: ExerciseItem[] = this.filteredExercises()
    const result: string[] = []
    for (let index = 0; index < filtered.length; index++) {
      const equipment: string = this.primaryEquipmentOf(filtered[index])
      if (result.indexOf(equipment) < 0) {
        result.push(equipment)
      }
    }
    return result
  }

  /** 把「分组顺序 + 逐组动作」装配成列表组件要的视图结构（list 只画不筛）。 */
  private exerciseGroups(): ExerciseGroupView[] {
    const equipments: string[] = this.equipmentGroups()
    const result: ExerciseGroupView[] = []
    for (let index = 0; index < equipments.length; index++) {
      result.push(createExerciseGroupView(equipments[index], this.groupItems(equipments[index])))
    }
    return result
  }

  private muscleOptions(): string[] {
    const result: string[] = ['全部肌群']
    // 从已装配动作按所选部位派生候选（与 Android 端 muscleChipsFrom 同口径）：
    // 真实数据下每个部位只有部位本身 1 个值，渲染层据此自动隐藏二级肌群行。
    for (let index = 0; index < this.exercises.length; index++) {
      const item: ExerciseItem = this.exercises[index]
      if (this.selectedPart !== '全部' && item.part !== this.selectedPart) {
        continue
      }
      if (item.muscle !== '' && result.indexOf(item.muscle) < 0) {
        result.push(item.muscle)
      }
    }
    return result
  }

  /**
   * 选中部位：重置肌群、收回网格。回到单行后的滚动居中由 ExerciseFilterBar 内部负责
   * （Scroller 与计时器随它搬迁），本页只持有筛选条件。
   */
  private selectPart(part: string, index: number): void {
    this.selectedPart = part
    this.selectedMuscle = '全部肌群'
    this.partExpanded = false
  }

  private togglePartExpanded(): void {
    this.partExpanded = !this.partExpanded
  }

  private selectMuscle(muscle: string): void {
    this.selectedMuscle = muscle
  }

  private toggleFavOnly(): void {
    this.favOnly = !this.favOnly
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

  /**
   * 供 @Builder 使用的非空便捷口：无动作时返回一个空壳（字段全空串），
   * 使弹层在内容库为空时不崩、渲染为空白（弹层本身仅在选中动作后才可见）。
   */
  private sheetExercise(): ExerciseItem {
    const exercise: ExerciseItem | undefined = this.currentExercise()
    if (exercise !== undefined) {
      return exercise
    }
    return makeExercise('', '', '', '', '', '', '', '')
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
    const name: string = this.sheetExercise().name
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

        Scroll() {
          Column({ space: 14 }) {
            ExerciseSearchBox({ query: $query })

            ExerciseFilterBar({
              selectedPart: this.selectedPart,
              selectedMuscle: this.selectedMuscle,
              partExpanded: this.partExpanded,
              muscleOptions: this.muscleOptions(),
              onSelectPart: (part: string, index: number) => {
                this.selectPart(part, index)
              },
              onToggleExpanded: () => {
                this.togglePartExpanded()
              },
              onSelectMuscle: (muscle: string) => {
                this.selectMuscle(muscle)
              }
            })

            ExerciseList({
              groups: this.exerciseGroups(),
              empty: this.filteredExercises().length === 0,
              favoriteIds: this.favoriteIds,
              failedGifIds: this.failedGifIds,
              sheetVisible: this.sheetVisible,
              selectedId: this.selectedId,
              emptyTitle: this.emptyTitle(),
              emptyHint: this.emptyHint(),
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

            Text('动作数据为演示内容；点击卡片查看动作要点，点右上角心形可收藏。')
              .width('100%')
              .fontSize(11)
              .fontColor(LibPalette.WHITE_54)
              .textAlign(TextAlign.Center)
              .lineHeight(18)
              .padding({ left: 6, right: 6, top: 2, bottom: 0 })
          }
          .width('100%')
          .padding({
            left: 16,
            right: 16,
            top: 8,
            bottom: 30 + this.bottomInset
          })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
      .width('100%')
      .height('100%')

      if (this.sheetVisible) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(LibPalette.BACKDROP)
          .transition(TransitionEffect.OPACITY.animation({
            duration: MotionTokens.DURATION_OVERLAY,
            curve: MotionTokens.EASE_MOTION
          }))
          .onClick(() => {
            this.closeSheet()
          })
      }

      if (this.sheetVisible) {
        // 居中承载层：面板由卡片原位放大到屏幕中央；自身不拦截命中，点空白仍可关闭。
        Column() {
          this.buildSheet()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 16, right: 16 })
        .hitTestBehavior(HitTestMode.None)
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
        .border({ width: 1, color: LibPalette.CHIP_BORDER })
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
      Column() {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(20)
          .fontColor([LibPalette.WHITE_70])
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(LibPalette.GLASS_BTN_BG)
      .border({ width: 1, color: LibPalette.GLASS_BTN_BORDER })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressedBack = true
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressedBack = false
        }
      })
      .scale({
        x: this.pressedBack ? MotionTokens.PRESS_BACK : 1,
        y: this.pressedBack ? MotionTokens.PRESS_BACK : 1
      })
      .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
      .onClick(() => {
        this.goBack()
      })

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
      .border({ width: 1, color: this.favOnly ? LibPalette.CHIP_ACTIVE_BORDER : LibPalette.GLASS_BTN_BORDER })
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

  @Builder
  private buildSheetRow(key: string, value: string) {
    Row() {
      Text(key)
        .fontSize(13)
        .fontColor(LibPalette.WHITE_54)

      Text(value)
        .layoutWeight(1)
        .fontSize(13)
        .fontWeight(600)
        .fontColor(LibPalette.TEXT_HI)
        .textAlign(TextAlign.End)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
    .border({ width: { bottom: 1 }, color: LibPalette.HAIRLINE })
  }

  @Builder
  private buildSheet() {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.isGifFailed(this.sheetExercise().id)) {
          Column() {
            Image($rawfile('pencil-lucide-dumbbell.svg'))
              .width(MediaTokens.PLACEHOLDER_ICON)
              .height(MediaTokens.PLACEHOLDER_ICON)
              .fillColor(MediaTokens.PLACEHOLDER_ICON_COLOR)
          }
          .width('100%')
          .aspectRatio(16 / 9)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .borderRadius(MediaTokens.RADIUS_GRID)
        } else {
          // 与网格卡片同源：路径经 ExerciseGifCatalog 解析（内容库 id -> kebab 素材名）。
          // sheet 是 16:9 且用 Contain（完整展示动作），与网格卡的 4:3 Cover 不同，
          // 故 aspect 与 fit 显式传入；圆角沿用列表卡口径。
          ExerciseDemoImage({
            source: ExerciseGifCatalog.resolveDemoSourceByExerciseId(this.sheetExercise().id),
            photoStyle: ExerciseGifCatalog.usesPhotoStyleByExerciseId(this.sheetExercise().id),
            radius: MediaTokens.RADIUS_GRID,
            aspect: 16 / 9,
            fit: ImageFit.Contain,
            label: this.sheetExercise().name + ' 动作演示',
            onFailed: () => {
              this.markGifFailed(this.sheetExercise().id)
            }
          })
        }

        Text('动作演示')
          .fontSize(11)
          .fontWeight(600)
          .fontColor(LibPalette.TEXT_HI)
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .backgroundColor(LibPalette.FAV_BG)
          .borderRadius(999)
          .border({ width: 1, color: LibPalette.FAV_BORDER })
          .margin({ left: 10, top: 10 })
      }
      .width('100%')
      .backgroundColor(LibPalette.MEDIA_BG_SHEET)
      .borderRadius(14)
      .clip(true)
      .margin({ bottom: 16 })

      Row({ space: 12 }) {
        Text(this.sheetExercise().name)
          .layoutWeight(1)
          .fontSize(21)
          .fontWeight(FontWeight.Bold)
          .fontColor(LibPalette.TEXT_HI)
          .lineHeight(25)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Column() {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(18)
            .fontColor([LibPalette.WHITE_70])
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(LibPalette.GLASS_CLOSE_BG)
        .border({ width: 1, color: LibPalette.CHIP_BORDER })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.pressedClose = true
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.pressedClose = false
          }
        })
        .scale({
          x: this.pressedClose ? MotionTokens.PRESS_ICON : 1,
          y: this.pressedClose ? MotionTokens.PRESS_ICON : 1
        })
        .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
        .onClick(() => {
          this.closeSheet()
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.sheetTags(), (tag: string) => {
          Text(tag)
            .fontSize(11.5)
            .fontWeight(600)
            .fontColor(LibPalette.ACCENT)
            .padding({ left: 11, right: 11, top: 4, bottom: 4 })
            .backgroundColor(LibPalette.TAG_BG)
            .borderRadius(999)
            .border({ width: 1, color: LibPalette.TAG_BORDER })
            .margin({ right: 7, bottom: 7 })
        }, (tag: string) => tag)
      }
      .width('100%')
      .margin({ top: 12, bottom: -7 })

      Column() {
        this.buildSheetRow('目标肌群', this.sheetExercise().muscles)
        this.buildSheetRow('器械', this.sheetExercise().equipment)
        this.buildSheetRow('难度', this.sheetExercise().level)
      }
      .width('100%')
      .margin({ top: 6 })

      Text(this.sheetExercise().tip)
        .width('100%')
        .fontSize(13)
        .lineHeight(22)
        .fontColor(LibPalette.WHITE_62)
        .margin({ top: 14 })

      Button(this.ctaBusy ? '已加入今日计划' : '加入训练计划')
        .type(ButtonType.Normal)
        .width('100%')
        .height(52)
        .margin({ top: 18 })
        .borderRadius(16)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(LibPalette.ON_ACCENT)
        .backgroundColor(LibPalette.ACCENT)
        .opacity(this.ctaBusy ? 0.92 : 1)
        .enabled(!this.ctaBusy)
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.pressedCta = true
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.pressedCta = false
          }
        })
        .scale({
          x: this.pressedCta ? MotionTokens.PRESS_PRIMARY : 1,
          y: this.pressedCta ? MotionTokens.PRESS_PRIMARY : 1
        })
        .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
        .onClick(() => {
          this.addToPlan()
        })
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 20, bottom: 20 })
    .constraintSize({ maxHeight: '84%' })
    .backgroundColor(LibPalette.SHEET_BG)
    .borderRadius(26)
    .border({ width: 1, color: LibPalette.CHIP_BORDER })
    // 共享元素转场：与 buildCard 外层同一 id，由卡片原位放大到居中；离场时反向缩回。
    .geometryTransition('lib-card-' + this.selectedId)
    .transition(TransitionEffect.OPACITY.animation({
      duration: MotionTokens.DURATION_MODAL_SCRIM,
      curve: MotionTokens.EASE_MOTION
    }))
  }

  private sheetTags(): string[] {
    const exercise: ExerciseItem | undefined = this.currentExercise()
    const tags: string[] = []
    if (exercise === undefined) {
      return tags
    }
    tags.push(exercise.part)
    tags.push(exercise.equipment)
    tags.push(exercise.level)
    return tags
  }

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
