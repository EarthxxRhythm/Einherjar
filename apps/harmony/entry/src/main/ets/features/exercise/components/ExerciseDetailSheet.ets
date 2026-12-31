/**
 * ExerciseDetailSheet —— 动作详情弹层（动作库与计划详情共用同一实现）。
 *
 * 此前这块 UI 是 ExerciseLibraryPage 的页内 buildSheet，计划详情点动作行则
 * pushUrl 到旧动作详情全页，两处语汇与内容不一致。现统一抽到
 * 本组件：宿主只传 exerciseId 并控制显隐，内容按 id 从 ContentRepository
 * 装配（与动作库原 toExerciseItem 同口径：part/muscles 取主肌群名，
 * tip 取详情首条要点），媒体经 ExerciseGifCatalog 解析。
 *
 * 宿主差异只保留两处、都经 prop 显式传入：
 * - geometryId：动作库传卡片的共享元素 id（卡片原位放大到居中）；
 *   计划详情传空串，面板只走淡入，不与动作行做共享元素转场。
 * - showCta：动作库显示「加入训练计划」；计划详情已在计划内，不显示
 *   （避免一个并不落库的假加入动作）。
 *
 * 诚实空态：id 在内容库无对应动作时只显示未找到提示与关闭钮；
 * 无演示素材（路径为空或加载失败）显示占位图与「暂无演示」徽标；
 * 无要点 / 字段为空时显示「暂无动作要点」/「暂未标注」，不留空白假装有数据。
 *
 * 层级与手势：本组件自带全屏遮罩（点击关闭）+ 居中承载层（hitTest None，
 * 点空白落到遮罩），宿主把它放在页面 Stack 的上层即可盖住底栏/CTA。
 * 系统返回键由宿主页面（@Entry）的 onBackPress 先关弹层，见两处宿主。
 */
import { MediaTokens, MotionTokens } from '../../../common/styles/DesignTokens'
import { ExerciseDemoImage } from '../../../components/ExerciseDemoImage'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'
import ContentRepository, {
  ExerciseDetailViewModel,
  ExerciseLibraryItem
} from '../../../shared/services/ContentRepository'
import ExerciseGifCatalog from '../../../shared/services/ExerciseGifCatalog'
import { demoAspectForExerciseId } from '../../../shared/services/ExerciseDemoAspect'

/** 弹层配色（原 ExerciseLibraryPage.LibPalette 的 sheet 相关成员，值一字不改）。 */
class SheetPalette {
  static readonly ACCENT: string = PrototypeTokens.ACCENT               // 委托
  static readonly ON_ACCENT: string = PrototypeTokens.TEXT_ON_ACCENT    // 委托
  static readonly TEXT_HI: string = PrototypeTokens.TEXT_HI             // 委托
  static readonly WHITE_70: string = PrototypeTokens.WHITE_A70          // 委托
  static readonly WHITE_62: string = PrototypeTokens.WHITE_A62          // 委托
  static readonly WHITE_54: string = PrototypeTokens.WHITE_A54          // 委托
  static readonly HAIRLINE: string = PrototypeTokens.WHITE_A06          // 委托
  static readonly SHEET_BG: string = '#0E1316'
  static readonly GLASS_CLOSE_BG: string = 'rgba(255,255,255,0.06)'
  static readonly BACKDROP: string = 'rgba(4,7,9,0.55)'
  static readonly TAG_BG: string = 'rgba(80,236,167,0.12)'
  static readonly BADGE_BG: string = 'rgba(7,10,12,0.62)'
  static readonly MEDIA_BG_SHEET: string = 'rgba(255,255,255,0.045)'
}

@Component
export struct ExerciseDetailSheet {
  /** 内容库动作 id；变化时重新装配（宿主通常在打开前就设好）。 */
  @Prop @Watch('resolveExercise') exerciseId: string = ''
  /** 共享元素转场 id；空串表示无共享元素（只淡入）。 */
  @Prop geometryId: string = ''
  /** 是否显示底部 CTA（动作库 true，计划详情 false）。 */
  @Prop showCta: boolean = true
  /** CTA 进行中态（文案与禁用由宿主口径决定）。 */
  @Prop ctaBusy: boolean = false
  /**
   * 宿主已知的媒体失败标记（动作库与列表卡共用一个失败集合）；
   * 计划详情恒传 false，失败由本组件内部状态兜底占位。
   */
  @Prop gifFailed: boolean = false

  onClose?: () => void
  onCta?: () => void
  onGifFailed?: () => void

