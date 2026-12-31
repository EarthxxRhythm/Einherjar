/**
 * PlanGroupFComponents —— F 封面绘制（渐变 + 杠铃片环）与 E2 周历大格选择器。
 *
 * 规格真源：F-deep-spec.md。封面无数字水印、无 chips，只保留杠铃片；
 * 选择器每格只有星期 + 部位（无日期、无执行状态、无标记图形），
 * 选中整格 accent 实心深字，今天只转星期字，休息格不可选。
 * 几何/标签纯函数在 PlanGroupFModel.ets，本文件只负责画与手势。
 */
import { MotionTokens } from '../../../common/styles/DesignTokens'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'
import { NavMotionGuard } from '../../../common/utils/NavMotionGuard'
import {
  CoverPalette,
  WeekPickerCell,
  clampNumber,
  coverPalette,
  dragDirectionDecision,
  nearestTrainingWeekday,
  pickerCellWidth,
  pickerMargin,
  pickerPitch,
  tapTargetWeekday,
  weekdayEn,
  weekdayZh
} from './PlanGroupFModel'

/**
 * 封面底图：coverColor 混色渐变（top .68 / mid .80 / bot .88）+ 杠铃片环
 * （环色 .50 / .72 交替）。详情大封面与列表封面条共用，环的圆心/半径由调用方按规格传入。
 * linearGradient 写法与 PlansContent 既有先例同形（angle + [color, stop] 元组数组）；
 * 颜色为运行时字符串，未经构建验证，见交付报告风险标注。
 */
@Component
export struct PlanCoverArt {
  @Prop coverColor: string = '#1E88E5'
  @Prop artHeight: number = 292
  @Prop ringCenterX: number = 318
  @Prop ringCenterY: number = 104
  @Prop ringRadiusOuter: number = 86
  @Prop ringRadiusMid: number = 64
  @Prop ringRadiusInner: number = 44
  @Prop ringStroke: number = 9
  @Prop ringDotRadius: number = 13
  @Prop ringOpacity: number = 1

  private palette(): CoverPalette {
    return coverPalette(this.coverColor)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height(this.artHeight)
        .linearGradient({
          angle: 180,
          colors: [[this.palette().top, 0], [this.palette().mid, 0.55], [this.palette().bot, 1]]
        })
      // 杠铃片：三环 + 中心点，纯绘制，无水印无 chips。
      Circle()
        .width(this.ringRadiusOuter * 2)
        .height(this.ringRadiusOuter * 2)
        .fillOpacity(0)
        .stroke(this.palette().ringLight)
        .strokeWidth(this.ringStroke)
        .opacity(this.ringOpacity)
        .offset({ x: this.ringCenterX - this.ringRadiusOuter, y: this.ringCenterY - this.ringRadiusOuter })
      Circle()
        .width(this.ringRadiusMid * 2)
        .height(this.ringRadiusMid * 2)
        .fillOpacity(0)
        .stroke(this.palette().ringLight)
        .strokeWidth(this.ringStroke)
        .opacity(this.ringOpacity)
        .offset({ x: this.ringCenterX - this.ringRadiusMid, y: this.ringCenterY - this.ringRadiusMid })
      Circle()
        .width(this.ringRadiusInner * 2)
        .height(this.ringRadiusInner * 2)
        .fillOpacity(0)
        .stroke(this.palette().ringDeep)
        .strokeWidth(this.ringStroke)
        .opacity(this.ringOpacity)
        .offset({ x: this.ringCenterX - this.ringRadiusInner, y: this.ringCenterY - this.ringRadiusInner })
      Circle()
        .width(this.ringDotRadius * 2)
        .height(this.ringDotRadius * 2)
        .fill(this.palette().ringDeep)
        .opacity(this.ringOpacity)
        .offset({ x: this.ringCenterX - this.ringDotRadius, y: this.ringCenterY - this.ringDotRadius })
    }
    .width('100%')
    .height(this.artHeight)
    .clip(true)
  }
}

/**
 * E2 周历大格选择器：7 格横排，格高 80 圆角 16，格间隙 6；
 * 边距 m（≥360 屏 16 / <360 屏 6），pitch = (W−2m)/7，格宽 pitch−6，
 * 热区 pitch×80（320 宽 pitch 恰 44.0）。
 *
 * 交互：点训练格切换，休息格点按无反应；横拖跟手、松手落最近训练格，
 * 拖过休息格可穿越不可落位，拖动中整块 accent 实心块滑动（块上为最近
 * 训练格的星期+部位深色字），落位后才回调切换；方向锁定（位移 >10 且
 * |dx| > |dy|×1.2 锁横拖，否则释放纵滚）；减动效时实心块不跟手、
 * 直接落在最近训练格（120ms 淡入），无滑动。
 * 手势走 onTouch 差分（与 SegmentedPill / BottomTabBar 同先例），不用 PanGesture。
 */
