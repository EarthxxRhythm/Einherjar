/**
 * WorkoutPreviewService - transforms generated plan days into workout preview data.
 *
 * Feature #9: workout preview before active training.
 */
import {
  ExerciseContent,
  PlanDay,
  PlannedExercise,
  TrainingPlan,
  UserGoal
} from '../models/TrainingModels'
import { AppRoutes } from '../../common/AppRoutes'
import {
  ExerciseRef,
  planHasAnyWeekdayInfo,
  resolveDayDistance,
  resolveTodayTrainingIndexForPlan,
  TrainingDay,
  UserPlan
} from '../../common/services/TrainingPlanService'
import ContentRepository from './ContentRepository'

export interface WorkoutPreviewExercise {
  plannedExerciseId: string
  exerciseId: string
  name: string
  hasExerciseDetail: boolean
  targetSets: number
  targetReps: string
  intensityNote: string
  alternativeExerciseIds: string[]
  alternativeNames: string[]
  selectionNote: string
}

export interface WorkoutPreviewSummary {
  hasWorkout: boolean
  planId: string
  planName: string
  dayId: string
  title: string
  goalSummary: string
  scheduleSummary: string
  exerciseCount: number
  exercises: WorkoutPreviewExercise[]
  hasFallback: boolean
  fallbackNote: string
}

/**
 * 预览训练日解析（纯函数，可测）：有当前计划时预览动作必须来自该计划。
 *
 * 口径：今日命中且有动作 → 今日；今日休息（或今日训练日无动作）→ 按 dayOfWeek
 * （缺失时 dayLabel「周X」，与 resolveDayDistance 同源）向后最近的有动作训练日，
 * 含跨周（周日休息 → 下周一）；计划无任何星期信息 → 现有启用日循环口径
 * （resolveTodayTrainingIndexForPlan），循环落点无动作时沿循环向后找首个有动作日，
 * enabledAt<=0 时取首个有动作日。计划无任何有动作训练日 → -1（诚实空态，
 * 绝不回落写死/样例清单）。同距多日取计划顺序靠前者。
 */
export function resolvePreviewTrainingIndex(
  days: TrainingDay[],
  todayWeekday: number,
  enabledAt: number
): number {
  if (planHasAnyWeekdayInfo(days)) {
    let bestIndex: number = -1
    let bestDistance: number = 7
    for (let index = 0; index < days.length; index++) {
      if (days[index].exercises.length === 0) {
        continue
      }
      const distance: number = resolveDayDistance(days[index], todayWeekday)
      if (distance >= 0 && distance < bestDistance) {
        bestDistance = distance
        bestIndex = index
      }
    }
    if (bestIndex >= 0) {
      return bestIndex
    }
    // 有星期信息但有动作的日子都解析不出星期（如仅空日带星期）：落到下方首个有动作日，
    // 仍只取本计划动作，不串其它计划。
  }
  const cycleIndex: number = resolveTodayTrainingIndexForPlan(days, todayWeekday, enabledAt)
  const startIndex: number = cycleIndex >= 0 ? cycleIndex : 0
  for (let offset = 0; offset < days.length; offset++) {
    const index: number = (startIndex + offset) % days.length
    if (days[index].exercises.length > 0) {
      return index
    }
  }
  return -1
}

/** todayLabel（星期X）→ 星期数（0=周日）；解析不出返回 -1。旧调用方未传星期数时兜底。 */
function weekdayFromTodayLabel(todayLabel: string): number {
  if (todayLabel.includes('星期日') || todayLabel.includes('周日')) return 0
  if (todayLabel.includes('星期一') || todayLabel.includes('周一')) return 1
  if (todayLabel.includes('星期二') || todayLabel.includes('周二')) return 2
  if (todayLabel.includes('星期三') || todayLabel.includes('周三')) return 3
  if (todayLabel.includes('星期四') || todayLabel.includes('周四')) return 4
  if (todayLabel.includes('星期五') || todayLabel.includes('周五')) return 5
  if (todayLabel.includes('星期六') || todayLabel.includes('周六')) return 6
  return -1
}