  @State private found: boolean = false
  @State private name: string = ''
  @State private part: string = ''
  @State private equipment: string = ''
  @State private level: string = ''
  @State private muscles: string = ''
  @State private tip: string = ''
  @State private mediaSource: string = ''
  @State private photoStyle: boolean = true
  @State private mediaFailed: boolean = false
  @State private demoAspect: number = 3 / 4
  @State private pressedClose: boolean = false
  @State private pressedCta: boolean = false

  aboutToAppear(): void {
    this.resolveExercise()
  }

  /** 按 exerciseId 从内容库装配展示字段；无对应动作时 found=false 走空态。 */
  private resolveExercise(): void {
    this.mediaFailed = false
    const items: ExerciseLibraryItem[] = ContentRepository.getExerciseLibraryItems()
    let matched: ExerciseLibraryItem | undefined = undefined
    for (let index = 0; index < items.length; index++) {
      if (items[index].exerciseId === this.exerciseId) {
        matched = items[index]
        break
      }
    }
    if (matched === undefined) {
      this.found = false
      this.name = ''
      this.part = ''
      this.equipment = ''
      this.level = ''
      this.muscles = ''
      this.tip = ''
      this.mediaSource = ''
      return
    }
    this.found = true
    this.name = matched.name
    this.part = matched.primaryMuscleName
    this.muscles = matched.primaryMuscleName
    this.equipment = matched.equipmentText
    this.level = matched.difficultyText
    const detail: ExerciseDetailViewModel | undefined =
      ContentRepository.getExerciseDetailViewModel(matched.exerciseId)
    this.tip = detail !== undefined && detail.cues.length > 0 ? detail.cues[0] : ''
    this.mediaSource = ExerciseGifCatalog.resolveDemoSourceByExerciseId(matched.exerciseId)
    this.photoStyle = ExerciseGifCatalog.usesPhotoStyleByExerciseId(matched.exerciseId)
    this.demoAspect = demoAspectForExerciseId(matched.exerciseId)
  }

  private hasMedia(): boolean {
    return this.mediaSource.length > 0 && !this.gifFailed && !this.mediaFailed
  }

  private tags(): string[] {
    const result: string[] = []
    if (this.part.length > 0) {
      result.push(this.part)
    }
    if (this.equipment.length > 0) {
      result.push(this.equipment)
    }
    if (this.level.length > 0) {
      result.push(this.level)
    }
    return result
  }

  private requestClose(): void {
    if (this.onClose !== undefined) {
      this.onClose()
    }
  }

  private requestCta(): void {
    if (this.onCta !== undefined) {
      this.onCta()
    }
  }