@Component
export struct PlanDayPicker {
  @Prop cells: WeekPickerCell[] = []
  /** 当前选中格的星期下标（0=周一）；三分化同一训练日两格靠此区分。 */
  @Prop selectedWeekday: number = -1
  @Prop isEnglish: boolean = false
  @Prop screenWidth: number = 414
  onSelect?: (weekdayIndex: number) => void

  @State private dragging: boolean = false
  @State private settling: boolean = false
  @State private dragCenterX: number = 0
  @State private nearestWeekday: number = -1

  private touchActive: boolean = false
  private startX: number = 0
  private startY: number = 0
  /** 0 未决 / 1 横拖锁定 / 2 纵滚释放（见 dragDirectionDecision）。 */
  private decision: number = 0
  private suppressClick: boolean = false
  private settleTimer: number = -1

  aboutToDisappear(): void {
    if (this.settleTimer >= 0) {
      clearTimeout(this.settleTimer)
      this.settleTimer = -1
    }
  }

  private pitch(): number {
    return pickerPitch(this.screenWidth)
  }

  private cellWidth(): number {
    return pickerCellWidth(this.screenWidth)
  }

  private containerWidth(): number {
    const width: number = this.screenWidth > 0 ? this.screenWidth : 414
    return width - pickerMargin(width) * 2
  }

  private reduced(): boolean {
    return NavMotionGuard.reduceMotion
  }

  private isSelected(cell: WeekPickerCell): boolean {
    return !this.dragging && !this.settling && cell.weekdayIndex === this.selectedWeekday && !cell.isRest
  }

  private weekdayText(cell: WeekPickerCell): string {
    return this.isEnglish ? weekdayEn(cell.weekdayIndex) : weekdayZh(cell.weekdayIndex)
  }

  private partText(cell: WeekPickerCell): string {
    return this.isEnglish ? cell.partEn : cell.partZh
  }

  private partFontSize(cell: WeekPickerCell): number {
    if (this.isEnglish) {
      // 英文部位 13，窄格自动缩至 11 下限（Push1/Chest 等五字符）。
      if (this.partText(cell).length >= 5 && this.cellWidth() < 42) {
        return 11
      }
      return 13
    }
    // 两字部位（上A/胸1）15.5，单字 19。
    return cell.partZh.length >= 2 ? 15.5 : 19
  }

  private accessibilityLabel(cell: WeekPickerCell): string {
    if (this.isEnglish) {
      if (cell.isRest) {
        return weekdayEn(cell.weekdayIndex) + ' Rest'
      }
      let label: string = weekdayEn(cell.weekdayIndex) + ' ' + cell.fullEn
      if (cell.round > 1 || this.hasMultipleRounds(cell)) {
        label = label + ' round ' + cell.round.toString()
      }
      if (cell.isToday) {
        label = label + ', today'
      }
      label = label + (cell.weekdayIndex === this.selectedWeekday ? ', selected' : ', not selected')
      return label
    }
    if (cell.isRest) {
      return weekdayZh(cell.weekdayIndex) + ' 休息'
    }
    let label: string = weekdayZh(cell.weekdayIndex) + ' ' + cell.fullZh
    if (cell.round > 1 || this.hasMultipleRounds(cell)) {
      label = label + ' 第' + cell.round.toString() + '轮'
    }
    if (cell.isToday) {
      label = label + '，今天'
    }
    label = label + (cell.weekdayIndex === this.selectedWeekday ? '，已选中' : '，未选中')
    return label
  }

  private hasMultipleRounds(cell: WeekPickerCell): boolean {
    let count: number = 0
    for (let index = 0; index < this.cells.length; index++) {
      if (this.cells[index].dayIndex === cell.dayIndex && !this.cells[index].isRest) {
        count++
      }
    }
    return count > 1
  }

  private notifySelect(weekdayIndex: number): void {
    if (weekdayIndex < 0 || weekdayIndex >= this.cells.length) {
      return
    }
    if (this.cells[weekdayIndex].isRest) {
      return
    }
    if (this.onSelect !== undefined) {
      this.onSelect(weekdayIndex)
    }
  }

  private touchX(event: TouchEvent): number {
    const points: TouchObject[] = event.type === TouchType.Up && event.changedTouches.length > 0
      ? event.changedTouches : event.touches
    return points.length > 0 ? points[0].x : -1
  }

  private touchY(event: TouchEvent): number {
    const points: TouchObject[] = event.type === TouchType.Up && event.changedTouches.length > 0
      ? event.changedTouches : event.touches
    return points.length > 0 ? points[0].y : -1
  }

