/**
 * PencilPlanGroupDetailPage —— 计划组详细注册页（薄壳：读取路由参数 planId 后渲染 PlanGroupDetailContent）。
 *
 * 动作详情弹层（ExerciseDetailSheet，与动作库共用）的显隐状态放在本壳：
 * onBackPress 是页面级生命周期、只在 Entry 组件上触发，弹层打开时系统返回键
 * 须先关弹层而不是退出计划详情。开/关动画与动作库同口径（animateTo +
 * MotionTokens.DURATION_MODAL_POP / EASE_PANEL）。
 */
import { MotionTokens } from '../../../common/styles/DesignTokens'
import { PlanGroupDetailContent } from '../components/PlanGroupDetailContent'

interface PlanGroupDetailParams {
  planId?: string
}

@Entry
@Component
struct PencilPlanGroupDetailPage {
  @State private planId: string = ''
  @State private detailVisible: boolean = false
  @State private detailExerciseId: string = ''

  aboutToAppear(): void {
    try {
      const params = this.getUIContext().getRouter().getParams() as PlanGroupDetailParams
      if (params !== undefined && params.planId !== undefined) {
        this.planId = params.planId
      }
    } catch (err) {
      // 参数缺失或类型不符：保持空 planId，由内容组件显示「未找到该计划」空态。
    }
  }

  private openDetail(exerciseId: string): void {
    this.getUIContext().animateTo({
      duration: MotionTokens.DURATION_MODAL_POP,
      curve: MotionTokens.EASE_PANEL
    }, () => {
      this.detailExerciseId = exerciseId
      this.detailVisible = true
    })
  }

  private closeDetail(): void {
    if (!this.detailVisible) {
      return
    }
    this.getUIContext().animateTo({
      duration: MotionTokens.DURATION_MODAL_POP,
      curve: MotionTokens.EASE_PANEL
    }, () => {
      this.detailVisible = false
    })
  }

  // 详情弹层打开时，系统返回键先关闭弹层，不退出计划详情（与动作库同口径）。
  onBackPress(): boolean {
    if (this.detailVisible) {
      this.closeDetail()
      return true
    }
    return false
  }

  build() {
    Column() {
      PlanGroupDetailContent({
        planId: this.planId,
        detailVisible: this.detailVisible,
        detailExerciseId: this.detailExerciseId,
        onOpenDetail: (exerciseId: string) => {
          this.openDetail(exerciseId)
        },
        onCloseDetail: () => {
          this.closeDetail()
        }
      })
    }
  }
}
