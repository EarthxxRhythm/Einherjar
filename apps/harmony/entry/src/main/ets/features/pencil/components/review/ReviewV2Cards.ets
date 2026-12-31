/**
 * ReviewV2Cards —— 回顾页一期新卡：B 周期结论 / D 计划执行 / A 进步叙事。
 *
 * 顺序与窗口口径（双端统一）：周/月透镜管辖 B 结论 / D 计划执行（周 7 节点、
 * 月按周拆轴）两张周期卡；
 * A 恒为近 90 天 PR + 累计里程碑等状态型卡不随透镜。卡面不加
 * 窗口/meta 解释小字（2026-12-27），只留数据标签与行动引导。
 * 聚合全在 ReviewV2Service 纯函数，本文件只渲染；空态不显示假数据。
 * 表面走设计系统 v2 四级（卡/块/内嵌），结构不描边，行分隔用发丝线。
 */
import { ColorTokens, RadiusTokens } from '../../../../common/styles/DesignTokens'
import { WeightUnit } from '../../../../common/services/UserProfileService'
import { kgToDisplay, weightUnitLabel } from '../../../../common/utils/WeightUtils'
import ReviewService from '../../../../shared/services/ReviewService'
import { PlanWeekCell, PrEvent } from '../../../../shared/services/ReviewV2Service'
import { REVIEW_LABEL3 } from './ReviewChartPalette'

/** B 本周/本月结论卡：数据生成一句话 + 次数/总时长/总容量/组完成率四指标。 */
@Component
export struct ReviewConclusionCard {
  /** ReviewV2Service.createConclusionText 的结果（缺失分句已省略）。 */
  @Prop conclusion: string = ''
  @Prop sessionCount: number = 0
  @Prop durationMinutes: number = 0
  @Prop volumeKgReps: number = 0
  @Prop completionRate: number = 0
  @Prop hasCompletion: boolean = false