class WorkoutPreviewService {
  createPreview(plan: TrainingPlan, daySeed: number): WorkoutPreviewSummary {
    return this.createPreviewWithGoal(undefined, plan, daySeed)
  }

  createPreviewForGoal(goal: UserGoal, plan: TrainingPlan, daySeed: number): WorkoutPreviewSummary {
    return this.createPreviewWithGoal(goal, plan, daySeed)
  }

  createPreviewForCurrentPlan(
    plan: UserPlan,
    dayId: string,
    todayLabel: string,
    todayTraining: TrainingDay | null,
    todayWeekday?: number
  ): WorkoutPreviewSummary {
    let resolvedTraining: TrainingDay | null = todayTraining
    let explicitDay: boolean = false
    if (dayId.length > 0) {
      const matchedTraining: TrainingDay | null = this.findCurrentPlanTrainingByDayId(plan.days, dayId)
      if (matchedTraining !== null) {
        resolvedTraining = matchedTraining
        explicitDay = true
      }
    }
    // 今日休息（todayTraining 为 null）或今日训练日无动作时，不再给空预览：
    // 解析本计划下一个排期训练日（见 resolvePreviewTrainingIndex）。
    // 显式 dayId 命中的日子不改道（路由指定日 / 首练日语义不变），无动作走下方诚实空态。
    let isNextTrainingDay: boolean = false
    if (!explicitDay && (resolvedTraining === null || resolvedTraining.exercises.length === 0)) {
      let weekday: number = todayWeekday !== undefined ? todayWeekday : weekdayFromTodayLabel(todayLabel)
      if (weekday < 0 || weekday > 6) {
        weekday = new Date().getDay()
      }
      const previewIndex: number = resolvePreviewTrainingIndex(plan.days, weekday, plan.enabledAt)
      if (previewIndex >= 0) {
        isNextTrainingDay = resolvedTraining === null ||
          plan.days[previewIndex].dayLabel !== resolvedTraining.dayLabel
        resolvedTraining = plan.days[previewIndex]
      } else {
        resolvedTraining = null
      }
    }

    if (resolvedTraining === null || resolvedTraining.exercises.length === 0) {
      const emptyExercises: WorkoutPreviewExercise[] = []
      const emptySummary: WorkoutPreviewSummary = {
        hasWorkout: false,
        planId: plan.id,
        planName: plan.name,
        dayId: '',
        title: plan.name,
        goalSummary: '当前已启用预置训练计划',
        scheduleSummary: plan.name + ' | ' + todayLabel + ' | 该计划暂无可训练动作',
        exerciseCount: 0,
        exercises: emptyExercises,
        hasFallback: false,
        fallbackNote: ''
      }
      return emptySummary
    }

    const resolvedDayId: string = this.getCurrentPlanDayId(plan.days, resolvedTraining.dayLabel)
    const exercises: WorkoutPreviewExercise[] = this.createPreviewExercisesFromRefs(
      plan.id,
      resolvedDayId,
      resolvedTraining.exercises
    )
    const summary: WorkoutPreviewSummary = {
      hasWorkout: exercises.length > 0,
      planId: plan.id,
      planName: plan.name,
      dayId: resolvedDayId,
      title: resolvedTraining.dayLabel,
      goalSummary: '当前已启用预置训练计划 | ' + plan.targetAudience,
      scheduleSummary: isNextTrainingDay
        ? plan.name + ' | ' + todayLabel + '今日休息，下一个训练日 ' + resolvedTraining.dayLabel +
          ' | ' + exercises.length.toString() + ' 个动作'
        : plan.name + ' | ' + todayLabel + ' | ' + resolvedTraining.dayLabel + ' | ' +
          exercises.length.toString() + ' 个动作',
      exerciseCount: exercises.length,
      exercises: exercises,
      hasFallback: this.hasFallback(exercises),
      fallbackNote: this.createFallbackNote(exercises)
    }
    return summary
  }

  getStartWorkoutRoute(preview: WorkoutPreviewSummary): string {
    if (!preview.hasWorkout) {
      return ''
    }
    return AppRoutes.ACTIVE_WORKOUT
  }

