/**
 * ActiveExerciseCard - 当前动作演示卡 + 本动作组列表（纯展示）。
 *
 * 从 ActiveContent 的 demoCard / demoVisual / setList 拆出。
 *
 * 全部输入是已经算好的展示值：演示卡标题条的组况文案（captionText）由调用方按
 * 「真·练满 / 长按提前结束 / 进行中」三态给出——这个判据需要 activeState，属状态机，
 * 留在调用方；本组件不碰训练状态、不碰草稿。
 */
import { MediaTokens } from '../../../../common/styles/DesignTokens'
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'
import { ExerciseDemoImage } from '../../../../components/ExerciseDemoImage'
import { WeightUnit } from '../../../../common/services/UserProfileService'
import { kgToDisplay, weightUnitLabel } from '../../../../common/utils/WeightUtils'
import { ActiveExerciseRecordGroup, ActiveSetRecord } from '../ActiveSetRecordModel'

// 动作演示卡（容器）高度。原型 .demo-card 为 230，此处有意加高以留出更多版面；
// 标题条固定在距底 56 处，与原型同口径。
const DEMO_CARD_HEIGHT: number = 280
// 演示图自身尺寸，与容器高度解耦——容器加高时图不跟着放大（素材仅 180×180，
// 放大会变糊）。图在容器内居中。
const DEMO_MEDIA_SIZE: number = 230
// 实拍素材的圆角。实拍照无白底、是矩形实景，须靠圆角收敛；收编到 MediaTokens.RADIUS_INLINE（16），
// 与 demoCard 的标题条一致，不引入新视觉值。
const DEMO_PHOTO_RADIUS: number = MediaTokens.RADIUS_INLINE
// 记录分组卡的玻璃填充（3.1% 白）：与首页卡片同族的中性半透明面，值取自原实现。
const GROUP_CARD_FILL: string = '#06FFFFFF'

@Component
export struct ActiveExerciseCard {
  /** 当前动作名（演示卡标题条左侧与演示图无障碍描述共用）。 */
  @Prop exerciseLabel: string = ''
  /** 角标「当前动作 / 动作总数」；无训练数据时为空串。 */
  @Prop badgeText: string = ''
  /** 标题条右侧组况文案（三态由调用方判定）。 */
  @Prop captionText: string = ''
  /** 演示素材源（gif/svg 的 rawfile 路径）。 */
  @Prop gifSource: string = ''
  /** 是否实拍风格素材（决定 Cover/Contain 与圆角）。 */
  @Prop usesPhotoStyle: boolean = false
  /** 切换动作时的 Y 轴翻转角（0 → 90 → -90 → 0，中段换内容）。 */
  @Prop flipAngle: number = 0
  /** 当前动作的组记录（0 或 1 个分组）。 */
  @Prop recordGroups: ActiveExerciseRecordGroup[] = []
  /** 展示单位（重量按它换算显示）。 */
  @Prop displayUnit: WeightUnit

  /**
   * 演示卡容器高度。
   *
   * 默认 280 = 原型 `demo-card` 的加高版。窄屏（320vp）由调用方按可用高度传更小的值：
   * 卡高 280 + 组行在 320×533vp 上会超出滚动视口，把「第 1 组 · 正式组」截在视口下沿半行，
   * 紧挨下方 dock 面板，读起来像叠在面板上——实际是内容比视口高，不是叠层。
   * caption 贴在卡底上方 56，所以两者必须同源走 `demoHeight`。
   */
  @Prop demoHeight: number = DEMO_CARD_HEIGHT

  build() {
    Column({ space: 14 }) {
      this.demoCard()
      this.setList()
    }
    .width('100%')
  }

  /** 已记录组的重量展示文本（显示单位下的整数，基准值仍为 kg）。 */
  private displayWeightText(weightKg: number): string {
    return Math.round(kgToDisplay(weightKg, this.displayUnit)).toString()
  }

  @Builder
  private demoCard() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 卡面不设底色：素材已收敛为实拍单一来源，由 demoVisual 的圆角容器承载，
      // 图与卡片边界一致，不出现白色面板。
      Column()
        .width('100%')
        .height('100%')

      this.demoVisual()

