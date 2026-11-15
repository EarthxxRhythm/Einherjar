/**
 * ReviewMuscleRanking —— 肌群排行的三块视图：单行明细、收起态抓手（前 3 名）、展开态抽屉列表。
 *
 * 拆自 ReviewContent.ets（:2246 teaser / :2297 sheet / muscleDetailRow）。
 * **排序口径不在本文件**：`ReviewInsightsService.createMuscleRanking` 的调用与 key 序列化
 * 仍由 ReviewContent 负责，这里只按传入的 `keys` 顺序渲染——同值保持 `MM_MUSCLE_KEYS` 原序
 * 这条规则只有一处实现。
 */
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'
import { REVIEW_LABEL2, REVIEW_LABEL3 } from './ReviewChartPalette'
import { MM_MUSCLE_KEYS, MM_MUSCLE_LABELS, MM_FATIGUE_WORDS, MM_STRENGTH_WORDS } from './ReviewMuscleMap'

/** 收起态入口露出的行数（「正常只显示当前数据的前三个」）。 */
const MUSCLE_RANKING_TEASER_ROWS: number = 3

function staticIndex(list: string[], target: string): number {
  for (let index = 0; index < list.length; index++) {
    if (list[index] === target) {
      return index
    }
  }
  return -1
}

/** 部位等级：`levels` 与 [MM_MUSCLE_KEYS] 同序；未知 key 或越界返回 0。 */
function muscleLevelOf(levels: number[], key: string): number {
  const index: number = staticIndex(MM_MUSCLE_KEYS, key)
  if (index < 0) {
    return 0
  }
  return levels[index]
}

function muscleLabelOf(key: string): string {
  const index: number = staticIndex(MM_MUSCLE_KEYS, key)
  if (index < 0 || index >= MM_MUSCLE_LABELS.length) {
    return ''
  }
  return MM_MUSCLE_LABELS[index]
}

function muscleStatWord(level: number, words: string[]): string {
  const index: number = level - 1
  if (index < 0 || index >= words.length) {
    return '—'
  }
  return words[index]
}

function muscleDetailValueOf(levels: number[], volume: number[], mode: string, key: string): string {
  const index: number = staticIndex(MM_MUSCLE_KEYS, key)
  if (mode === 'balance') {
    // 真实组数（与 Android 同口径）：最近 8 次训练里该部位累计的组数，不再 level*10+8 估算
    if (index < 0 || index >= volume.length) {
      return '0 组'
    }
    return volume[index].toString() + ' 组'
  }
  const level: number = muscleLevelOf(levels, key)
  if (mode === 'fatigue') {
    return muscleStatWord(level, MM_FATIGUE_WORDS)
  }
  return muscleStatWord(level, MM_STRENGTH_WORDS)
}

function muscleDetailBarWidthOf(levels: number[], key: string): string {
  const level: number = muscleLevelOf(levels, key)
  return (level * 25).toString() + '%'
}

/** 单行明细：部位名 + 等级条 + 数值。地图选中行、抓手、抽屉列表三处共用。 */
@Component
export struct ReviewMuscleDetailRow {
  @Prop muscleKey: string = ''
  /** 'balance' / 'fatigue' / 'strength'。 */
  @Prop mode: string = 'balance'
  /** 18 部位等级（与 `MM_MUSCLE_KEYS` 同序）。 */
  @Prop levels: number[] = []
  /** 18 部位训练量（组数，与 `MM_MUSCLE_KEYS` 同序）。 */
  @Prop volume: number[] = []