  private createPreviewWithGoal(goal: UserGoal | undefined, plan: TrainingPlan, daySeed: number): WorkoutPreviewSummary {
    const day: PlanDay | undefined = this.pickDay(plan, daySeed)
    if (day === undefined) {
      const emptyExercises: WorkoutPreviewExercise[] = []
      const emptySummary: WorkoutPreviewSummary = {
        hasWorkout: false,
        planId: plan.planId,
        planName: plan.name,
        dayId: '',
        title: '休息日',
        goalSummary: this.createGoalSummary(goal),
        scheduleSummary: '今天为休息日',
        exerciseCount: 0,
        exercises: emptyExercises,
        hasFallback: false,
        fallbackNote: ''
      }
      return emptySummary
    }

    const exercises: WorkoutPreviewExercise[] = []
    for (let index = 0; index < day.exercises.length; index++) {
      exercises.push(this.createPreviewExercise(day.exercises[index]))
    }

    const summary: WorkoutPreviewSummary = {
      hasWorkout: exercises.length > 0,
      planId: plan.planId,
      planName: plan.name,
      dayId: day.dayId,
      title: day.title,
      goalSummary: this.createGoalSummary(goal),
      scheduleSummary: this.createScheduleSummary(day, exercises.length),
      exerciseCount: exercises.length,
      exercises: exercises,
      hasFallback: this.hasFallback(exercises),
      fallbackNote: this.createFallbackNote(exercises)
    }
    return summary
  }

  private pickDay(plan: TrainingPlan, daySeed: number): PlanDay | undefined {
    if (plan.days.length === 0) {
      return undefined
    }

    let normalizedSeed: number = daySeed
    if (normalizedSeed <= 0) {
      normalizedSeed = 1
    }
    const index: number = (normalizedSeed - 1) % plan.days.length
    return plan.days[index]
  }

  private createGoalSummary(goal: UserGoal | undefined): string {
    if (goal === undefined) {
      return '训练目标待确认'
    }
    return '目标 ' + this.getGoalTypeLabel(goal.goalType) + ' · ' + this.getLevelLabel(goal.level) +
      ' · 每周 ' + goal.weeklyDays.toString() + ' 天 · 单次 ' + goal.sessionMinutes.toString() + ' 分钟'
  }

  private createScheduleSummary(day: PlanDay, exerciseCount: number): string {
    return '训练日 ' + day.title + ' · ' + exerciseCount.toString() + ' 个动作'
  }

  private getGoalTypeLabel(goalType: string): string {
    if (goalType === 'hypertrophy') {
      return '增肌'
    }
    if (goalType === 'strength') {
      return '力量'
    }
    if (goalType === 'fat_loss') {
      return '减脂'
    }
    if (goalType === 'posture') {
      return '体态'
    }
    return goalType
  }

  private getLevelLabel(level: string): string {
    if (level === 'beginner') {
      return '初学'
    }
    if (level === 'intermediate') {
      return '进阶'
    }
    if (level === 'advanced') {
      return '高级'
    }
    return level
  }

  private createPreviewExercise(planned: PlannedExercise): WorkoutPreviewExercise {
    const content: ExerciseContent | undefined = ContentRepository.getExerciseById(planned.exerciseId)
    let name: string = planned.exerciseId
    if (content !== undefined) {
      name = content.nameZh
    }

    const alternativeIds: string[] = this.copyStringArray(planned.alternativeExerciseIds)
    const alternativeNames: string[] = this.getAlternativeNames(alternativeIds)
    const item: WorkoutPreviewExercise = {
      plannedExerciseId: planned.plannedExerciseId,
      exerciseId: planned.exerciseId,
      name: name,
      hasExerciseDetail: content !== undefined,
      targetSets: planned.targetSets,
      targetReps: planned.targetReps,
      intensityNote: planned.intensityNote,
      alternativeExerciseIds: alternativeIds,
      alternativeNames: alternativeNames,
      selectionNote: planned.selectionNote
    }
    return item
  }

