/**
 * PlanGroupFModel 设备侧用例
 *
 * 覆盖 F 封面混色公式（与 F-deep-spec 对比度表逐值）、小高度降级、
 * E2 选择器几何（320 宽 pitch 44.0）、四套真实排期的部位/轮次/英文标签、
 * 默认选中（今天训练 / 今天休息选下个训练日跨周）、拖选落位（休息格不可落位）
 * 与方向锁定判定。
 */
import { describe, it, expect } from '@ohos/hypium'
import TrainingPlanService, { PresetPlan } from '../../../main/ets/common/services/TrainingPlanService'
import ContentRepository from '../../../main/ets/shared/services/ContentRepository'
import { ExerciseContent } from '../../../main/ets/shared/models/TrainingModels'
import {
  PLAN_EXERCISE_ALIASES,
  PLAN_EXERCISE_UNRESOLVED,
  PlanExerciseContentRef,
  allPlanExercisesResolvable,
  resolvePlanExerciseId
} from '../../../main/ets/features/pencil/components/PlanExerciseAlias'
import {
  CoverPalette,
  DefaultDaySelection,
  WeekPickerCell,
  buildWeekPickerCells,
  cellIndexAtX,
  coverHeightForScreen,
  coverPalette,
  defaultDaySelection,
  dragDirectionDecision,
  exerciseRowHeightForScreen,
  mixCoverColor,
  nearestTrainingWeekday,
  partLabelZh,
  pickerCellWidth,
  pickerMargin,
  pickerPitch,
  stripWeekPrefix,
  tapTargetWeekday
} from '../../../main/ets/features/pencil/components/PlanGroupFModel'

function preset(id: string): PresetPlan {
  const plan: PresetPlan | undefined = TrainingPlanService.getPresetPlanById(id)
  if (plan === undefined) {
    throw new Error('preset not found: ' + id)
  }
  return plan
}

function partsZh(cells: WeekPickerCell[]): string {
  const labels: string[] = []
  for (let index = 0; index < cells.length; index++) {
    labels.push(cells[index].partZh)
  }
  return labels.join('/')
}

function partsEn(cells: WeekPickerCell[]): string {
  const labels: string[] = []
  for (let index = 0; index < cells.length; index++) {
    labels.push(cells[index].partEn)
  }
  return labels.join('/')
}

function contentRefs(): PlanExerciseContentRef[] {
  const contents: ExerciseContent[] = ContentRepository.getExercises()
  const refs: PlanExerciseContentRef[] = []
  for (let index = 0; index < contents.length; index++) {
    const ref: PlanExerciseContentRef = {
      exerciseId: contents[index].exerciseId,
      nameZh: contents[index].nameZh,
      aliases: contents[index].aliases
    }
    refs.push(ref)
  }
  return refs
}

function planExerciseNames(plan: PresetPlan): string[] {
  const names: string[] = []
  for (let dayIndex = 0; dayIndex < plan.days.length; dayIndex++) {
    for (let index = 0; index < plan.days[dayIndex].exercises.length; index++) {
      names.push(plan.days[dayIndex].exercises[index].name)
    }
  }
  return names
}

