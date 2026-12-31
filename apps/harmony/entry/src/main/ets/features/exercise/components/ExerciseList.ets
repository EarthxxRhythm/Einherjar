/**
 * ExerciseList —— 动作库列表：搜索/筛选头 + 器械分组标题 + 卡片网格 + 空态 + 页脚。
 *
 * 分组与筛选结果由页面算好传入（`groups`），本组件只画。渲染走 `List + LazyForEach`：
 * 分组被拍平成「分组标题行 / 三卡一行 / 空态行」，只有可视区附近的行会挂载——
 * 此前是 `Scroll + Column + Grid + ForEach` 全量挂载，111 张卡的 GIF 在进页当帧
 * 全部解码并持续播放（屏外也不停），且每张卡都注册 geometryTransition，
 * 这是进页/滚动卡顿的主因。懒加载后同时挂载的卡约一屏多一点，回收即停播。
 *
 * 收藏 / 弹层选中 / GIF 失败这类「行外状态」经 `@Observed` 的
 * [ExerciseLibraryUiState] 下发：LazyForEach 缓存的行不会因父组件重绘而重建，
 * 若靠 @Prop 传数组，点收藏后心形不会更新；卡片用 `@ObjectLink` 观察该对象，
 * 字段一变只有挂载中的卡片重绘。页面是唯一数据源，回调上行不变。
 *
 * 视觉口径与懒加载前逐值一致：左右边距 16、搜索→筛选→列表间距 14、
 * 分组标题→首行 10、行距/列距 10、组间 14、页脚文案与底部留白不变。
 */
import { MediaTokens, MotionTokens } from '../../../common/styles/DesignTokens'
import { ExerciseDemoImage } from '../../../components/ExerciseDemoImage'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'
import ExerciseGifCatalog from '../../../shared/services/ExerciseGifCatalog'
import { ExerciseFilterBar } from './ExerciseFilterBar'
import { ExerciseSearchBox } from './ExerciseSearchBox'

/** 动作条目（内容库动作的页面视图模型）。装配在页面，本文件只认字段不装配。 */
export interface ExerciseItem {
  id: string
  name: string
  part: string
  muscle: string
  equipment: string
  level: string
  muscles: string
  tip: string
}

export function makeExercise(
  id: string,
  name: string,
  part: string,
  muscle: string,
  equipment: string,
  level: string,
  muscles: string,
  tip: string
): ExerciseItem {
  const item: ExerciseItem = {
    id: id,
    name: name,
    part: part,
    muscle: muscle,
    equipment: equipment,
    level: level,
    muscles: muscles,
    tip: tip
  }
  return item
}

/** 一个器械分组：equipment 是分组标题，items 是该组下的动作（分组顺序由页面给出）。 */
export interface ExerciseGroupView {
  equipment: string
  items: ExerciseItem[]
}

export function createExerciseGroupView(equipment: string, items: ExerciseItem[]): ExerciseGroupView {
  const group: ExerciseGroupView = {
    equipment: equipment,
    items: items
  }
  return group
}

/**
 * 页面下发给卡片的行外状态（收藏 / GIF 失败 / 弹层选中）。
 *
 * 必须用 @Observed 对象 + 卡片 @ObjectLink：LazyForEach 的行是缓存/回收的，
 * 父组件 @Prop 变化不会让已生成的行重跑 itemGenerator，靠传数组心形不刷新。
 * 页面持有唯一实例并在状态变化时改字段（数组一律换新引用，不原地 push）。
 */
@Observed
export class ExerciseLibraryUiState {
  favoriteIds: string[] = []
  failedGifIds: string[] = []
  sheetVisible: boolean = false
  selectedId: string = ''
}

