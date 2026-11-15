/**
 * ExerciseList —— 动作库列表：器械分组标题 + 卡片网格 + 空态。
 *
 * 分组与筛选结果由页面算好传入（`groups`），本组件只画：卡片、收藏心形、GIF 失败占位、
 * 空态文案。收藏 / 打开弹层 / GIF 失败上报都经回调上行，页面是唯一数据源——
 * 组件持有副本会让收藏态与持久化结果分叉。
 *
 * 组件内可变状态只有两个按压 key（卡片 / 心形），纯按压反馈，无业务语义。
 */
import { MediaTokens, MotionTokens } from '../../../common/styles/DesignTokens'
import { ExerciseDemoImage } from '../../../components/ExerciseDemoImage'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'
import ExerciseGifCatalog from '../../../shared/services/ExerciseGifCatalog'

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

@Component
export struct ExerciseList {
  /** 已装配的器械分组（顺序即渲染顺序）。 */
  @Prop groups: ExerciseGroupView[] = []
  /** 过滤结果为空（页面口径：filteredExercises().length === 0）。 */
  @Prop empty: boolean = false
  @Prop favoriteIds: string[] = []
  @Prop failedGifIds: string[] = []
  /** 弹层可见且当前选中该卡时，卡片圆角归零（与共享元素转场对齐）。 */
  @Prop sheetVisible: boolean = false
  @Prop selectedId: string = ''
  @Prop emptyTitle: string = ''
  @Prop emptyHint: string = ''

  onOpenSheet?: (id: string) => void
  onToggleFav?: (id: string) => void
  onGifFailed?: (id: string) => void

  /** 按压中的卡片 id —— 仅用于按压缩放反馈。 */
  @State private pressedCardId: string = ''
  /** 按压中的收藏按钮所属动作 id。 */
  @State private pressedHeartId: string = ''

  // ── 读取（数据全部来自页面）─────────────────────────────────────────

  private isFav(id: string): boolean {
    return this.favoriteIds.indexOf(id) >= 0
  }

  private isGifFailed(id: string): boolean {
    return this.failedGifIds.indexOf(id) !== -1
  }

  // ── 上行（页面唯一数据源）─────────────────────────────────────────

  private markGifFailed(id: string): void {
    if (this.onGifFailed !== undefined) {
      this.onGifFailed(id)
    }
  }

  private requestToggleFav(id: string): void {
    if (this.onToggleFav !== undefined) {
      this.onToggleFav(id)
    }
  }

  private requestOpenSheet(id: string): void {
    if (this.onOpenSheet !== undefined) {
      this.onOpenSheet(id)
    }
  }

  // ── 构建 ─────────────────────────────────────────────────────────

  build() {
    // 与拆分前页面 Column({ space: 14 }) 的节奏一致：分组之间、末组与空态之间同为 14。
    Column({ space: 14 }) {
      ForEach(this.groups, (group: ExerciseGroupView) => {
        this.buildGroupSection(group)
      }, (group: ExerciseGroupView) => group.equipment)

      if (this.empty) {
        this.buildEmptyState()
      }
    }
    .width('100%')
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

  @Builder
  private buildCard(item: ExerciseItem) {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (this.isGifFailed(item.id)) {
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
          // 素材路径经 ExerciseGifCatalog 解析：动作库已改读内容库，item.id 是内容库 id
          // （ex_barbell_bench_press），而素材文件名是 kebab（barbell-bench-press），
          // 直接拼接会全部落空（实测命中 0/102）。解析器内部做 id 归一化与两套目录的分派。
          // 圆角 / 占位 / 淡入由 ExerciseDemoImage 统一承担（实拍套圆角、线稿不加）。
          ExerciseDemoImage({
            source: ExerciseGifCatalog.resolveDemoSourceByExerciseId(item.id),
            photoStyle: ExerciseGifCatalog.usesPhotoStyleByExerciseId(item.id),
            radius: MediaTokens.RADIUS_GRID,
            aspect: MediaTokens.ASPECT_CARD,
            fit: ImageFit.Cover,
            label: item.name + ' 动作演示',
            onFailed: () => {
              this.markGifFailed(item.id)
            }
          })
        }

        Column() {
          this.buildHeartIcon(this.isFav(item.id), 16)
        }
        .width(30)
        .height(30)
        .borderRadius(15)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.isFav(item.id) ? ListPalette.FAV_BG_ACTIVE : ListPalette.FAV_BG)
        .border({ width: 1, color: ListPalette.FAV_BORDER })
        .margin({ top: 8, right: 8 })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.pressedHeartId = item.id
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.pressedHeartId = ''
          }
        })
        .scale({
          x: this.pressedHeartId === item.id ? PRESS_HEART_SCALE : 1,
          y: this.pressedHeartId === item.id ? PRESS_HEART_SCALE : 1
        })
        .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
        .onClick(() => {
          this.requestToggleFav(item.id)
        })
      }
      .width('100%')

      Column() {
        Text(item.name)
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
    .borderRadius(this.sheetVisible && this.selectedId === item.id ? 0 : 14)
    .backgroundColor(ListPalette.CARD_BG)
    .border({ width: 1, color: ListPalette.STROKE })
    .clip(true)
    .key('lib-card-' + item.id)
    .focusable(true)
    .geometryTransition('lib-card-' + item.id)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedCardId = item.id
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedCardId = ''
      }
    })
    .scale({
      x: this.pressedCardId === item.id ? MotionTokens.PRESS_PRIMARY : 1,
      y: this.pressedCardId === item.id ? MotionTokens.PRESS_PRIMARY : 1
    })
    .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
    .onClick(() => {
      this.requestOpenSheet(item.id)
    })
  }

  @Builder
  private buildGroupSection(group: ExerciseGroupView) {
    Column({ space: 10 }) {
      Row() {
        Text(group.equipment)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(ListPalette.TEXT_HI)
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)

      Grid() {
        ForEach(group.items, (item: ExerciseItem) => {
          GridItem() {
            this.buildCard(item)
          }
        }, (item: ExerciseItem) => item.id)
      }
      .columnsTemplate('1fr 1fr 1fr')
      .columnsGap(10)
      .rowsGap(10)
      .width('100%')
    }
    .width('100%')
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
      .border({ width: 1, color: ListPalette.CHIP_BORDER })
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