  private markMediaFailed(): void {
    this.mediaFailed = true
    if (this.onGifFailed !== undefined) {
      this.onGifFailed()
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 遮罩：点击关闭（与动作库原实现一致）。
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(SheetPalette.BACKDROP)
        .transition(TransitionEffect.OPACITY.animation({
          duration: MotionTokens.DURATION_OVERLAY,
          curve: MotionTokens.EASE_MOTION
        }))
        .onClick(() => {
          this.requestClose()
        })

      // 居中承载层：自身不拦截命中，点空白仍落到遮罩关闭。
      Column() {
        this.buildPanel()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 16, right: 16 })
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private buildCloseButton() {
    Column() {
      SymbolGlyph($r('sys.symbol.xmark'))
        .fontSize(18)
        .fontColor([SheetPalette.WHITE_70])
    }
    .width(36)
    .height(36)
    .borderRadius(18)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(SheetPalette.GLASS_CLOSE_BG)
    .accessibilityText('关闭动作详情')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedClose = true
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedClose = false
      }
    })
    .scale({
      x: this.pressedClose ? MotionTokens.PRESS_ICON : 1,
      y: this.pressedClose ? MotionTokens.PRESS_ICON : 1
    })
    .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
    .onClick(() => {
      this.requestClose()
    })
  }

  @Builder
  private buildRow(key: string, value: string) {
    Row() {
      Text(key)
        .fontSize(13)
        .fontColor(SheetPalette.WHITE_54)

      Text(value.length > 0 ? value : '暂未标注')
        .layoutWeight(1)
        .fontSize(13)
        .fontWeight(600)
        .fontColor(SheetPalette.TEXT_HI)
        .textAlign(TextAlign.End)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
    .border({ width: { bottom: 1 }, color: SheetPalette.HAIRLINE })
  }

  @Builder
  private buildMedia() {
    // 演示框画幅按姿势自适应（ExerciseDemoAspect：站立 3:4 / 坐姿 1:1 / 躺卧 16:9）。
    // 竖屏档宽度收至 93% 使框高约 440vp 上限（与 Android 端 440dp 上限对等），
    // 水平居中；素材同档生产，Contain 不裁切。占位块同档。
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (!this.hasMedia()) {
          Column() {
            Image($rawfile('pencil-lucide-dumbbell.svg'))
              .width(MediaTokens.PLACEHOLDER_ICON)
              .height(MediaTokens.PLACEHOLDER_ICON)
              .fillColor(MediaTokens.PLACEHOLDER_ICON_COLOR)
          }
          .width('100%')
          .aspectRatio(this.demoAspect)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .borderRadius(MediaTokens.RADIUS_GRID)
        } else {
          ExerciseDemoImage({
            source: this.mediaSource,
            photoStyle: this.photoStyle,
            radius: MediaTokens.RADIUS_GRID,
            aspect: this.demoAspect,
            fit: ImageFit.Contain,
            label: this.name + ' 动作演示',
            onFailed: () => {
              this.markMediaFailed()
            }
          })
        }

        Text(this.hasMedia() ? '动作演示' : '暂无演示')
          .fontSize(11)
          .fontWeight(600)
          .fontColor(SheetPalette.TEXT_HI)
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .backgroundColor(SheetPalette.BADGE_BG)
          .borderRadius(999)
          .margin({ left: 10, top: 10 })
      }
      .width(this.demoAspect < 1 ? '93%' : '100%')
      .backgroundColor(SheetPalette.MEDIA_BG_SHEET)
      .borderRadius(14)
      .clip(true)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .margin({ bottom: 16 })
  }

  @Builder
  private buildPanel() {
    Column() {
      if (!this.found) {
        Row({ space: 12 }) {
          Text('未找到该动作')
            .layoutWeight(1)
            .fontSize(21)
            .fontWeight(FontWeight.Bold)
            .fontColor(SheetPalette.TEXT_HI)
            .lineHeight(25)

          this.buildCloseButton()
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        Text('该动作暂无详情数据。')
          .width('100%')
          .fontSize(13)
          .lineHeight(22)
          .fontColor(SheetPalette.WHITE_62)
          .margin({ top: 14 })
      } else {
        this.buildMedia()

        Row({ space: 12 }) {
          Text(this.name)
            .layoutWeight(1)
            .fontSize(21)
            .fontWeight(FontWeight.Bold)
            .fontColor(SheetPalette.TEXT_HI)
            .lineHeight(25)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          this.buildCloseButton()
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.tags(), (tag: string) => {
            Text(tag)
              .fontSize(11.5)
              .fontWeight(600)
              .fontColor(SheetPalette.ACCENT)
              .padding({ left: 11, right: 11, top: 4, bottom: 4 })
              .backgroundColor(SheetPalette.TAG_BG)
              .borderRadius(999)
              .margin({ right: 7, bottom: 7 })
          }, (tag: string) => tag)
        }
        .width('100%')
        .margin({ top: 12, bottom: -7 })

        Column() {
          this.buildRow('目标肌群', this.muscles)
          this.buildRow('器械', this.equipment)
          this.buildRow('难度', this.level)
        }
        .width('100%')
        .margin({ top: 6 })

        Text(this.tip.length > 0 ? this.tip : '暂无动作要点')
          .width('100%')
          .fontSize(13)
          .lineHeight(22)
          .fontColor(SheetPalette.WHITE_62)
          .margin({ top: 14 })

        if (this.showCta) {
          Button(this.ctaBusy ? '已加入今日计划' : '加入训练计划')
            .type(ButtonType.Normal)
            .width('100%')
            .height(52)
            .margin({ top: 18 })
            .borderRadius(16)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(SheetPalette.ON_ACCENT)
            .backgroundColor(SheetPalette.ACCENT)
            .opacity(this.ctaBusy ? 0.92 : 1)
            .enabled(!this.ctaBusy)
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) {
                this.pressedCta = true
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.pressedCta = false
              }
            })
            .scale({
              x: this.pressedCta ? MotionTokens.PRESS_PRIMARY : 1,
              y: this.pressedCta ? MotionTokens.PRESS_PRIMARY : 1
            })
            .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
            .onClick(() => {
              this.requestCta()
            })
        }
      }
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 20, bottom: 20 })
    .constraintSize({ maxHeight: '84%' })
    .backgroundColor(SheetPalette.SHEET_BG)
    .borderRadius(26)
    // 共享元素转场：动作库与卡片同一 id，由卡片原位放大到居中、离场反向缩回；
    // 无 geometryId 时用本动作独有 id（无对应元素，只走下面的淡入）。
    .geometryTransition(
      this.geometryId.length > 0 ? this.geometryId : 'exercise-detail-sheet-' + this.exerciseId)
    .transition(TransitionEffect.OPACITY.animation({
      duration: MotionTokens.DURATION_MODAL_SCRIM,
      curve: MotionTokens.EASE_MOTION
    }))
  }
}