/** 本模块用到的命名色值（与页面 LibPalette 同名同值，值不改动）。 */
class ListPalette {
  static readonly ACCENT: string = PrototypeTokens.ACCENT
  static readonly TEXT_HI: string = PrototypeTokens.TEXT_HI
  static readonly WHITE_70: string = PrototypeTokens.WHITE_A70
  static readonly WHITE_54: string = PrototypeTokens.WHITE_A54
  static readonly WHITE_40: string = PrototypeTokens.WHITE_A40
  static readonly STROKE: string = PrototypeTokens.WHITE_A10
  static readonly CHIP_BORDER: string = 'rgba(255,255,255,0.10)'
  static readonly CARD_BG: string = 'rgba(255,255,255,0.031)'
  static readonly FAV_BG: string = 'rgba(7,10,12,0.62)'
  static readonly FAV_BG_ACTIVE: string = 'rgba(7,10,12,0.72)'
  static readonly FAV_BORDER: string = 'rgba(255,255,255,0.16)'
}

// HTML `.lib-fav:active` 按压缩放系数（MotionTokens 无 .9 档，模块级集中声明）。
const PRESS_HEART_SCALE: number = 0.9
/** 网格列数（与原 Grid columnsTemplate '1fr 1fr 1fr' 一致）。 */
const COLUMNS: number = 3
/**
 * 可视区外预挂载的行数。太小滚动时 GIF 来不及解码会闪占位，太大又回到
 * 多张屏外 GIF 同播；3 行 = 9 张卡的预热，足够覆盖一帧滚动量。
 */
const CACHED_ROWS: number = 3

/** 拍平后的一行：分组标题 / 三卡 / 空态。key 供 LazyForEach 复用与 diff。 */
interface ExerciseListRow {
  kind: string
  key: string
  equipment: string
  items: ExerciseItem[]
  /** 本行底部间距：标题行 10、组内卡行 10、组末卡行/空态 14（原 Column space 口径）。 */
  bottomSpace: number
}

function createRow(
  kind: string,
  key: string,
  equipment: string,
  items: ExerciseItem[],
  bottomSpace: number
): ExerciseListRow {
  const row: ExerciseListRow = {
    kind: kind,
    key: key,
    equipment: equipment,
    items: items,
    bottomSpace: bottomSpace
  }
  return row
}

/** 两行内容是否等价（diff 用：等价行不通知重建，保住已解码的 GIF）。 */
function rowsEqual(a: ExerciseListRow, b: ExerciseListRow): boolean {
  if (a.kind !== b.kind || a.equipment !== b.equipment || a.bottomSpace !== b.bottomSpace) {
    return false
  }
  if (a.items.length !== b.items.length) {
    return false
  }
  for (let index = 0; index < a.items.length; index++) {
    if (a.items[index].id !== b.items[index].id) {
      return false
    }
  }
  return true
}

/**
 * LazyForEach 数据源。groups 变化时优先逐行 diff（行数与 key 序不变时只通知
 * 内容变了的行），否则整表 reload——筛选/搜索改变行数时走 reload，
 * 重建的也只是可视区那几行，不再是全量 111 张卡。
 */
class ExerciseRowDataSource implements IDataSource {
  private rows: ExerciseListRow[] = []
  private listeners: DataChangeListener[] = []

  totalCount(): number {
    return this.rows.length
  }

  getData(index: number): ExerciseListRow {
    return this.rows[index]
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener)
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const position: number = this.listeners.indexOf(listener)
    if (position >= 0) {
      this.listeners.splice(position, 1)
    }
  }

  setRows(next: ExerciseListRow[]): void {
    const previous: ExerciseListRow[] = this.rows
    this.rows = next
    if (this.listeners.length === 0) {
      return
    }
    let sameShape: boolean = previous.length === next.length
    if (sameShape) {
      for (let index = 0; index < next.length; index++) {
        if (previous[index].key !== next[index].key) {
          sameShape = false
          break
        }
      }
    }
    if (!sameShape) {
      for (let index = 0; index < this.listeners.length; index++) {
        this.listeners[index].onDataReloaded()
      }
      return
    }
    for (let rowIndex = 0; rowIndex < next.length; rowIndex++) {
      if (!rowsEqual(previous[rowIndex], next[rowIndex])) {
        for (let index = 0; index < this.listeners.length; index++) {
          this.listeners[index].onDataChanged(rowIndex)
        }
      }
    }
  }
}

