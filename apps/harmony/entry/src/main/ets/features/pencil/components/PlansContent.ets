/**
 * PlansContent —— 计划组列表页（F 大图封面列表卡）。
 *
 * 规格真源：F-deep-spec.md。列表卡高 156 圆角 20，封面条 92（同详情混色公式，
 * 无水印），标题 16.5 bold 逐字用模板 name，当前使用徽标 accent 底深字
 * 高 26 圆角 13，信息区 meta 12（targetAudience）+ 代表动作 11.5，右箭头。
 * 数据源：TrainingPlanService 预置计划；当前计划由宿主页 onPageShow 读取后注入
 * （currentPresetId 为预置身份，徽标按 id 判定，不按显示名）。
 */
import { AppRoutes } from '../../../app/AppRoutes'
import { BackButton } from '../../../components/BackButton'
import { ColorTokens, MotionTokens } from '../../../common/styles/DesignTokens'
import TrainingPlanService, { PresetPlan } from '../../../common/services/TrainingPlanService'
import { resolveEffectiveAppLanguage } from '../../../common/services/SettingsService'
import { Context } from '@kit.AbilityKit'
import { window } from '@kit.ArkUI'
import { PlanCoverArt, audienceResource, planNameResource } from './PlanGroupFComponents'

const PLAN_TEXT_PRIMARY: string = '#F5F5F5'
const PLAN_TEXT_SECONDARY: string = '#969696'

interface GroupCard {
  planId: string
  name: string
  coverColor: string
  examples: string
}

/** 代表动作：前 3 个训练日各自的首个动作（与 F 列表图逐套一致）。 */
function buildExamples(plan: PresetPlan): string {
  const names: string[] = []
  const limit: number = plan.days.length < 3 ? plan.days.length : 3
  for (let index = 0; index < limit; index++) {
    if (plan.days[index].exercises.length > 0) {
      names.push(plan.days[index].exercises[0].name)
    }
  }
  return names.join(' · ')
}

function createGroupCard(plan: PresetPlan): GroupCard {
  const card: GroupCard = {
    planId: plan.id,
    name: plan.name,
    coverColor: plan.coverColor,
    examples: buildExamples(plan)
  }
  return card
}

function buildGroupCards(): GroupCard[] {
  const plans: PresetPlan[] = TrainingPlanService.getAllPresetPlans()
  const cards: GroupCard[] = []
  for (let index = 0; index < plans.length; index++) {
    cards.push(createGroupCard(plans[index]))
  }
  return cards
}

@Component
export struct PlansContent {
  // 当前计划（由 PencilPlansPage 在 onPageShow 刷新后注入）。
  @Prop currentPlanName: string = ''
  @Prop currentPlanMeta: string = ''
  @Prop hasCurrentPlan: boolean = false
  /** 当前计划的预置 id（徽标判定真源；空串 = 无当前预置计划）。 */
  @Prop currentPresetId: string = ''

  @State private pressedCardKey: string = ''
  @State private groups: GroupCard[] = []
  // 系统状态栏高度（vp）。页面区本身落在状态栏之下，规格坐标须扣掉它才不会双计。
  @State private topInsetVp: number = 0
  @State private screenWidth: number = 414
  @State private isEnglish: boolean = false

  aboutToAppear(): void {
    // 列表数据先就绪（首帧不闪空列表），安全区异步到达后仅重算顶栏 padding。
    this.isEnglish = resolveEffectiveAppLanguage() === 'en-US'
    this.groups = buildGroupCards()
    this.resolveTopInset()
  }

  private async resolveTopInset(): Promise<void> {
    const hostContext: Context | undefined = this.getUIContext().getHostContext()
    if (hostContext === undefined) {
      return
    }
    try {
      const mainWindow: window.Window = await window.getLastWindow(hostContext)
      const avoidArea: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
      this.topInsetVp = this.getUIContext().px2vp(avoidArea.topRect.height)
    } catch (e) {
      // 取不到安全区时按 0 处理，顶距回退为规格的 44vp。
      this.topInsetVp = 0
    }
  }

  private handleBack(): void {
    this.getUIContext().getRouter().back()
  }

  private isCurrentGroup(group: GroupCard): boolean {
    return this.hasCurrentPlan && this.currentPresetId.length > 0 && this.currentPresetId === group.planId
  }