  build() {
    Row({ space: 9 }) {
      Text(muscleLabelOf(this.muscleKey))
        .fontFamily('Noto Sans SC')
        .fontSize(14)
        .fontColor(PrototypeTokens.TEXT_HI)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Row() {
        Row()
          .width(muscleDetailBarWidthOf(this.levels, this.muscleKey))
          .height('100%')
          .backgroundColor(PrototypeTokens.ACCENT)
          .borderRadius(3)
      }
      .width(74)
      .height(5)
      .backgroundColor(PrototypeTokens.SURFACE_2)
      .borderRadius(3)
      .clip(true)
      Text(muscleDetailValueOf(this.levels, this.volume, this.mode, this.muscleKey))
        .fontFamily('Noto Sans SC')
        .fontSize(12)
        .fontColor(REVIEW_LABEL2)
        .textAlign(TextAlign.End)
        .width(52)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    // 与安卓对齐：上 6 / 下 8（原先外层还叠了 margin top 6，上侧成 14）。
    .padding({ top: 6, bottom: 8 })
  }
}

/** 收起态：抓手 + 前 3 名 + 「查看全部」。行样式复用 [ReviewMuscleDetailRow]。 */
@Component
export struct ReviewMuscleRankingTeaser {
  /** 已按当前模式降序排好的 18 个部位 key。 */
  @Prop keys: string[] = []
  @Prop mode: string = 'balance'
  @Prop levels: number[] = []
  @Prop volume: number[] = []
  /** 点「查看全部」上抛——抽屉由父组件的 `bindSheet` 承载。 */
  onOpen: () => void = (): void => {}

  build() {
    Column({ space: 2 }) {
      // 抓手：36×4 的圆角条，暗示可以拉开
      Row()
        .width(36)
        .height(4)
        .borderRadius(2)
        .backgroundColor(PrototypeTokens.WHITE_A10)
        .margin({ top: 10, bottom: 6 })
      ForEach(this.keys.slice(0, MUSCLE_RANKING_TEASER_ROWS), (key: string) => {
        ReviewMuscleDetailRow({
          muscleKey: key,
          mode: this.mode,
          levels: this.levels,
          volume: this.volume
        })
      }, (key: string) => key)
      Text('查看全部 ' + this.volume.length.toString() + ' 个部位 ›')
        .fontFamily('Noto Sans SC')
        .fontSize(12)
        .fontColor(PrototypeTokens.ACCENT)
        .textAlign(TextAlign.Center)
        .width('100%')
        .padding({ top: 4, bottom: 2 })
    }
    .width('100%')
    .margin({ top: 6 })
    .onClick(() => {
      this.onOpen()
    })
  }
}

/**
 * 展开态：屏幕底部抽屉（父组件 `bindSheet` 半模态）的内容，列出完整排行。
 *
 * 列完整 18 个而非仅「剩余 15 个」：只列剩余会让列表从第 4 名开始、失去上下文。
 */
@Component
export struct ReviewMuscleRankingSheet {
  @Prop keys: string[] = []
  @Prop mode: string = 'balance'
  @Prop levels: number[] = []
  @Prop volume: number[] = []
  /** 副标题（三种模式同一口径由父组件的 `muscleMeta()` 给出）。 */
  @Prop meta: string = ''

  build() {
    Column() {
      Row() {
        Text('肌群排行')
          .fontFamily('Noto Sans SC')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
        Text(this.meta)
          .fontFamily('Noto Sans SC')
          .fontSize(11)
          .fontColor(REVIEW_LABEL3)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Bottom)
      .padding({ left: 16.3, right: 16.3, top: 8, bottom: 8 })

      List() {
        ForEach(this.keys, (key: string) => {
          ListItem() {
            ReviewMuscleDetailRow({
              muscleKey: key,
              mode: this.mode,
              levels: this.levels,
              volume: this.volume
            })
          }
        }, (key: string) => key)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)

      Text('完整 ' + this.volume.length.toString() + ' 个部位 · 按当前模式的数值从高到低')
        .fontFamily('Noto Sans SC')
        .fontSize(11)
        .fontColor(REVIEW_LABEL3)
        .width('100%')
        .padding({ left: 16.3, right: 16.3, top: 8, bottom: 16.3 })
    }
    .width('100%')
    .height('100%')
  }
}