/**
 * 单张动作卡。独立组件的意义：LazyForEach 回收行时以 @Prop item 换内容、
 * 以 @ObjectLink uiState 收收藏/选中变化，按压态留在卡内——
 * 此前按压 key 在列表层，任一卡按下都会让全表 builder 重跑。
 */
@Component
struct ExerciseCard {
  @Prop @Watch('onItemChanged') item: ExerciseItem
  @ObjectLink uiState: ExerciseLibraryUiState

  onOpenSheet?: (id: string) => void
  onToggleFav?: (id: string) => void
  onGifFailed?: (id: string) => void

  @State private pressedCard: boolean = false
  @State private pressedHeart: boolean = false

  /** 行被回收给另一个动作时，清掉上一张卡的按压残留。 */
  private onItemChanged(): void {
    this.pressedCard = false
    this.pressedHeart = false
  }

  private isFav(): boolean {
    return this.uiState.favoriteIds.indexOf(this.item.id) >= 0
  }

  private isGifFailed(): boolean {
    return this.uiState.failedGifIds.indexOf(this.item.id) !== -1
  }

  @Builder
  private buildHeartIcon(fav: boolean, size: number) {
    if (fav) {
      SymbolGlyph($r('sys.symbol.heart_fill'))
        .fontSize(size)
        .fontColor([ListPalette.ACCENT])
    } else {
      SymbolGlyph($r('sys.symbol.heart'))
        .fontSize(size)
        .fontColor([ListPalette.WHITE_70])
    }
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (this.isGifFailed()) {
          Column() {
            Image($rawfile('pencil-lucide-dumbbell.svg'))
              .width(MediaTokens.PLACEHOLDER_ICON)
              .height(MediaTokens.PLACEHOLDER_ICON)
              .fillColor(MediaTokens.PLACEHOLDER_ICON_COLOR)
          }
          .width('100%')
          .aspectRatio(MediaTokens.ASPECT_CARD)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .backgroundColor(MediaTokens.PLACEHOLDER_BG)
        } else {
          // 素材路径经 ExerciseGifCatalog 解析（内容库 id -> kebab 素材名，
          // 解析结果已在目录层缓存）；圆角 / 占位 / 淡入由 ExerciseDemoImage 承担。
          ExerciseDemoImage({
            source: ExerciseGifCatalog.resolveDemoSourceByExerciseId(this.item.id),
            photoStyle: ExerciseGifCatalog.usesPhotoStyleByExerciseId(this.item.id),
            radius: MediaTokens.RADIUS_GRID,
            aspect: MediaTokens.ASPECT_CARD,
            // 固定 4:3 框 + Contain：三列等高网格不允许按姿势变高（行对齐），
            // Cover 会裁站立 3:4 素材头脚；Contain 留白由 #171717 素材同色底融合。
            fit: ImageFit.Contain,
            label: this.item.name + ' 动作演示',
            onFailed: () => {
              if (this.onGifFailed !== undefined) {
                this.onGifFailed(this.item.id)
              }
            }
          })
        }

        Column() {
          this.buildHeartIcon(this.isFav(), 16)
        }
        .width(30)
        .height(30)
        .borderRadius(15)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.isFav() ? ListPalette.FAV_BG_ACTIVE : ListPalette.FAV_BG)
        .margin({ top: 8, right: 8 })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.pressedHeart = true
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.pressedHeart = false
          }
        })
        .scale({
          x: this.pressedHeart ? PRESS_HEART_SCALE : 1,
          y: this.pressedHeart ? PRESS_HEART_SCALE : 1
        })
        .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
        .onClick(() => {
          if (this.onToggleFav !== undefined) {
            this.onToggleFav(this.item.id)
          }
        })
      }
      .width('100%')

      Column() {
        Text(this.item.name)
          .width('100%')
          .fontSize(12)
          .fontWeight(600)
          .fontColor(ListPalette.TEXT_HI)
          .lineHeight(15)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 8, bottom: 9 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .borderRadius(this.uiState.sheetVisible && this.uiState.selectedId === this.item.id ? 0 : 14)
    .backgroundColor(ListPalette.CARD_BG)
    .clip(true)
    .key('lib-card-' + this.item.id)
    .focusable(true)
    // 共享元素转场 id 只存在于挂载中的卡（懒加载后约一屏），
    // 不再是 111 张卡全部注册 geometryTransition。
    .geometryTransition('lib-card-' + this.item.id)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedCard = true
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedCard = false
      }
    })
    .scale({
      x: this.pressedCard ? MotionTokens.PRESS_PRIMARY : 1,
      y: this.pressedCard ? MotionTokens.PRESS_PRIMARY : 1
    })
    .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
    .onClick(() => {
      if (this.onOpenSheet !== undefined) {
        this.onOpenSheet(this.item.id)
      }
    })
  }
}