  private createPreviewExercisesFromRefs(
    planId: string,
    dayId: string,
    exercises: ExerciseRef[]
  ): WorkoutPreviewExercise[] {
    const values: WorkoutPreviewExercise[] = []
    for (let index = 0; index < exercises.length; index++) {
      values.push(this.createPreviewExerciseFromRef(planId, dayId, exercises[index], index))
    }
    return values
  }

  private createPreviewExerciseFromRef(
    planId: string,
    dayId: string,
    exercise: ExerciseRef,
    index: number
  ): WorkoutPreviewExercise {
    const content: ExerciseContent | undefined = this.findExerciseContentByName(exercise.name)
    const plannedExerciseId: string = dayId + '_exercise_' + (index + 1).toString()
    let exerciseId: string = planId + '_exercise_' + (index + 1).toString()
    let name: string = exercise.name
    let alternativeExerciseIds: string[] = []
    let alternativeNames: string[] = []
    let selectionNote: string = '预置计划动作暂未映射到动作库，将按名称记录'

    if (content !== undefined) {
      exerciseId = content.exerciseId
      name = content.nameZh
      alternativeExerciseIds = this.copyStringArray(content.alternativeExerciseIds)
      alternativeNames = this.getAlternativeNames(alternativeExerciseIds)
      selectionNote = '预置计划动作已映射到动作库，可继续查看动作详情'
    }

    const item: WorkoutPreviewExercise = {
      plannedExerciseId: plannedExerciseId,
      exerciseId: exerciseId,
      name: name,
      hasExerciseDetail: content !== undefined,
      targetSets: exercise.sets,
      targetReps: exercise.reps,
      intensityNote: '目标肌群 ' + exercise.targetMuscle,
      alternativeExerciseIds: alternativeExerciseIds,
      alternativeNames: alternativeNames,
      selectionNote: selectionNote
    }
    return item
  }

  private findExerciseContentByName(name: string): ExerciseContent | undefined {
    // 口径收口：委托 ContentRepository.resolveByName（nameZh/nameEn/aliases 精确全等唯一真源）。
    // 与旧实现语义一致（旧实现同样含 aliases 全等，已实读核对），属等价迁移。
    return ContentRepository.resolveByName(name)
  }

  private findCurrentPlanTrainingByDayId(days: TrainingDay[], dayId: string): TrainingDay | null {
    for (let index = 0; index < days.length; index++) {
      if (this.getCurrentPlanDayId(days, days[index].dayLabel) === dayId) {
        return days[index]
      }
    }
    return null
  }

  private getCurrentPlanDayId(days: TrainingDay[], dayLabel: string): string {
    for (let index = 0; index < days.length; index++) {
      if (days[index].dayLabel === dayLabel) {
        return 'current_plan_day_' + (index + 1).toString()
      }
    }
    return ''
  }

  private hasFallback(exercises: WorkoutPreviewExercise[]): boolean {
    for (let index = 0; index < exercises.length; index++) {
      if (this.isFallbackNote(exercises[index].selectionNote)) {
        return true
      }
    }
    return false
  }

  private createFallbackNote(exercises: WorkoutPreviewExercise[]): string {
    for (let index = 0; index < exercises.length; index++) {
      const note: string = exercises[index].selectionNote
      if (this.isFallbackNote(note)) {
        return note
      }
    }
    return ''
  }

  private isFallbackNote(selectionNote: string): boolean {
    if (selectionNote.length === 0) {
      return false
    }
    return selectionNote.indexOf('精确匹配') !== 0
  }

  private getAlternativeNames(alternativeExerciseIds: string[]): string[] {
    const names: string[] = []
    for (let index = 0; index < alternativeExerciseIds.length; index++) {
      const exerciseId: string = alternativeExerciseIds[index]
      const content: ExerciseContent | undefined = ContentRepository.getExerciseById(exerciseId)
      if (content !== undefined) {
        names.push(content.nameZh)
      }
    }
    return names
  }

  private copyStringArray(source: string[]): string[] {
    const values: string[] = []
    for (let index = 0; index < source.length; index++) {
      values.push(source[index])
    }
    return values
  }
}

export default new WorkoutPreviewService()