  private resetDrag(): void {
    this.touchActive = false
    this.dragging = false
    this.settling = false
    this.decision = 0
    this.nearestWeekday = -1
  }

  private handleTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      const x: number = this.touchX(event)
      const y: number = this.touchY(event)
      if (x < 0) {
        return
      }
      this.touchActive = true
      this.decision = 0
      this.startX = x
      this.startY = y
      this.dragCenterX = x
    } else if (event.type === TouchType.Move) {
      if (!this.touchActive || this.settling) {
        return
      }
      const x: number = this.touchX(event)
      const y: number = this.touchY(event)
      if (x < 0) {
        return
      }
      if (this.decision === 0) {
        this.decision = dragDirectionDecision(x - this.startX, y - this.startY)
        if (this.decision === 1) {
          this.dragging = true
        }
      }
      if (this.decision === 1) {
        this.dragCenterX = x
        this.nearestWeekday = nearestTrainingWeekday(this.cells, x, this.pitch(), this.cellWidth())
      }
    } else if (event.type === TouchType.Up) {
      if (!this.touchActive) {
        return
      }
      const x: number = this.touchX(event)
      const wasDragging: boolean = this.dragging
      const decision: number = this.decision
      if (wasDragging) {
        // 拖动松手：落最近训练格（休息格不可落位），落位后才切换列表。
        const target: number = nearestTrainingWeekday(this.cells, x >= 0 ? x : this.dragCenterX, this.pitch(), this.cellWidth())
        this.suppressClick = true
        setTimeout(() => {
          this.suppressClick = false
        }, 300)
        if (target < 0 || this.reduced()) {
          this.resetDrag()
          this.notifySelect(target)
          return
        }
        // 实心块先滑到目标格（弹簧），到位再提交，避免选中格瞬移。
        this.settling = true
        this.nearestWeekday = target
        this.dragCenterX = target * this.pitch() + this.pitch() / 2
        if (this.settleTimer >= 0) {
          clearTimeout(this.settleTimer)
        }
        this.settleTimer = setTimeout(() => {
          this.settleTimer = -1
          this.resetDrag()
          this.notifySelect(target)
        }, 180)
        return
      }
      this.resetDrag()
      if (decision === 2 || x < 0) {
        // 纵滚释放或坐标缺失：不选。
        return
      }
      // 点按：热区按 pitch 切分（含格间隙），休息格/当前格无反应；
      // 传最新 selectedWeekday，选别天后点回周一可选中（与安卓同口径）。
      this.notifySelect(tapTargetWeekday(this.cells, x, this.pitch(), this.selectedWeekday))
    } else if (event.type === TouchType.Cancel) {
      if (this.settleTimer >= 0) {
        clearTimeout(this.settleTimer)
        this.settleTimer = -1
      }
      this.resetDrag()
    }
  }

  private blockOffsetX(): number {
    if (this.reduced() && this.nearestWeekday >= 0) {
      // 减动效：实心块不跟手，直接落在最近训练格。
      return this.nearestWeekday * this.pitch() + 3
    }
    return clampNumber(this.dragCenterX - this.cellWidth() / 2, 3, this.pitch() * 6 + 3)
  }

  private blockCell(): WeekPickerCell | undefined {
    if (this.nearestWeekday < 0 || this.nearestWeekday >= this.cells.length) {
      return undefined
    }
    return this.cells[this.nearestWeekday]
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      ForEach(this.cells, (cell: WeekPickerCell) => {
        this.cellView(cell)
      }, (cell: WeekPickerCell) => cell.weekdayIndex.toString() + '-' + cell.dayIndex.toString())

      if ((this.dragging || this.settling) && this.blockCell() !== undefined) {
        this.dragBlock(this.blockCell() as WeekPickerCell)
      }
    }
    .width(this.containerWidth())
    .height(80)
    .onTouch((event: TouchEvent) => {
      this.handleTouch(event)
    })
  }

  /** 格内两行：星期中心 y+23、部位中心 y+55（padding 12 + 行高 22/36 推导）。 */
  @Builder
  private cellTexts(cell: WeekPickerCell, selected: boolean) {
    Text(this.weekdayText(cell))
      .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
      .fontSize(this.isEnglish ? 10 : 11)
      .fontWeight(selected || cell.isToday ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(selected ? '#143C28' : (cell.isToday ? PrototypeTokens.ACCENT : '#969696'))
      .textAlign(TextAlign.Center)
      .width('100%')
      .height(22)
      .lineHeight(22)
      .maxLines(1)
    Text(this.partText(cell))
      .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
      .fontSize(this.partFontSize(cell))
      .fontWeight(cell.isRest && !selected ? FontWeight.Normal : FontWeight.Bold)
      .fontColor(selected ? '#07100B' : (cell.isRest ? '#787878' : '#F5F5F5'))
      .textAlign(TextAlign.Center)
      .width('100%')
      .height(36)
      .lineHeight(36)
      .maxLines(1)
      .margin({ top: 3 })
  }

  @Builder
  private cellView(cell: WeekPickerCell) {
    Column() {
      this.cellTexts(cell, this.isSelected(cell))
    }
    .width(this.cellWidth())
    .height(80)
    .padding({ top: 12 })
    .borderRadius(16)
    .backgroundColor(this.isSelected(cell)
      ? PrototypeTokens.ACCENT
      : (cell.isRest ? '#1A1A1A' : '#1F1F1F'))
    .offset({ x: cell.weekdayIndex * this.pitch() + 3, y: 0 })
    .accessibilityText(this.accessibilityLabel(cell))
    .onClick(() => {
      // 读屏激活走 onClick；触摸点按已在 onTouch 提交，重复提交同格无副作用，
      // 拖动落位后的 click 由 suppressClick 吃掉，避免改选手指下方的格。
      if (!this.suppressClick) {
        this.notifySelect(cell.weekdayIndex)
      }
    })
  }

  @Builder
  private dragBlock(cell: WeekPickerCell) {
    Column() {
      this.cellTexts(cell, true)
    }
    .width(this.cellWidth())
    .height(80)
    .padding({ top: 12 })
    .borderRadius(16)
    .backgroundColor(PrototypeTokens.ACCENT)
    .offset({ x: this.blockOffsetX(), y: 0 })
    .animation(this.settling
      ? { curve: MotionTokens.SPRING_SEG_SLIDE }
      : { duration: this.reduced() ? 120 : 0, curve: MotionTokens.EASE_MOTION })
  }
}