export default function planGroupFModelTest(): void {
  describe('PlanGroupFModel - cover palette', () => {
    it('mixes the four cover colors to the spec gradient stops', 0, () => {
      // F-deep-spec 对比度表：top .68 / mid .80 / bot .88，四套同公式。
      const two: CoverPalette = coverPalette('#43A047')
      expect(two.top).assertEqual('#203D21')
      expect(two.mid).assertEqual('#192C1A')
      expect(two.bot).assertEqual('#152016')
      const three: CoverPalette = coverPalette('#FB8C00')
      expect(three.top).assertEqual('#5B370A')
      expect(three.mid).assertEqual('#3E280C')
      expect(three.bot).assertEqual('#2B1E0D')
      const four: CoverPalette = coverPalette('#1E88E5')
      expect(four.top).assertEqual('#143653')
      expect(four.mid).assertEqual('#12273A')
      expect(four.bot).assertEqual('#111E29')
      const five: CoverPalette = coverPalette('#E53935')
      expect(five.top).assertEqual('#531C1B')
      expect(five.mid).assertEqual('#3A1717')
      expect(five.bot).assertEqual('#291414')
    })

    it('mixes ring colors at .50 and .72 and falls back on bad input', 0, () => {
      expect(mixCoverColor('#1E88E5', 0.50)).assertEqual('#164C7A')
      expect(mixCoverColor('#1E88E5', 0.72)).assertEqual('#13314B')
      expect(mixCoverColor('not-a-color', 0.68)).assertEqual('#0F0F0F')
      expect(mixCoverColor('#1E88E5', 0)).assertEqual('#1E88E5')
      expect(mixCoverColor('#1E88E5', 1)).assertEqual('#0F0F0F')
    })

    it('degrades cover and row height on small screens', 0, () => {
      expect(coverHeightForScreen(860)).assertEqual(292)
      expect(coverHeightForScreen(701)).assertEqual(292)
      expect(coverHeightForScreen(700)).assertEqual(232)
      expect(coverHeightForScreen(641)).assertEqual(232)
      expect(coverHeightForScreen(640)).assertEqual(200)
      expect(coverHeightForScreen(0)).assertEqual(292)
      expect(exerciseRowHeightForScreen(860)).assertEqual(58)
      expect(exerciseRowHeightForScreen(700)).assertEqual(54)
    })
  })

  describe('PlanGroupFModel - picker geometry', () => {
    it('keeps pitch at exactly 44 on a 320-wide screen', 0, () => {
      expect(pickerMargin(414)).assertEqual(16)
      expect(pickerMargin(360)).assertEqual(16)
      expect(pickerMargin(359)).assertEqual(6)
      expect(pickerMargin(320)).assertEqual(6)
      expect(Math.abs(pickerPitch(320) - 44) < 0.001).assertTrue()
      expect(Math.abs(pickerCellWidth(320) - 38) < 0.001).assertTrue()
      expect(Math.abs(pickerPitch(414) - 54.5714) < 0.001).assertTrue()
      expect(Math.abs(pickerCellWidth(414) - 48.5714) < 0.001).assertTrue()
    })

    it('maps container x to pitch hot zones including gaps', 0, () => {
      expect(cellIndexAtX(0, 44)).assertEqual(0)
      expect(cellIndexAtX(43.9, 44)).assertEqual(0)
      expect(cellIndexAtX(44, 44)).assertEqual(1)
      expect(cellIndexAtX(307, 44)).assertEqual(6)
      expect(cellIndexAtX(999, 44)).assertEqual(6)
      expect(cellIndexAtX(-10, 44)).assertEqual(0)
    })
  })

  describe('PlanGroupFModel - week cells from real presets', () => {
    it('builds two-split cells with A/B rounds', 0, () => {
      const plan: PresetPlan = preset('preset_upper_lower')
      const cells: WeekPickerCell[] = buildWeekPickerCells(plan.id, plan.days, 4)
      expect(cells.length).assertEqual(7)
      expect(partsZh(cells)).assertEqual('上A/下A/休/上B/下B/休/休')
      expect(partsEn(cells)).assertEqual('UA/LA/Rest/UB/LB/Rest/Rest')
      expect(cells[3].isToday).assertTrue()
      expect(cells[3].dayIndex).assertEqual(2)
      expect(cells[2].isRest).assertTrue()
      expect(cells[2].dayIndex).assertEqual(-1)
    })

    it('builds three-split cells with occurrence rounds', 0, () => {
      const plan: PresetPlan = preset('preset_ppl')
      const cells: WeekPickerCell[] = buildWeekPickerCells(plan.id, plan.days, 1)
      expect(partsZh(cells)).assertEqual('胸1/背1/腿1/胸2/背2/腿2/休')
      expect(partsEn(cells)).assertEqual('Push1/Pull1/Legs1/Push2/Pull2/Legs2/Rest')
      expect(cells[0].round).assertEqual(1)
      expect(cells[3].round).assertEqual(2)
      expect(cells[3].dayIndex).assertEqual(0)
      expect(cells[3].fullZh).assertEqual('胸肩三头')
    })

    it('builds four-split and five-split cells', 0, () => {
      const four: PresetPlan = preset('preset_split_4')
      const fourCells: WeekPickerCell[] = buildWeekPickerCells(four.id, four.days, 4)
      expect(partsZh(fourCells)).assertEqual('胸/背/休/腿/肩/休/休')
      expect(partsEn(fourCells)).assertEqual('Chest/Back/Rest/Legs/Shldr/Rest/Rest')
      const five: PresetPlan = preset('preset_bro_split')
      const fiveCells: WeekPickerCell[] = buildWeekPickerCells(five.id, five.days, 5)
      expect(partsZh(fiveCells)).assertEqual('胸/背/腿/肩/臂/休/休')
      expect(partsEn(fiveCells)).assertEqual('Chest/Back/Legs/Shldr/Arms/Rest/Rest')
      // 五分化 dayLabel 带「周X」前缀，展示时剥离。
      expect(fiveCells[0].fullZh).assertEqual('胸部')
      expect(fiveCells[4].fullZh).assertEqual('手臂')
    })

    it('strips week prefixes and derives part labels', 0, () => {
      expect(stripWeekPrefix('周一 胸部')).assertEqual('胸部')
      expect(stripWeekPrefix('上肢A')).assertEqual('上肢A')
      expect(partLabelZh('上肢A', 1, 1)).assertEqual('上A')
      expect(partLabelZh('胸肩三头', 2, 2)).assertEqual('胸2')
      expect(partLabelZh('周五 手臂', 1, 1)).assertEqual('臂')
      expect(partLabelZh('腿', 1, 1)).assertEqual('腿')
    })
  })

  describe('PlanGroupFModel - default selection and drag landing', () => {
    it('selects today when today is a training day', 0, () => {
      const plan: PresetPlan = preset('preset_split_4')
      const cells: WeekPickerCell[] = buildWeekPickerCells(plan.id, plan.days, 4)
      const selection: DefaultDaySelection = defaultDaySelection(cells)
      expect(selection.weekdayIndex).assertEqual(3)
      expect(selection.dayIndex).assertEqual(2)
      expect(selection.isNext).assertFalse()
    })

    it('selects the next training day across the week when today rests', 0, () => {
      const plan: PresetPlan = preset('preset_split_4')
      // 周日休息 → 下个训练日周一（跨周）。
      const sundayCells: WeekPickerCell[] = buildWeekPickerCells(plan.id, plan.days, 0)
      const sunday: DefaultDaySelection = defaultDaySelection(sundayCells)
      expect(sunday.weekdayIndex).assertEqual(0)
      expect(sunday.dayIndex).assertEqual(0)
      expect(sunday.isNext).assertTrue()
      // 周三休息 → 周四腿。
      const wedCells: WeekPickerCell[] = buildWeekPickerCells(plan.id, plan.days, 3)
      const wed: DefaultDaySelection = defaultDaySelection(wedCells)
      expect(wed.weekdayIndex).assertEqual(3)
      expect(wed.dayIndex).assertEqual(2)
      expect(wed.isNext).assertTrue()
    })

    it('lands drags on the nearest training cell, never on rest', 0, () => {
      const plan: PresetPlan = preset('preset_split_4')
      const cells: WeekPickerCell[] = buildWeekPickerCells(plan.id, plan.days, 4)
      const pitch: number = pickerPitch(414)
      const cellWidth: number = pickerCellWidth(414)
      // 拖块中心正对周三休息格（index 2）→ 落最近训练格（周二或周四，等距取先到者周二）。
      const restCenter: number = 2 * pitch + pitch / 2
      const landed: number = nearestTrainingWeekday(cells, restCenter, pitch, cellWidth)
      expect(cells[landed].isRest).assertFalse()
      expect(landed === 1 || landed === 3).assertTrue()
      // 略偏向周四时落周四；拖到最右端落周五（最后一个训练格）。
      expect(nearestTrainingWeekday(cells, restCenter + 4, pitch, cellWidth)).assertEqual(3)
      expect(nearestTrainingWeekday(cells, 999, pitch, cellWidth)).assertEqual(4)
      expect(nearestTrainingWeekday(cells, -50, pitch, cellWidth)).assertEqual(0)
    })

    it('taps back to Monday after selecting another day', 0, () => {
      const plan: PresetPlan = preset('preset_split_4')
      const cells: WeekPickerCell[] = buildWeekPickerCells(plan.id, plan.days, 0)
      const pitch: number = pickerPitch(414)
      // 回归：初始默认周一、已改选周五（4）后点周一中心/左缘都应选中周一。
      expect(tapTargetWeekday(cells, pitch / 2, pitch, 4)).assertEqual(0)
      expect(tapTargetWeekday(cells, 1, pitch, 4)).assertEqual(0)
      // 当前就是周一时点周一无动作；休息格（周三）无动作。
      expect(tapTargetWeekday(cells, pitch / 2, pitch, 0)).assertEqual(-1)
      expect(tapTargetWeekday(cells, 2 * pitch + pitch / 2, pitch, 0)).assertEqual(-1)
    })

    it('locks horizontal drags and releases vertical scrolls', 0, () => {
      expect(dragDirectionDecision(5, 2)).assertEqual(0)
      expect(dragDirectionDecision(20, 5)).assertEqual(1)
      expect(dragDirectionDecision(-20, 5)).assertEqual(1)
      expect(dragDirectionDecision(5, 20)).assertEqual(2)
      expect(dragDirectionDecision(12, 11)).assertEqual(2)
    })
  })
  describe('PlanExerciseAlias - parity with Android', () => {
    it('maps the ten synonym aliases to the same ids as Android', 0, () => {
      const refs: PlanExerciseContentRef[] = contentRefs()
      expect(PLAN_EXERCISE_ALIASES.length).assertEqual(10)
      expect(resolvePlanExerciseId('杠铃平板卧推', refs)).assertEqual('ex_barbell_bench_press')
      expect(resolvePlanExerciseId('哑铃推举', refs)).assertEqual('ex_dumbbell_shoulder_press')
      expect(resolvePlanExerciseId('侧平举', refs)).assertEqual('ex_dumbbell_lateral_raise')
      expect(resolvePlanExerciseId('提踵', refs)).assertEqual('ex_standing_calf_raises')
      expect(resolvePlanExerciseId('腿伸展', refs)).assertEqual('ex_leg_extensions')
      expect(resolvePlanExerciseId('哑铃上斜卧推', refs)).assertEqual('ex_incline_dumbbell_press')
      expect(resolvePlanExerciseId('单腿硬拉', refs)).assertEqual('ex_single_leg_romanian_deadlift')
      expect(resolvePlanExerciseId('坐姿划船', refs)).assertEqual('ex_seated_cable_row')
      expect(resolvePlanExerciseId('俯身飞鸟', refs)).assertEqual('ex_reverse_flyes')
      expect(resolvePlanExerciseId('哑铃锤式弯举', refs)).assertEqual('ex_alternate_hammer_curl')
      // 别名目标 id 必须真实存在于内容库，否则详情页打开是空态。
      for (let index = 0; index < PLAN_EXERCISE_ALIASES.length; index++) {
        const target: ExerciseContent | undefined =
          ContentRepository.getExerciseById(PLAN_EXERCISE_ALIASES[index].exerciseId)
        expect(target !== undefined).assertTrue()
      }
    })

    it('resolves the formerly unresolved names via new content entries', 0, () => {
      const refs: PlanExerciseContentRef[] = contentRefs()
      // 2026-12-27 内容库补齐 9 条后未补清单清零（保加利亚蹲走条目 aliases）
      expect(PLAN_EXERCISE_UNRESOLVED.length).assertEqual(0)
      expect(resolvePlanExerciseId('保加利亚分腿蹲', refs)).assertEqual('ex_bulgarian_split_squat')
      expect(resolvePlanExerciseId('保加利亚蹲', refs)).assertEqual('ex_bulgarian_split_squat')
      expect(resolvePlanExerciseId('外侧侧平举', refs)).assertEqual('ex_leaning_lateral_raise')
      expect(resolvePlanExerciseId('单臂钢线下拉', refs)).assertEqual('ex_one_arm_cable_lat_pulldown')
      expect(resolvePlanExerciseId('对握下拉', refs)).assertEqual('ex_neutral_grip_lat_pulldown')
      expect(resolvePlanExerciseId('单臂器械划船', refs)).assertEqual('ex_one_arm_machine_row')
      expect(resolvePlanExerciseId('坐姿开肘划船', refs)).assertEqual('ex_seated_elbow_out_cable_row')
      expect(resolvePlanExerciseId('钢线弯举', refs)).assertEqual('ex_cable_curl')
      expect(resolvePlanExerciseId('颈前深蹲', refs)).assertEqual('ex_barbell_front_squat')
      expect(resolvePlanExerciseId('山羊挺身', refs)).assertEqual('ex_hyperextension')
    })

    it('gates whole plans like Android: all four clickable', 0, () => {
      const refs: PlanExerciseContentRef[] = contentRefs()
      expect(allPlanExercisesResolvable(planExerciseNames(preset('preset_split_4')), refs)).assertTrue()
      expect(allPlanExercisesResolvable(planExerciseNames(preset('preset_bro_split')), refs)).assertTrue()
      expect(allPlanExercisesResolvable(planExerciseNames(preset('preset_upper_lower')), refs)).assertTrue()
      expect(allPlanExercisesResolvable(planExerciseNames(preset('preset_ppl')), refs)).assertTrue()
      expect(allPlanExercisesResolvable([], refs)).assertFalse()
    })
  })

}