/** 三卡一行；不满三张时以等宽空列补齐，卡宽与满行时逐值一致。 */
@Component
struct ExerciseCardRow {
  @Prop items: ExerciseItem[] = []
  @ObjectLink uiState: ExerciseLibraryUiState

  onOpenSheet?: (id: string) => void
  onToggleFav?: (id: string) => void
  onGifFailed?: (id: string) => void

  build() {
    Row({ space: 10 }) {
      ForEach(this.items, (item: ExerciseItem) => {
        Column() {
          ExerciseCard({
            item: item,
            uiState: this.uiState,
            onOpenSheet: this.onOpenSheet,
            onToggleFav: this.onToggleFav,
            onGifFailed: this.onGifFailed
          })
        }
        .layoutWeight(1)
      }, (item: ExerciseItem) => item.id)

      if (this.items.length === 1) {
        Column().layoutWeight(1)
        Column().layoutWeight(1)
      } else if (this.items.length === 2) {
        Column().layoutWeight(1)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }
}

@Component
export struct ExerciseList {
  /** 已装配的器械分组（顺序即渲染顺序）。页面缓存派生结果，引用不变则不重建行。 */
  @Prop @Watch('onGroupsChanged') groups: ExerciseGroupView[] = []
  /** 过滤结果为空（页面口径：filteredExercises().length === 0）。 */
  @Prop empty: boolean = false
  @Prop emptyTitle: string = ''
  @Prop emptyHint: string = ''
  /** 行外状态（收藏/失败/弹层选中），页面唯一实例，卡片以 @ObjectLink 观察。 */
  @Prop uiState: ExerciseLibraryUiState
  /** 搜索词直连页面 @State（@Link 透传给搜索框，同一份数据）。 */
  @Link query: string
  @Prop selectedPart: string = '全部'
  @Prop selectedMuscle: string = '全部肌群'
  @Prop partExpanded: boolean = false
  @Prop muscleOptions: string[] = []
  /** 导航指示条避让（页脚底部留白 = 30 + bottomInset，与原 Scroll 内边距一致）。 */
  @Prop bottomInset: number = 0

  onOpenSheet?: (id: string) => void
  onToggleFav?: (id: string) => void
  onGifFailed?: (id: string) => void
  onSelectPart?: (part: string, index: number) => void
  onToggleExpanded?: () => void
  onSelectMuscle?: (muscle: string) => void

  private rowSource: ExerciseRowDataSource = new ExerciseRowDataSource()

  aboutToAppear(): void {
    this.rowSource.setRows(this.buildRows())
  }

  private onGroupsChanged(): void {
    this.rowSource.setRows(this.buildRows())
  }

  /** 分组 -> 拍平行。空结果只剩空态一行（搜索/筛选头与页脚是静态 ListItem）。 */
  private buildRows(): ExerciseListRow[] {
    const rows: ExerciseListRow[] = []
    if (this.groups.length === 0) {
      rows.push(createRow('empty', 'lib-empty', '', [], 14))
      return rows
    }
    for (let groupIndex = 0; groupIndex < this.groups.length; groupIndex++) {
      const group: ExerciseGroupView = this.groups[groupIndex]
      rows.push(createRow('group', 'lib-group-' + group.equipment, group.equipment, [], 10))
      for (let start = 0; start < group.items.length; start += COLUMNS) {
        const slice: ExerciseItem[] = []
        for (let offset = 0; offset < COLUMNS && start + offset < group.items.length; offset++) {
          slice.push(group.items[start + offset])
        }
        const isLastRow: boolean = start + COLUMNS >= group.items.length
        rows.push(createRow(
          'cards',
          'lib-cards-' + group.equipment + '-' + slice[0].id,
          group.equipment,
          slice,
          isLastRow ? 14 : 10
        ))
      }
    }
    return rows
  }

  build() {
    List() {
      // 头：搜索 + 筛选，随列表滚动（与原 Scroll 内 Column 行为一致），不参与懒加载回收，
      // 搜索框聚焦/筛选栏滚动状态不因滚出可视区被销毁。
      ListItem() {
        Column({ space: 14 }) {
          ExerciseSearchBox({ query: $query })

          ExerciseFilterBar({
            selectedPart: this.selectedPart,
            selectedMuscle: this.selectedMuscle,
            partExpanded: this.partExpanded,
            muscleOptions: this.muscleOptions,
            onSelectPart: (part: string, index: number) => {
              if (this.onSelectPart !== undefined) {
                this.onSelectPart(part, index)
              }
            },
            onToggleExpanded: () => {
              if (this.onToggleExpanded !== undefined) {
                this.onToggleExpanded()
              }
            },
            onSelectMuscle: (muscle: string) => {
              if (this.onSelectMuscle !== undefined) {
                this.onSelectMuscle(muscle)
              }
            }
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 14 })
      }

      LazyForEach(this.rowSource, (row: ExerciseListRow) => {
        ListItem() {
          this.buildRow(row)
        }
      }, (row: ExerciseListRow) => row.key)

      // 页脚：原 Column 末尾文案（左右 16+6、与上一行间距已由末行 bottomSpace 给出）。
      ListItem() {
        Text('动作数据为演示内容；点击卡片查看动作要点，点右上角心形可收藏。')
          .width('100%')
          .fontSize(11)
          .fontColor(ListPalette.WHITE_54)
          .textAlign(TextAlign.Center)
          .lineHeight(18)
          .padding({ left: 22, right: 22, top: 2, bottom: 30 + this.bottomInset })
      }
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .cachedCount(CACHED_ROWS)
  }

  @Builder
  private buildRow(row: ExerciseListRow) {
    Column() {
      if (row.kind === 'group') {
        Row() {
          Text(row.equipment)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(ListPalette.TEXT_HI)
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)
      } else if (row.kind === 'cards') {
        ExerciseCardRow({
          items: row.items,
          uiState: this.uiState,
          onOpenSheet: this.onOpenSheet,
          onToggleFav: this.onToggleFav,
          onGifFailed: this.onGifFailed
        })
      } else {
        this.buildEmptyState()
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, bottom: row.bottomSpace })
  }

  @Builder
  private buildEmptyState() {
    Column({ space: 6 }) {
      Column() {
        Column({ space: 2 }) {
          Row({ space: 2 }) {
            Rect({ width: 7, height: 7, radius: 2 })
              .fillOpacity(0)
              .stroke(ListPalette.WHITE_40)
              .strokeWidth(1.6)
            Rect({ width: 7, height: 7, radius: 2 })
              .fillOpacity(0)
              .stroke(ListPalette.WHITE_40)
              .strokeWidth(1.6)
          }
          Row({ space: 2 }) {
            Rect({ width: 7, height: 7, radius: 2 })
              .fillOpacity(0)
              .stroke(ListPalette.WHITE_40)
              .strokeWidth(1.6)
            Rect({ width: 7, height: 7, radius: 2 })
              .fillOpacity(0)
              .stroke(ListPalette.WHITE_40)
              .strokeWidth(1.6)
          }
        }
      }
      .width(46)
      .height(46)
      .borderRadius(23)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('rgba(255,255,255,0.05)')
      .margin({ bottom: 6 })

      Text(this.emptyTitle)
        .fontSize(14)
        .fontWeight(600)
        .fontColor(ListPalette.TEXT_HI)

      Text(this.emptyHint)
        .fontSize(12)
        .lineHeight(18)
        .fontColor(ListPalette.WHITE_54)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 38, bottom: 34, left: 20, right: 20 })
  }
}