/**
 * 字符串资源键（按 plan id + 训练日序号，base/zh_CN/en_US 三套同步）。
 * 模板 name/targetAudience/dayLabel 只有中文，英文靠资源键，不做运行时翻译。
 */
export function planNameResource(planId: string): Resource {
  if (planId === 'preset_upper_lower') {
    return $r('app.string.plan_group_name_upper_lower')
  }
  if (planId === 'preset_ppl') {
    return $r('app.string.plan_group_name_ppl')
  }
  if (planId === 'preset_split_4') {
    return $r('app.string.plan_group_name_split_4')
  }
  if (planId === 'preset_bro_split') {
    return $r('app.string.plan_group_name_bro_split')
  }
  return $r('app.string.plan_group_title')
}

export function audienceResource(planId: string): Resource {
  if (planId === 'preset_upper_lower') {
    return $r('app.string.plan_group_audience_upper_lower')
  }
  if (planId === 'preset_ppl') {
    return $r('app.string.plan_group_audience_ppl')
  }
  if (planId === 'preset_bro_split') {
    return $r('app.string.plan_group_audience_bro_split')
  }
  return $r('app.string.plan_group_audience_split_4')
}

export function dayTitleResource(planId: string, dayIndex: number): Resource {
  if (planId === 'preset_upper_lower') {
    if (dayIndex === 0) {
      return $r('app.string.plan_group_day_upper_lower_1')
    }
    if (dayIndex === 1) {
      return $r('app.string.plan_group_day_upper_lower_2')
    }
    if (dayIndex === 2) {
      return $r('app.string.plan_group_day_upper_lower_3')
    }
    return $r('app.string.plan_group_day_upper_lower_4')
  }
  if (planId === 'preset_ppl') {
    if (dayIndex === 0) {
      return $r('app.string.plan_group_day_ppl_1')
    }
    if (dayIndex === 1) {
      return $r('app.string.plan_group_day_ppl_2')
    }
    return $r('app.string.plan_group_day_ppl_3')
  }
  if (planId === 'preset_bro_split') {
    if (dayIndex === 0) {
      return $r('app.string.plan_group_day_bro_split_1')
    }
    if (dayIndex === 1) {
      return $r('app.string.plan_group_day_bro_split_2')
    }
    if (dayIndex === 2) {
      return $r('app.string.plan_group_day_bro_split_3')
    }
    if (dayIndex === 3) {
      return $r('app.string.plan_group_day_bro_split_4')
    }
    return $r('app.string.plan_group_day_bro_split_5')
  }
  if (dayIndex === 0) {
    return $r('app.string.plan_group_day_split_4_1')
  }
  if (dayIndex === 1) {
    return $r('app.string.plan_group_day_split_4_2')
  }
  if (dayIndex === 2) {
    return $r('app.string.plan_group_day_split_4_3')
  }
  return $r('app.string.plan_group_day_split_4_4')
}
