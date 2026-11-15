/**
 * 动作库内容管线单元测试（原 ExerciseService 单元测试）
 *
 * 被测对象：shared/services/ContentRepository，默认数据源 JsonlSeedContentDataSource
 * → generated/LocalExerciseContent（102 条动作种子）。
 * 原 common/services/ExerciseService 的 45 条内联种子无任何生产调用方，已删除。
 * 文件名与导出函数名保持不变（List.test.ets 按 exerciseServiceTest 引入），避免改动接线文件。
 *
 * 覆盖：动作总数与标识完整性、名称/别名搜索、肌群筛选、器械筛选、库投影与过滤、按 ID 查询。
 */
import { describe, it, expect } from '@ohos/hypium'
import contentRepository, { ExerciseLibraryItem } from '../main/ets/shared/services/ContentRepository'
import { EquipmentItem, ExerciseContent, MuscleGroup } from '../main/ets/shared/models/TrainingModels'

function hasValue(values: string[], target: string): boolean {
  return values.indexOf(target) >= 0
}

export default function exerciseServiceTest() {
  describe('ContentRepository — data integrity', () => {

    it('should have 102 exercises total', 0, () => {
      expect(contentRepository.getExercises().length).assertEqual(102)
    })

    it('should return all exercises from getExercises', 0, () => {
      const all: ExerciseContent[] = contentRepository.getExercises()
      expect(all.length).assertEqual(102)
      expect(all[0].exerciseId).assertEqual('ex_barbell_bench_press')
    })

    it('should keep ids unique and muscle/equipment references resolvable', 0, () => {
      const all: ExerciseContent[] = contentRepository.getExercises()
      const muscles: MuscleGroup[] = contentRepository.getMuscles()
      const equipment: EquipmentItem[] = contentRepository.getEquipment()
      const ids: string[] = []
      for (let exercise of all) {
        expect(exercise.nameZh.length > 0).assertTrue()
        expect(exercise.primaryMuscleIds.length > 0).assertTrue()
        expect(ids.indexOf(exercise.exerciseId)).assertEqual(-1)
        ids.push(exercise.exerciseId)
        for (let muscleId of exercise.primaryMuscleIds) {
          expect(muscles.some((muscle: MuscleGroup) => muscle.muscleId === muscleId)).assertTrue()
        }
        for (let equipmentId of exercise.equipmentIds) {
          expect(equipment.some((item: EquipmentItem) => item.equipmentId === equipmentId)).assertTrue()
        }
      }
      expect(ids.length).assertEqual(102)
    })

    it('should return all 6 muscle groups', 0, () => {
      const groups: MuscleGroup[] = contentRepository.getMuscles()
      expect(groups.length).assertEqual(6)
      expect(groups[0].nameZh).assertEqual('胸部')
    })

    it('should return 7 equipment types', 0, () => {
      const types: EquipmentItem[] = contentRepository.getEquipment()
      expect(types.length).assertEqual(7)
      expect(types[0].nameZh).assertEqual('杠铃')
    })
  })

  describe('ContentRepository — search by name', () => {

    it('should find exercises by Chinese name', 0, () => {
      const results: ExerciseContent[] = contentRepository.searchExercises('卧推')
      expect(results.length).assertLarger(0)
      expect(results.some((exercise: ExerciseContent) => exercise.nameZh.includes('卧推'))).assertTrue()
      expect(results.some((exercise: ExerciseContent) =>
        exercise.exerciseId === 'ex_barbell_bench_press')).assertTrue()
    })

    it('should find exercises by English alias', 0, () => {
      const results: ExerciseContent[] = contentRepository.searchExercises('squat')
      expect(results.length).assertEqual(6)
      expect(results.some((exercise: ExerciseContent) => exercise.nameZh.includes('深蹲'))).assertTrue()
    })

    it('should return empty for empty search', 0, () => {
      expect(contentRepository.searchExercises('').length).assertEqual(0)
      expect(contentRepository.searchExercises('   ').length).assertEqual(0)
    })
  })

  describe('ContentRepository — muscle filter', () => {

    it('should filter by chest exercises', 0, () => {
      const results: ExerciseContent[] = contentRepository.getExercisesByMuscle('muscle_chest')
      expect(results.length).assertEqual(24)
      for (let exercise of results) {
        expect(hasValue(exercise.primaryMuscleIds, 'muscle_chest') ||
          hasValue(exercise.secondaryMuscleIds, 'muscle_chest')).assertTrue()
      }
      const primaryOnly: ExerciseContent[] = contentRepository.getExercises()
        .filter((exercise: ExerciseContent) => hasValue(exercise.primaryMuscleIds, 'muscle_chest'))
      expect(primaryOnly.length).assertEqual(18)
    })

    it('should filter by back exercises', 0, () => {
      const results: ExerciseContent[] = contentRepository.getExercisesByMuscle('muscle_back')
      expect(results.length).assertEqual(27)
      for (let exercise of results) {
        expect(hasValue(exercise.primaryMuscleIds, 'muscle_back') ||
          hasValue(exercise.secondaryMuscleIds, 'muscle_back')).assertTrue()
      }
    })

    it('should return all for unfiltered library query', 0, () => {
      expect(contentRepository.filterExerciseLibraryItems('', '', '', '').length).assertEqual(102)
    })
  })

  describe('ContentRepository — equipment filter', () => {

    it('should filter by barbell exercises', 0, () => {
      const results: ExerciseContent[] = contentRepository.getExercisesByEquipment('eq_barbell')
      expect(results.length).assertEqual(20)
      for (let exercise of results) {
        expect(hasValue(exercise.equipmentIds, 'eq_barbell')).assertTrue()
      }
    })

    it('should filter by bodyweight exercises', 0, () => {
      const results: ExerciseContent[] = contentRepository.getExercisesByEquipment('eq_bodyweight')
      expect(results.length).assertEqual(21)
      for (let exercise of results) {
        expect(hasValue(exercise.equipmentIds, 'eq_bodyweight')).assertTrue()
      }
    })
  })

  describe('ContentRepository — library projection', () => {

    it('should project every exercise into a library item', 0, () => {
      const items: ExerciseLibraryItem[] = contentRepository.getExerciseLibraryItems()
      expect(items.length).assertEqual(102)
      for (let item of items) {
        expect(item.primaryMuscleName.length > 0).assertTrue()
        expect(item.equipmentText.length > 0).assertTrue()
        expect(item.difficulty.length > 0).assertTrue()
      }
    })

    it('should narrow library items by a single dimension', 0, () => {
      expect(contentRepository.filterExerciseLibraryItems('', 'eq_barbell', '', '').length)
        .assertEqual(20)
      expect(contentRepository.filterExerciseLibraryItems('', '', 'muscle_chest', '').length)
        .assertEqual(24)
      const items: ExerciseLibraryItem[] = contentRepository.getExerciseLibraryItems()
      const difficulty: string = items[0].difficulty
      const narrowed: ExerciseLibraryItem[] =
        contentRepository.filterExerciseLibraryItems('', '', '', difficulty)
      expect(narrowed.length).assertLarger(0)
      for (let item of narrowed) {
        expect(item.difficulty).assertEqual(difficulty)
      }
    })
  })

  describe('ContentRepository — get by ID', () => {

    it('should find exercise by ID', 0, () => {
      const exercise: ExerciseContent | undefined =
        contentRepository.getExerciseById('ex_barbell_bench_press')
      expect(exercise !== undefined).assertTrue()
      expect(exercise!.nameZh).assertContain('卧推')
    })

    it('should return undefined for unknown ID', 0, () => {
      expect(contentRepository.getExerciseById('nonexistent') === undefined).assertTrue()
    })
  })
}
