/**
 * ExerciseFilterBar —— 部位筛选（单行 / 展开网格）+ 二级肌群筛选行。
 *
 * 筛选条件全部由页面 `@State` 持有（selectedPart / selectedMuscle / partExpanded /
 * muscleOptions），本组件只读 + 经回调请求变更——组件内不保留副本，否则两处状态分叉，
 * chip 高亮与筛选结果会对不上。
 *
 * 组件内唯一的可变状态是 `partScroller` / `partScrollTimer`：网格收回后把单行 List
 * 滚到选中项，属渲染细节，不承载业务语义。
 */
import { MotionTokens } from '../../../common/styles/DesignTokens'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'

/** 本模块用到的命名色值（与页面 LibPalette 同名同值，值不改动）。 */
class FilterPalette {
  static readonly ACCENT: string = PrototypeTokens.ACCENT
  static readonly WHITE_70: string = PrototypeTokens.WHITE_A70
  static readonly WHITE_62: string = PrototypeTokens.WHITE_A62
  static readonly CHIP_BG: string = 'rgba(255,255,255,0.04)'
  static readonly CHIP_BORDER: string = 'rgba(255,255,255,0.10)'
  static readonly CHIP_ACTIVE_BG: string = 'rgba(80,236,167,0.15)'
  static readonly CHIP_ACTIVE_BORDER: string = 'rgba(80,236,167,0.45)'
}

const PART_OPTIONS: string[] = ['全部', '胸部', '背部', '肩部', '手臂', '腿部', '核心']

// 单行态 chip 行高（chip 约 34vp：fontSize 13 + padding 8/8 + 1vp 边框）。
const PART_ROW_HEIGHT: number = 36
// 收回后等待单行 List 重建完成再滚动；当帧调用时布局未落定，居中不生效。
const PART_COLLAPSE_SETTLE_MS: number = 50

@Component
export struct ExerciseFilterBar {
  @Prop selectedPart: string = '全部'
  @Prop selectedMuscle: string = '全部肌群'
  @Prop partExpanded: boolean = false
  /** 肌群候选由页面按所选部位派生后传入。 */
  @Prop muscleOptions: string[] = []

  onSelectPart?: (part: string, index: number) => void
  onToggleExpanded?: () => void
  onSelectMuscle?: (muscle: string) => void

  private partScroller: Scroller = new Scroller()
  private partScrollTimer: number = -1

  aboutToDisappear(): void {
    if (this.partScrollTimer >= 0) {
      clearTimeout(this.partScrollTimer)
      this.partScrollTimer = -1
    }
  }

  // ── 交互 ─────────────────────────────────────────────────────────

  private handleSelectPart(part: string, index: number): void {
    if (this.onSelectPart !== undefined) {
      this.onSelectPart(part, index)
    }
    this.scheduleScrollToPart(index)
  }

  private toggleExpanded(): void {
    if (this.onToggleExpanded !== undefined) {
      this.onToggleExpanded()
    }
  }

  private handleSelectMuscle(muscle: string): void {
    if (this.onSelectMuscle !== undefined) {
      this.onSelectMuscle(muscle)
    }
  }

  /** 收回后等单行 List 重建完成；本帧调用时布局未落定，居中不生效。 */
  private scheduleScrollToPart(index: number): void {
    if (this.partScrollTimer >= 0) {
      clearTimeout(this.partScrollTimer)
      this.partScrollTimer = -1
    }
    this.partScrollTimer = setTimeout(() => {
      this.partScrollTimer = -1
      // 收回会销毁网格、重建单行 List；Scroller 重新绑定前调用可能抛错，不得影响主流程。
      try {
        this.partScroller.scrollToIndex(index, true, ScrollAlign.CENTER)
      } catch (e) {
        // 居中失败不阻塞收回；下次选中会再次尝试。
      }
    }, PART_COLLAPSE_SETTLE_MS)
  }

  // ── 构建 ─────────────────────────────────────────────────────────

