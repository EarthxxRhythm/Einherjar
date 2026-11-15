/**
 * ReviewEffortCard —— 回顾页「努力程度」卡：RIR / RPE 切换、近 8 次平均与柱区。
 *
 * 拆自 ReviewContent.ets（:2395）。数值算法原封不动搬入本文件（RIR = 10 − RPE、
 * 柱高按各自量程换算），未改一行口径；数据源 `effortLevels` 仍由 ReviewContent 装载后传入。
 */
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'
import { SegmentedPill, SegmentedPillItem, createSegmentedPillItem } from '../../../../components/SegmentedPill'
import { REVIEW_LABEL2, REVIEW_LABEL3 } from './ReviewChartPalette'

const EFFORT_MODE_ITEMS: SegmentedPillItem[] = [
  createSegmentedPillItem('rir', 'RIR'),
  createSegmentedPillItem('rpe', 'RPE')
]

// 努力程度柱状图：一列总高 96 要同时容纳柱子、6px 间距和 12px 序号，柱子可用高度只有 78
const EFFORT_BAR_COLUMN_HEIGHT: number = 96
const EFFORT_BAR_GAP: number = 6
const EFFORT_BAR_LABEL_HEIGHT: number = 12
const EFFORT_BAR_TRACK_HEIGHT: number =
  EFFORT_BAR_COLUMN_HEIGHT - EFFORT_BAR_GAP - EFFORT_BAR_LABEL_HEIGHT

@Component
export struct ReviewEffortCard {
  /** 'rir' / 'rpe'。 */
  @Prop mode: string = 'rir'
  /** 近 8 次已评价训练的整体 RPE；空数组 = 无数据（柱区渲染空态）。 */
  @Prop levels: number[] = []
  /** 分段切换上抛——状态仍由 ReviewContent 持有。 */
  onSelectMode: (key: string) => void = (key: string): void => {}

  /** 柱区当前展示的序列：RIR 口径 = 10 − RPE（与原型一致）。无数据返回空数组。 */
  private effortBars(): number[] {
    if (this.mode === 'rpe') {
      return this.levels
    }
    const rir: number[] = []
    for (let index = 0; index < this.levels.length; index++) {
      rir.push(10 - this.levels[index])
    }
    return rir
  }

  private effortAverage(): string {
    const bars: number[] = this.effortBars()
    if (bars.length === 0) {
      return '--'
    }
    let sum: number = 0
    for (let index = 0; index < bars.length; index++) {
      sum += bars[index]
    }
    return (sum / bars.length).toFixed(1)
  }

  private effortUnitText(): string {
    if (this.mode === 'rpe') {
      return 'RPE · 近 8 次平均'
    }
    return 'RIR · 近 8 次平均'
  }

  private effortBarHeight(index: number): number {
    const bars: number[] = this.effortBars()
    if (index < 0 || index >= bars.length) {
      return 0
    }
    const raw: number = bars[index]
    let percent: number = 0
    if (this.mode === 'rpe') {
      percent = ((raw - 6) / 4) * 100
    } else {
      percent = (raw / 4) * 100
    }
    if (percent < 8) {
      percent = 8
    }
    return percent * EFFORT_BAR_TRACK_HEIGHT / 100
  }

  build() {
    Column() {
      Row() {
        Text('努力程度')
          .fontFamily('Noto Sans SC')
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
        Text('Effort · RIR / RPE')
          .fontFamily('Noto Sans SC')
          .fontSize(10.9)
          .fontColor(REVIEW_LABEL3)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Bottom)
      .margin({ bottom: 14 })

      SegmentedPill({
        items: EFFORT_MODE_ITEMS,
        selectedKey: this.mode,
        itemHeight: 36,
        fillWidth: true,
        itemRadius: 999,
        trackRadius: 999,
        track: 'fill',
        inactiveColor: REVIEW_LABEL2,
        onSelect: (key: string) => {
          this.onSelectMode(key)
        }
      })

      Text('RIR 记的是你还剩几次；RPE 用 0–10 表示主观用力，RPE ≈ 10 − RIR。')
        .fontFamily('Noto Sans SC')
        .fontSize(11)
        .fontColor(REVIEW_LABEL3)
        .lineHeight(1.5)
        .margin({ top: 12 })
        .width('100%')

      Row() {
        Text(this.effortAverage())
          .fontFamily('Inter')
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
          .letterSpacing(-0.6) // 与安卓对齐：30px 的 −.02em
        Text(this.effortUnitText())
          .fontFamily('Noto Sans SC')
          .fontSize(12)
          .fontColor(REVIEW_LABEL3)
          .margin({ left: 8 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
      .margin({ top: 14 })

      Row({ space: 8 }) {
        ForEach(this.effortBars(), (value: number, index: number) => {
          Column({ space: EFFORT_BAR_GAP }) {
            Row()
              .width('100%')
              .height(this.effortBarHeight(index))
              .backgroundColor(PrototypeTokens.ACCENT)
              .borderRadius(6)
            Text((index + 1).toString())
              .fontFamily('Inter')
              .fontSize(9)
              .fontColor(REVIEW_LABEL3)
              .height(EFFORT_BAR_LABEL_HEIGHT)
          }
          .layoutWeight(1)
          .height(EFFORT_BAR_COLUMN_HEIGHT)
          .justifyContent(FlexAlign.End)
          .alignItems(HorizontalAlign.Center)
        }, (value: number, index: number) => index.toString())
      }
      .width('100%')
      .height(EFFORT_BAR_COLUMN_HEIGHT)
      .alignItems(VerticalAlign.Bottom)
      .margin({ top: 14 })
    }
    .width('100%')
    .padding(16.3)
    .backgroundColor(PrototypeTokens.WHITE_A03)
    .borderRadius(25.4)
    .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
  }
}
