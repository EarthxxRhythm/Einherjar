/**
 * ReviewMuscleRanking —— 肌群状态卡的下半部：欠练 Top3 与点选部位详情行。
 *
 * 一期改造简化：旧「前3排行 + 抽屉全18排行 + 三模式档位词」删除（疲劳/力量
 * 是同一份组数换词）。现在只有一个真口径——距上次训练天数 + 近4周加权组数
 * （primary 1 / secondary 0.5、排除热身，聚合在 ReviewV2Service）：
 * Top3 按粗肌群欠练排序，点选详情按身体图部位，两处同口径。
 * 文件名沿用旧名以免无谓的删除/新建 churn，内容已与排行无关。
 */
import { ColorTokens, RadiusTokens } from '../../../../common/styles/DesignTokens'
import { MuscleGroupStatus } from '../../../../shared/services/ReviewV2Service'
import { REVIEW_LABEL3 } from './ReviewChartPalette'

/** 天数文案：-1 未练过 / 0 今天练过 / N 天没练。 */
export function muscleDaysText(daysSince: number): string {
  if (daysSince < 0) {
    return '未练过'
  }
  if (daysSince === 0) {
    return '今天练过'
  }
  return daysSince.toString() + ' 天没练'
}

/** 加权组数文案：整数不带小数，0.5 步进保留一位。 */
export function weightedSetsText(weightedSets: number): string {
  const rounded: number = Math.round(weightedSets * 10) / 10
  return rounded.toString() + ' 组'
}

/** 欠练 Top3（粗肌群，已按欠练程度降序传入，只取前三）。 */
@Component
export struct ReviewNeglectedTop3 {
  @Prop groups: MuscleGroupStatus[] = []

  build() {
    Column({ space: 2 }) {
      Text('欠练 Top3')
        .fontFamily('Noto Sans SC')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(ColorTokens.TEXT_SECONDARY)
        .width('100%')
        .margin({ top: 12, bottom: 4 })
      ForEach(this.groups.slice(0, 3), (group: MuscleGroupStatus) => {
        Row({ space: 9 }) {
          Text(group.label)
            .fontFamily('Noto Sans SC')
            .fontSize(14)
            .fontColor(ColorTokens.TEXT_PRIMARY)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(weightedSetsText(group.weightedSets4w))
            .fontFamily('Noto Sans SC')
            .fontSize(12)
            .fontColor(REVIEW_LABEL3)
          Text(muscleDaysText(group.daysSince))
            .fontFamily('Noto Sans SC')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(group.daysSince < 0 || group.daysSince >= 8 ?
              ColorTokens.ACCENT_GOLD : ColorTokens.TEXT_SECONDARY)
            .textAlign(TextAlign.End)
            .width(76)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 12, right: 12, top: 9, bottom: 9 })
        .backgroundColor(ColorTokens.SURFACE_LEVEL_BLOCK)
        .borderRadius(RadiusTokens.LG)
      }, (group: MuscleGroupStatus) => group.muscleId)
    }
    .width('100%')
  }
}

/** 点选部位详情行：部位名 + 距上次天数 + 近4周加权组数（与 Top3 同口径）。 */
@Component
export struct ReviewMuscleDetailRow {
  @Prop label: string = ''
  @Prop daysSince: number = -1
  @Prop weightedSets4w: number = 0

  build() {
    Row({ space: 9 }) {
      Text(this.label)
        .fontFamily('Noto Sans SC')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(ColorTokens.TEXT_PRIMARY)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(weightedSetsText(this.weightedSets4w))
        .fontFamily('Noto Sans SC')
        .fontSize(12)
        .fontColor(REVIEW_LABEL3)
      Text(muscleDaysText(this.daysSince))
        .fontFamily('Noto Sans SC')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(ColorTokens.ACCENT_PRIMARY)
        .textAlign(TextAlign.End)
        .width(76)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .margin({ top: 10 })
    .backgroundColor(ColorTokens.SURFACE_LEVEL_INSET)
    .borderRadius(RadiusTokens.LG)
  }
}