      Row({ space: 6 }) {
        Text('动作')
          .fontFamily('Noto Sans SC')
          .fontSize(11)
          .fontColor(PrototypeTokens.WHITE_A60)
        Text(this.badgeText)
          .fontFamily('Geist Mono')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.ACCENT)
      }
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      // 原型 .demo-position: rgba(8,13,17,.82)（同族笔误，原为 #080D11D1）
      .backgroundColor(PrototypeTokens.SCRIM_DARK)
      .borderRadius(999)
      .border({ width: 1, color: PrototypeTokens.WHITE_A10 })
      .position({ x: 14, y: 14 })

      Row() {
        Text(this.exerciseLabel)
          .fontFamily('Noto Sans SC')
          .fontSize(18)
          .lineHeight(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.TEXT_HI)
        // 三态文案见 captionText：真·练满 / 提前结束 / 进行中。
        // 前两者都满足「已录满」，只看它会把「放弃剩余组」报成「本动作完成」。
        Text(this.captionText)
          .fontFamily('Noto Sans SC')
          .fontSize(12)
          .lineHeight(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(PrototypeTokens.ACCENT)
      }
      .width(326)
      .height(42)
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .justifyContent(FlexAlign.SpaceBetween)
      // 原型 .demo-caption: rgba(8,13,17,.82)（同族笔误，原为 #080D11D1）
      .backgroundColor(PrototypeTokens.SCRIM_DARK)
      .borderRadius(16)
      .border({ width: 1, color: PrototypeTokens.WHITE_A08 })
      .position({ x: 14, y: this.demoHeight - 56 })
    }
    .width('100%')
    .height(this.demoHeight)
    .borderRadius(28)
    .border({ width: 1, color: PrototypeTokens.WHITE_A08 })
    .clip(true)
    // 切换动作时沿 Y 轴翻面：0 → 90 → -90 → 0，中段（侧对屏幕时）替换素材
    .rotate({ y: 1, angle: this.flipAngle, centerX: '50%', centerY: '50%' })
  }

  @Builder
  private demoVisual() {
    // 动作演示内嵌 GIF：素材已收敛为 free-exercise-db 实拍单一来源
    // （rawfile/exercise-gifs-photo），全彩矩形实景、无白底，须 Cover + 圆角收敛。
    // 容器为正方形且按 DEMO_MEDIA_SIZE 定尺寸居中——容器高度变化不会放大素材。
    // 占位 / 淡入 / 失败回退由 ExerciseDemoImage 统一承担（此前这里两者皆无：
    // 加载失败就是一块空白方框，首帧解码前卡片会跳一下）。
    Row() {
      ExerciseDemoImage({
        source: this.gifSource,
        photoStyle: this.usesPhotoStyle,
        radius: DEMO_PHOTO_RADIUS,
        fit: this.usesPhotoStyle ? ImageFit.Cover : ImageFit.Contain,
        fixedSize: DEMO_MEDIA_SIZE,
        label: this.exerciseLabel + ' 动作演示'
      })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private setList() {
    Column({ space: 10 }) {
      if (this.recordGroups.length === 0) {
        Column() {
          Text('还没有完成组')
            .fontFamily('Noto Sans SC')
            .fontSize(13)
            .fontColor(PrototypeTokens.WHITE_A54)
        }
        .width('100%')
        .height(52)
        .justifyContent(FlexAlign.Center)
        .border({ width: 1, color: PrototypeTokens.WHITE_A10, style: BorderStyle.Dashed })
        .borderRadius(14)
      } else {
        ForEach(this.recordGroups, (group: ActiveExerciseRecordGroup) => {
          Column({ space: 8 }) {
            Row() {
              Text(group.exerciseName)
                .fontFamily('Noto Sans SC')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(PrototypeTokens.WHITE_A70)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(group.sets.length.toString() + ' 组')
                .fontFamily('Geist Mono')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(PrototypeTokens.ACCENT)
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            ForEach(group.sets, (record: ActiveSetRecord) => {
              Row() {
                Text('第 ' + record.setNumber.toString() + ' 组')
                  .fontFamily('Noto Sans SC')
                  .fontSize(13)
                  .fontColor(PrototypeTokens.WHITE_A70)
                Text(this.displayWeightText(record.weight) + ' ' + weightUnitLabel(this.displayUnit) + ' × ' + record.reps.toString())
                  .fontFamily('Geist Mono')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(PrototypeTokens.TEXT_HI)
                Text('✓')
                  .fontFamily('HarmonyOS Sans')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(PrototypeTokens.ACCENT)
              }
              .width('100%')
              .height(40)
              .padding({ left: 10, right: 10 })
              .justifyContent(FlexAlign.SpaceBetween)
              .borderRadius(10)
              .border({ width: 1, color: PrototypeTokens.WHITE_A08 })
              .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 6 })))
            }, (record: ActiveSetRecord) => record.setNumber.toString())
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 10, bottom: 12 })
          .backgroundColor(GROUP_CARD_FILL)
          .borderRadius(16)
          .border({ width: 1, color: PrototypeTokens.WHITE_A06 })
        }, (group: ActiveExerciseRecordGroup) => group.plannedExerciseId)
      }
    }
    .width('100%')
  }
}
