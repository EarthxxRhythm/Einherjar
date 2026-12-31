/**
 * 动作库内容管线测试（原 ExerciseService 测试）
 *
 * 被测对象：shared/services/ContentRepository，默认数据源 JsonlSeedContentDataSource
 * → generated/LocalExerciseContent（119 条动作种子）。
 * 原 common/services/ExerciseService 已删除（零生产调用方）；文件名与导出函数名保持不变
 * （List.test.ets 按 exerciseServiceTest 引入），避免改动接线文件。
 */
import { describe, it, expect } from '@ohos/hypium'
import contentRepository, { ExerciseLibraryItem } from '../../../main/ets/shared/services/ContentRepository'
import { ExerciseContent, MuscleGroup, EquipmentItem } from '../../../main/ets/shared/models/TrainingModels'

function hasValue(values: string[], target: string): boolean {
  return values.indexOf(target) >= 0
}

export default function exerciseServiceTest(): void {
  describe('ContentRepository', () => {
    describe('getExercises', () => {
      it('returns all exercises with stable seed size', 0, () => {
        const exercises: ExerciseContent[] = contentRepository.getExercises()
        expect(exercises.length).assertEqual(119)
        expect(exercises[0].exerciseId).assertEqual('ex_barbell_bench_press')
      })
    })

    describe('seed size', () => {
      it('matches the exercise seed size', 0, () => {
        expect(contentRepository.getExercises().length).assertEqual(119)
        expect(contentRepository.getExerciseLibraryItems().length)
          .assertEqual(contentRepository.getExercises().length)
      })
    })

    describe('searchExercises', () => {
      it('finds the canonical exercise by its own name', 0, () => {
        const targetName: string = contentRepository.getExercises()[0].nameZh
        const results: ExerciseContent[] = contentRepository.searchExercises(targetName)
        expect(results.length).assertLarger(0)
        expect(results.some((item: ExerciseContent) =>
          item.exerciseId === 'ex_barbell_bench_press')).assertTrue()
      })

      it('finds exercises by a partial-name query derived from existing data', 0, () => {
        const source: ExerciseContent | undefined = contentRepository.getExerciseById('ex_barbell_squat')
        expect(source !== undefined).assertTrue()
        if (source !== undefined) {
          const partialQuery: string = source.nameZh.substring(0, 2)
          const results: ExerciseContent[] = contentRepository.searchExercises(partialQuery)
          expect(results.length).assertLarger(0)
          expect(results.some((item: ExerciseContent) => item.exerciseId === 'ex_barbell_squat'))
            .assertTrue()
        }
      })

      it('finds eight exercises by squat alias query', 0, () => {
        const results: ExerciseContent[] = contentRepository.searchExercises('squat')
        expect(results.length).assertEqual(8)
      })

      it('returns empty for empty or whitespace query', 0, () => {
        expect(contentRepository.searchExercises('').length).assertEqual(0)
        expect(contentRepository.searchExercises('   ').length).assertEqual(0)
      })

      it('keeps alias search case-insensitive', 0, () => {
        const results: ExerciseContent[] = contentRepository.searchExercises('PULL UP')
        expect(results.length).assertEqual(2)
        expect(results[0].exerciseId).assertEqual('ex_pull_up')
      })
    })

    describe('filtering', () => {
      it('filters chest, back, and leg groups with current counts', 0, () => {
        const muscles: MuscleGroup[] = contentRepository.getMuscles()
        expect(contentRepository.getExercisesByMuscle(muscles[0].muscleId).length).assertEqual(24)
        expect(contentRepository.getExercisesByMuscle(muscles[1].muscleId).length).assertEqual(33)
        expect(contentRepository.getExercisesByMuscle(muscles[2].muscleId).length).assertEqual(36)
      })

      it('filters by equipment with current counts', 0, () => {
        const types: EquipmentItem[] = contentRepository.getEquipment()
        expect(contentRepository.getExercisesByEquipment(types[0].equipmentId).length).assertEqual(21)
        expect(contentRepository.getExercisesByEquipment(types[1].equipmentId).length).assertEqual(31)
        expect(contentRepository.getExercisesByEquipment(types[4].equipmentId).length).assertEqual(26)
      })

      it('returns all for unfiltered library query and keeps filters narrow', 0, () => {
        expect(contentRepository.filterExerciseLibraryItems('', '', '', '').length).assertEqual(119)
        const barbell: ExerciseLibraryItem[] =
          contentRepository.filterExerciseLibraryItems('', 'eq_barbell', '', '')
        expect(barbell.length).assertEqual(21)
        for (let item of barbell) {
          expect(hasValue(item.equipmentIds, 'eq_barbell')).assertTrue()
        }
      })
    })

    describe('library projection', () => {
      it('returns stable library item projections', 0, () => {
        const items: ExerciseLibraryItem[] = contentRepository.getExerciseLibraryItems()
        expect(items.length).assertEqual(119)
        for (let item of items) {
          expect(item.primaryMuscleName.length > 0).assertTrue()
          expect(item.primaryMuscleId.length > 0).assertTrue()
        }
      })

      it('resolves canonical names through resolveByName', 0, () => {
        const resolved: ExerciseContent | undefined = contentRepository.resolveByName('杠铃卧推')
        expect(resolved !== undefined).assertTrue()
        if (resolved !== undefined) {
          expect(resolved.exerciseId).assertEqual('ex_barbell_bench_press')
        }
        expect(contentRepository.resolveByName('not a real exercise') === undefined).assertTrue()
      })
    })

    describe('lookup metadata', () => {
      it('finds existing exercises by id', 0, () => {
        const first: ExerciseContent | undefined =
          contentRepository.getExerciseById('ex_barbell_bench_press')
        const mid: ExerciseContent | undefined = contentRepository.getExerciseById('ex_goblet_squat')
        expect(first !== undefined).assertTrue()
        expect(mid !== undefined).assertTrue()
      })

      it('returns undefined for missing ids', 0, () => {
        expect(contentRepository.getExerciseById('e999') === undefined).assertTrue()
      })

      it('exposes stable group and equipment option counts', 0, () => {
        expect(contentRepository.getMuscles().length).assertEqual(6)
        expect(contentRepository.getEquipment().length).assertEqual(7)
      })
    })
  })
}