  @Builder
  private metricTile(label: string, value: string, unit: string) {
    Column({ space: 4 }) {
      Text(label)
        .fontFamily('Noto Sans SC')
        .fontSize(10.9)
        .fontColor(REVIEW_LABEL3)
      Row({ space: 2 }) {
        Text(value)
          .fontFamily('Inter')
          .fontSize(19)
          .lineHeight(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(ColorTokens.TEXT_PRIMARY)
        if (unit.length > 0) {
          Text(unit)
            .fontFamily('Noto Sans SC')
            .fontSize(10.9)
            .fontColor(ColorTokens.ACCENT_PRIMARY)
        }
      }
      .alignItems(VerticalAlign.Bottom)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .padding(12)
    .backgroundColor(ColorTokens.SURFACE_LEVEL_BLOCK)
    .borderRadius(RadiusTokens.LG)
  }

  build() {
    Column({ space: 12 }) {
      Text(this.conclusion)
        .fontFamily('Noto Sans SC')
        .fontSize(19)
        .lineHeight(25)
        .fontWeight(FontWeight.Bold)
        .fontColor(ColorTokens.TEXT_PRIMARY)
        .width('100%')
      // 指标行恒显示（与安卓一致）：无历史空态也是真实的 0 次 / 0 分钟 /
      // 0 吨 + 完成率「—」，不隐藏、不冒充；空态只体现在结论句文案。
      Row({ space: 8 }) {
        this.metricTile('次数', this.sessionCount.toString(), '次')
        this.metricTile('总时长', this.durationMinutes.toString(), '分钟')
        this.metricTile('总容量', ReviewService.formatVolumeTons(this.volumeKgReps), '')
        this.metricTile('组完成率',
          this.hasCompletion ? this.completionRate.toString() : '—',
          this.hasCompletion ? '%' : '')
      }
      .width('100%')
    }
    .width('100%')
    .padding(16.3)
    .backgroundColor(ColorTokens.SURFACE_LEVEL_CARD)
    .borderRadius(RadiusTokens.CARD_MD)
  }
}

/**
 * D 计划执行卡（随透镜，候选 C 时间轴）：标题 + 计划名 + 时间轴本身，
 * 卡面不出现完成率数字/分数/进度条（2026-12-27 用户定版）。
 * 周模式一条轴 7 节点（周一至周日）；月模式按周拆轴，每行横线 + 7 节点位，
 * 行距 46（行高 32 + 间距 14），首行按周一对齐补空白位。
 * 节点几何（双端逐值）：格宽 44、SpaceBetween 等距，首/末节点中心距
 * 内容边 22（距卡边 38.3，候选稿 38）；横线高 2、两端对齐首末节点中心。
 * 计划日大节点半径周 12 / 月 10，非计划日小点，状态色见 DesignTokens
 * PLAN_TIMELINE_*；今天计划日未练 = 空心 accent 环（待完成），不算未练。
 * 无计划 / 未到期在标题下留现有引导句、轴保留真实训练点；
 * 无训练日引导句留页脚。数据口径全在 ReviewV2Service，本卡只渲染。
 */
@Component
export struct ReviewPlanWeekCard {
  @Prop planName: string = ''
  @Prop hasPlan: boolean = false
  /** true = 月模式（cells 为本月全部日期）；false = 周模式（7 格）。 */
  @Prop isMonth: boolean = false
  @Prop cells: PlanWeekCell[] = []

  private cellAccessibility(cell: PlanWeekCell): string {
    const dayText: string = '周' + cell.weekdayLabel + ' ' + cell.dayOfMonth.toString() + '日'
    if (cell.state === 'done') {
      return dayText + '，计划日，已按计划完成'
    }
    if (cell.state === 'trainedOffPlan') {
      return dayText + '，计划日，有训练但非本计划'
    }
    if (cell.state === 'missed') {
      return dayText + '，计划日，未练'
    }
    if (cell.state === 'plannedFuture') {
      return dayText + '，计划日，未到期'
    }
    if (cell.state === 'extra') {
      return dayText + '，非计划日，有训练'
    }
    return dayText + '，非计划日，无训练'
  }

  private hasPlannedCell(): boolean {
    for (let index = 0; index < this.cells.length; index++) {
      if (this.cells[index].isPlanned) {
        return true
      }
    }
    return false
  }

  /**
   * 是否已有已到期计划日（含今天）：与 ReviewV2Service 的
   * completionRate >= 0 等价（分母 = 已到期计划日），只决定
   * 「计划日还没到」引导句显隐，卡面不显示完成率数字。
   */
  private hasElapsedPlannedCell(): boolean {
    for (let index = 0; index < this.cells.length; index++) {
      if (this.cells[index].isPlanned && !this.cells[index].isFuture) {
        return true
      }
    }
    return false
  }

  /**
   * 月模式按周拆轴：首行按周一对齐在 1 日前补空白位（state='blank'），
   * 尾行补齐到整行。空白位只占节点位不渲染节点与标签，横线照常贯通。
   */
  private monthRows(): PlanWeekCell[][] {
    const rows: PlanWeekCell[][] = []
    if (this.cells.length === 0) {
      return rows
    }
    const weekdayOrder: string[] = ['一', '二', '三', '四', '五', '六', '日']
    const leadingBlanks: number = weekdayOrder.indexOf(this.cells[0].weekdayLabel)
    const flat: PlanWeekCell[] = []
    for (let index = 0; index < leadingBlanks; index++) {
      const blank: PlanWeekCell = {
        weekdayLabel: '', dayOfMonth: 0, isPlanned: false, isToday: false,
        isFuture: false, hasSession: false, hasPlanSession: false, state: 'blank'
      }
      flat.push(blank)
    }
    for (let index = 0; index < this.cells.length; index++) {
      flat.push(this.cells[index])
    }
    while (flat.length % 7 !== 0) {
      const blank: PlanWeekCell = {
        weekdayLabel: '', dayOfMonth: 0, isPlanned: false, isToday: false,
        isFuture: false, hasSession: false, hasPlanSession: false, state: 'blank'
      }
      flat.push(blank)
    }
    for (let rowStart = 0; rowStart < flat.length; rowStart += 7) {
      rows.push(flat.slice(rowStart, rowStart + 7))
    }
    return rows
  }

  /** 标题下引导句：无计划 / 计划日未到期；其余为空（卡面无解释小字）。 */
  private guideText(): string {
    if (!this.hasPlan) {
      return '启用计划后核对执行。'
    }
    if (this.hasPlannedCell() && !this.hasElapsedPlannedCell()) {
      return '计划日还没到'
    }
    return ''
  }

  /**
   * 单个节点（居中于轴带）：计划日大节点直径周 24 / 月 20，
   * 非计划日小点直径 extra 周 7.2 / 月 6.4、rest 周 4 / 月 3.6。
   */
  @Builder
  private timelineNode(cell: PlanWeekCell) {
    if (cell.state === 'done') {
      Column() {
        Text('✓')
          .fontFamily('Inter')
          .fontSize(this.isMonth ? 11 : 13)
          .lineHeight(this.isMonth ? 11 : 13)
          .fontWeight(FontWeight.Bold)
          .fontColor(ColorTokens.BUTTON_ON_PRIMARY)
      }
      .width(this.isMonth ? 20 : 24)
      .height(this.isMonth ? 20 : 24)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(ColorTokens.ACCENT_PRIMARY)
      .borderRadius(999)
    } else if (cell.state === 'missed' && !cell.isToday) {
      Column() {
        Row()
          .width(6.8)
          .height(6.8)
          .borderRadius(999)
          .backgroundColor(ColorTokens.PLAN_TIMELINE_MISSED_CENTER)
      }
      .width(this.isMonth ? 20 : 24)
      .height(this.isMonth ? 20 : 24)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(ColorTokens.PLAN_TIMELINE_MISSED)
      .borderRadius(999)
    } else if (cell.state === 'trainedOffPlan') {
      Column() {
        Row()
          .width(7.2)
          .height(7.2)
          .borderRadius(999)
          .backgroundColor(ColorTokens.ACCENT_PRIMARY)
      }
      .width(this.isMonth ? 20 : 24)
      .height(this.isMonth ? 20 : 24)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(ColorTokens.PLAN_TIMELINE_OFF_PLAN)
      .borderRadius(999)
    } else if (cell.state === 'plannedFuture' || cell.state === 'missed') {
      // 未到期计划日灰环；今天计划日未练（missed + isToday）accent 环空心待完成。
      Column()
        .width(this.isMonth ? 20 : 24)
        .height(this.isMonth ? 20 : 24)
        .backgroundColor(ColorTokens.SURFACE_LEVEL_BLOCK)
        .borderRadius(999)
        .border({
          width: 1.8,
          color: cell.isToday ? ColorTokens.ACCENT_PRIMARY : ColorTokens.PLAN_TIMELINE_LABEL
        })
    } else if (cell.state === 'extra') {
      Row()
        .width(this.isMonth ? 6.4 : 7.2)
        .height(this.isMonth ? 6.4 : 7.2)
        .borderRadius(999)
        .backgroundColor(ColorTokens.ACCENT_PRIMARY)
    } else {
      Row()
        .width(this.isMonth ? 3.6 : 4)
        .height(this.isMonth ? 3.6 : 4)
        .borderRadius(999)
        .backgroundColor(ColorTokens.PLAN_TIMELINE_REST_DOT)
    }
  }

  /**
   * 一条时间轴行：横线（高 2、两端对齐首末节点中心）垫底，
   * 7 格等距节点 + 节点下标签（周星期字 11 / 月日期数字 9，
   * 今天 accent 粗体、其余白 45%）。读屏区域按格扩展（格宽 44）。
   */
  @Builder
  private timelineRow(rowCells: PlanWeekCell[]) {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        Row()
          .layoutWeight(1)
          .height(2)
          .borderRadius(1)
          .backgroundColor(ColorTokens.PLAN_TIMELINE_LINE)
      }
      .width('100%')
      .padding({ left: 22, right: 22, top: this.isMonth ? 9 : 11 })

      Row() {
        ForEach(rowCells, (cell: PlanWeekCell) => {
          if (cell.state === 'blank') {
            Column()
              .width(44)
              .height(this.isMonth ? 32 : 40)
          } else {
            Column() {
              Column() {
                this.timelineNode(cell)
              }
              .width(44)
              .height(this.isMonth ? 20 : 24)
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              Text(this.isMonth ? cell.dayOfMonth.toString() : cell.weekdayLabel)
                .fontFamily(this.isMonth ? 'Inter' : 'Noto Sans SC')
                .fontSize(this.isMonth ? 9 : 11)
                .lineHeight(this.isMonth ? 12 : 14)
                .fontWeight(cell.isToday ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(cell.isToday ?
                  ColorTokens.ACCENT_PRIMARY : ColorTokens.PLAN_TIMELINE_LABEL)
                .margin({ top: this.isMonth ? 0 : 2 })
            }
            .width(44)
            .height(this.isMonth ? 32 : 40)
            .alignItems(HorizontalAlign.Center)
            .accessibilityText(this.cellAccessibility(cell))
          }
        }, (cell: PlanWeekCell, cellIndex: number) => cellIndex.toString())
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
    }
    .width('100%')
  }

  build() {
    Column() {
      Row() {
        Text('计划执行')
          .fontFamily('Noto Sans SC')
          .fontSize(16)
          .lineHeight(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(ColorTokens.TEXT_PRIMARY)
        if (this.hasPlan && this.planName.length > 0) {
          Text(this.planName)
            .fontFamily('Noto Sans SC')
            .fontSize(12)
            .lineHeight(16)
            .fontColor(ColorTokens.PLAN_TIMELINE_LABEL)
            .layoutWeight(1)
            .margin({ left: 12 })
            .textAlign(TextAlign.End)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .margin({ bottom: 12 })

      if (this.guideText().length > 0) {
        Text(this.guideText())
          .fontFamily('Noto Sans SC')
          .fontSize(12.5)
          .lineHeight(18)
          .fontColor(ColorTokens.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: 12 })
      }

      if (this.cells.length > 0) {
        if (this.isMonth) {
          Column({ space: 14 }) {
            ForEach(this.monthRows(), (row: PlanWeekCell[]) => {
              this.timelineRow(row)
            }, (row: PlanWeekCell[], rowIndex: number) => rowIndex.toString())
          }
          .width('100%')
        } else {
          this.timelineRow(this.cells)
        }
      }

      if (this.hasPlan && !this.hasPlannedCell()) {
        Text('当前计划未设置训练日。')
          .fontFamily('Noto Sans SC')
          .fontSize(11.5)
          .lineHeight(16)
          .fontColor(REVIEW_LABEL3)
          .width('100%')
          .margin({ top: 10 })
      }
    }
    .width('100%')
    .padding(16.3)
    .backgroundColor(ColorTokens.SURFACE_LEVEL_CARD)
    .borderRadius(RadiusTokens.CARD_MD)
  }
}

/** A 进步叙事卡：近 90 天 PR 突破时间线 + 累计里程碑。 */
@Component
export struct ReviewProgressCard {
  @Prop events: PrEvent[] = []
  @Prop totalVolumeKgReps: number = 0
  @Prop totalSessions: number = 0
  @Prop totalReps: number = 0
  @Prop hasReps: boolean = false
  @Prop displayUnit: WeightUnit = 'kg'
  @Prop hasHistory: boolean = false

  private weightText(kg: number): string {
    const value: number = kgToDisplay(kg, this.displayUnit)
    const rounded: number = Math.round(value * 10) / 10
    return rounded.toString() + ' ' + weightUnitLabel(this.displayUnit)
  }

  private eventDetail(event: PrEvent): string {
    if (event.kind === 'both') {
      return 'e1RM ' + this.weightText(event.e1rmKg) + '（原 ' + this.weightText(event.previousE1rmKg) +
        '）· 最大重量 ' + this.weightText(event.weightKg) + '（原 ' +
        this.weightText(event.previousWeightKg) + '）'
    }
    if (event.kind === 'weight') {
      return '最大重量 ' + this.weightText(event.weightKg) + '（原 ' +
        this.weightText(event.previousWeightKg) + '）'
    }
    return 'e1RM ' + this.weightText(event.e1rmKg) + '（原 ' + this.weightText(event.previousE1rmKg) + '）'
  }

  @Builder
  private milestoneTile(label: string, value: string) {
    Column({ space: 3 }) {
      Text(value)
        .fontFamily('Inter')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(ColorTokens.TEXT_PRIMARY)
      Text(label)
        .fontFamily('Noto Sans SC')
        .fontSize(10.9)
        .fontColor(REVIEW_LABEL3)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        Text('进步叙事')
          .fontFamily('Noto Sans SC')
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(ColorTokens.TEXT_PRIMARY)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Bottom)
      .margin({ bottom: 8 })

      if (this.events.length === 0) {
        Text(this.hasHistory ? '还没有新的个人纪录。' : '完成训练后记录 PR 突破。')
          .fontFamily('Noto Sans SC')
          .fontSize(12.5)
          .lineHeight(18)
          .fontColor(ColorTokens.TEXT_SECONDARY)
          .width('100%')
          .padding({ top: 4, bottom: 4 })
      } else {
        ForEach(this.events, (event: PrEvent, index: number) => {
          Row({ space: 10 }) {
            Column() {
              Row()
                .width(9)
                .height(9)
                .borderRadius(999)
                .backgroundColor(ColorTokens.ACCENT_PRIMARY)
                .margin({ top: 5 })
              if (index < this.events.length - 1) {
                Row()
                  .width(1)
                  .layoutWeight(1)
                  .backgroundColor(ColorTokens.DIVIDER_V2)
                  .margin({ top: 4 })
              }
            }
            .width(9)
            .alignItems(HorizontalAlign.Center)
            Column({ space: 3 }) {
              Row() {
                Text(event.exerciseName)
                  .fontFamily('Noto Sans SC')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ColorTokens.TEXT_PRIMARY)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(event.dateText)
                  .fontFamily('Noto Sans SC')
                  .fontSize(11)
                  .fontColor(REVIEW_LABEL3)
              }
              .width('100%')
              Text(this.eventDetail(event))
                .fontFamily('Noto Sans SC')
                .fontSize(12)
                .fontColor(ColorTokens.TEXT_SECONDARY)
                .width('100%')
            }
            .layoutWeight(1)
            .padding({ top: 6, bottom: 6 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }, (event: PrEvent) => event.exerciseId + event.startedAt.toString())
      }

      Row()
        .width('100%')
        .height(1)
        .backgroundColor(ColorTokens.DIVIDER_V2)
        .margin({ top: 10, bottom: 12 })

      Row({ space: 8 }) {
        this.milestoneTile('累计容量', ReviewService.formatVolumeTons(this.totalVolumeKgReps))
        this.milestoneTile('累计训练', this.totalSessions.toString() + ' 次')
        this.milestoneTile('总次数',
          this.hasReps ? this.totalReps.toString() + ' 次' : '—')
      }
      .width('100%')
    }
    .width('100%')
    .padding(16.3)
    .backgroundColor(ColorTokens.SURFACE_LEVEL_CARD)
    .borderRadius(RadiusTokens.CARD_MD)
  }
}