  private cardWidth(): number {
    return Math.max(this.screenWidth - 32, 0)
  }

  private toVp(value: Length): number {
    if (typeof value === 'number') {
      return value
    }
    if (typeof value === 'string') {
      return parseFloat(value as string)
    }
    return 0
  }

  build() {
    Column() {
      // 顶栏：返回钮左 16 顶 44（扣状态栏），标题居中（中心 y66）。
      Row({ space: 8 }) {
        BackButton({ onBack: () => { this.handleBack() } })
        Text($r('app.string.plan_group_title'))
          .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(PLAN_TEXT_PRIMARY)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Row()
          .width(44)
          .height(44)
      }
      .width('100%')
      .padding({ top: Math.max(44 - this.topInsetVp, 0), left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 10 }) {
          ForEach(this.groups, (group: GroupCard) => {
            this.groupCard(group)
          }, (group: GroupCard) => group.planId)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 28 })
      }
      .width('100%')
      .layoutWeight(1)
      // Scroll 一旦设了 layoutWeight（高度受限），内容不足一屏时会居中排布，
      // align(Top) 强制内容从顶部排布，内容超长时仍正常滚动。
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ColorTokens.SURFACE_LEVEL_PAGE)
    .onAreaChange((oldArea: Area, newArea: Area) => {
      const width: number = this.toVp(newArea.width)
      if (width > 0 && width !== this.screenWidth) {
        this.screenWidth = width
      }
    })
  }

  @Builder
  private groupCard(group: GroupCard) {
    Stack({ alignContent: Alignment.TopStart }) {
      // 封面条 92：同详情混色渐变 + 杠铃片（圆心卡右 −56 / y40，环按 0.42 缩放），无水印。
      PlanCoverArt({
        coverColor: group.coverColor,
        artHeight: 92,
        ringCenterX: this.cardWidth() - 56,
        ringCenterY: 40,
        ringRadiusOuter: 36,
        ringRadiusMid: 27,
        ringRadiusInner: 18.5,
        ringStroke: 3.8,
        ringDotRadius: 5.5,
        ringOpacity: 1
      })
      if (this.isCurrentGroup(group)) {
        Text($r('app.string.plan_group_current_badge'))
          .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(ColorTokens.BUTTON_ON_PRIMARY)
          .textAlign(TextAlign.Center)
          .width(72)
          .height(26)
          .lineHeight(26)
          .backgroundColor(ColorTokens.ACCENT_PRIMARY)
          .borderRadius(13)
          .offset({ x: 20, y: 14 })
      }
      Text(planNameResource(group.planId))
        .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
        .fontSize(16.5)
        .fontWeight(FontWeight.Bold)
        .fontColor(PLAN_TEXT_PRIMARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width(this.cardWidth() - 40)
        .offset({ x: 20, y: 58 })
      Text(audienceResource(group.planId))
        .fontFamily(this.isEnglish ? 'Inter' : 'Noto Sans SC')
        .fontSize(12)
        .fontColor(PLAN_TEXT_SECONDARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width(this.cardWidth() - 76)
        .offset({ x: 20, y: 104 })
      Text(group.examples)
        .fontFamily('Noto Sans SC')
        .fontSize(11.5)
        .fontColor(PLAN_TEXT_SECONDARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width(this.cardWidth() - 76)
        .offset({ x: 20, y: 126 })
      Image($rawfile('pencil-plan-nav-chevron-right.svg'))
        .width(20)
        .height(20)
        .opacity(0.4)
        .offset({ x: this.cardWidth() - 30, y: 116 })
    }
    .width('100%')
    .height(156)
    .backgroundColor(ColorTokens.SURFACE_LEVEL_CARD)
    .borderRadius(20)
    .clip(true)
    .scale({
      x: this.pressedCardKey === group.planId ? MotionTokens.PRESS_PRIMARY : 1,
      y: this.pressedCardKey === group.planId ? MotionTokens.PRESS_PRIMARY : 1
    })
    .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
    .accessibilityText(group.name + (this.isCurrentGroup(group) ? (this.isEnglish ? ', current' : '，当前使用') : ''))
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedCardKey = group.planId
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedCardKey = ''
      }
    })
    .onClick(() => {
      this.getUIContext().getRouter().pushUrl({
        url: AppRoutes.PLAN_GROUP_DETAIL,
        params: {
          planId: group.planId
        }
      })
    })
  }
}