  build() {
    // 与拆分前页面 Column({ space: 14 }) 的节奏一致：肌群行自带 -6 上边距，净间距 8。
    Column({ space: 14 }) {
      this.buildPartChips()

      if (this.selectedPart !== '全部' && this.muscleOptions.length > 1) {
        this.buildMuscleChips()
      }
    }
    .width('100%')
  }

  @Builder
  private buildChip(label: string, active: boolean) {
    Text(label)
      .fontSize(13)
      .fontWeight(active ? 600 : 500)
      .fontColor(active ? FilterPalette.ACCENT : FilterPalette.WHITE_70)
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .backgroundColor(active ? FilterPalette.CHIP_ACTIVE_BG : FilterPalette.CHIP_BG)
      .borderRadius(999)
      .border({ width: 1, color: active ? FilterPalette.CHIP_ACTIVE_BORDER : FilterPalette.CHIP_BORDER })
      .animation({ duration: MotionTokens.DURATION_COLOR_FAST, curve: MotionTokens.EASE_MOTION })
  }

  @Builder
  private buildSmallChip(label: string, active: boolean) {
    Text(label)
      .fontSize(12)
      .fontWeight(active ? 600 : 500)
      .fontColor(active ? FilterPalette.ACCENT : FilterPalette.WHITE_70)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor(active ? FilterPalette.CHIP_ACTIVE_BG : FilterPalette.CHIP_BG)
      .borderRadius(999)
      .border({ width: 1, color: active ? FilterPalette.CHIP_ACTIVE_BORDER : FilterPalette.CHIP_BORDER })
      .animation({ duration: MotionTokens.DURATION_COLOR_FAST, curve: MotionTokens.EASE_MOTION })
  }

  @Builder
  private buildPartChips() {
    if (this.partExpanded) {
      this.buildPartGrid()
    } else {
      this.buildPartRow()
    }
  }

  @Builder
  private buildPartRow() {
    Row() {
      List({ scroller: this.partScroller }) {
        ForEach(PART_OPTIONS, (part: string, index: number) => {
          ListItem() {
            this.buildChip(part, this.selectedPart === part)
          }
          .onClick(() => {
            this.handleSelectPart(part, index)
          })
        }, (part: string) => part)
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .height(PART_ROW_HEIGHT)
      .layoutWeight(1)

      this.buildExpandKey(false)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private buildExpandKey(up: boolean) {
    Column() {
      SymbolGlyph(up ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
        .fontSize(14)
        .fontColor([FilterPalette.ACCENT])
    }
    .width(32)
    .height(PART_ROW_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .borderRadius(999)
    .backgroundColor(FilterPalette.CHIP_ACTIVE_BG)
    .border({ width: 1, color: FilterPalette.CHIP_ACTIVE_BORDER })
    .key('lib-part-expand-key')
    .focusable(true)
    .onClick(() => {
      this.toggleExpanded()
    })
  }

  @Builder
  private buildPartGrid() {
    Column() {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(PART_OPTIONS, (part: string, index: number) => {
          Column() {
            this.buildChip(part, this.selectedPart === part)
          }
          .margin({ right: 8, bottom: 8 })
          .key('lib-part-grid-' + index)
          .onClick(() => {
            this.handleSelectPart(part, index)
          })
        }, (part: string) => part)
      }
      .width('100%')

      Row() {
        Text('收起')
          .fontSize(12)
          .fontColor(FilterPalette.WHITE_62)
        SymbolGlyph($r('sys.symbol.chevron_up'))
          .fontSize(13)
          .fontColor([FilterPalette.WHITE_62])
          .margin({ left: 4 })
      }
      .alignItems(VerticalAlign.Center)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(999)
      .backgroundColor(FilterPalette.CHIP_BG)
      .border({ width: 1, color: FilterPalette.CHIP_BORDER })
      .key('lib-part-collapse-key')
      .focusable(true)
      .onClick(() => {
        this.toggleExpanded()
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private buildMuscleChips() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.muscleOptions, (muscle: string) => {
          Column() {
            this.buildSmallChip(muscle, this.selectedMuscle === muscle)
          }
          .onClick(() => {
            this.handleSelectMuscle(muscle)
          })
        }, (muscle: string) => muscle)
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .margin({ top: -6 })
  }
}
