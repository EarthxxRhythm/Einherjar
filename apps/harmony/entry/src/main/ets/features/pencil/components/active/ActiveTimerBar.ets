/**
 * ActiveTimerBar - 训练页顶部条（计时 + 动作切换 + 组胶囊）。
 *
 * 从 ActiveContent 的 activeTop / switchIcon / collapseButton / topTimer / setPills 拆出。
 *
 * 拆出的是展示与按压态；语义仍在调用方：
 * - 「收起训练」只上抛 onCollapse，落草稿留在调用方（草稿生命周期不跨组件）；
 * - 切换动作只上抛 onChoose，名称/卡片的补间状态（nameShift / nameOpacity / cardFlipAngle）由调用方驱动；
 * - 弹层开合是 @Link：调用方的 chooseExercise 需要把它置 false，双向绑定保持原语义。
 *
 * 胶囊三态由调用方算成 pillStates 传入：2 = 已完成（实心）、1 = 当前组（呼吸描边）、0 = 未做。
 * 逐格判定口径（含长按提前结束后整行切完成态）留在调用方，这里只做形态。
 */
import { FontTokens, MotionTokens } from '../../../../common/styles/DesignTokens'
import { PrototypeTokens } from '../../../../common/styles/PrototypeTokens'

// 动作切换图标（24×24 设计坐标，与渲染尺寸 1:1，与安卓 ActiveScreen 的 SwitchIcon 同源）。
//
// 收起态是菜单三横线（☰，y = 7 / 12 / 17、长 15），展开态是 X（两条对角线过中心 (12,12)、
// 长 √288 ≈ 16.97）：上横线转到 +45° 并上移到中心，成为「左上 → 右下」那条；下横线转到 −45°
// 同理；中横线两端向中心收拢到零长并淡出。
//
// 不复用「小坐标 + 缩放」：缩放会让三条横线落在非整数像素上，抗锯齿程度各不相同，
// 看上去一条深一条浅。坐标取整数、渲染尺寸取 1:1，三条线就是同一张脸。
//
// 不再用 chevron：顶栏左侧的「收起训练」已经是一个 chevron-down，同一个字形在同一行承担
// 「离开」与「切换」两种语义，而误触两者的代价并不对称。三横线＝菜单，形状上分得开，
// 也正是这个按钮真正在做的事。
const SWITCH_ICON_SIZE: number = 24
const SWITCH_ICON_STROKE: number = 2.6
/** 三横线：线长，以及上下两条横线到中心的距离 */
const SWITCH_ICON_BAR_LEN: number = 15
const SWITCH_ICON_BAR_SHIFT: number = 5
/** X 的对角线长 √288 ≈ 16.97 */
const SWITCH_ICON_CROSS_LEN: number = 16.97
/**
 * 线条色：60% 白与顶栏底色（SCRIM_DEEP ≈ #0A0D12）合成后的等效实色。
 *
 * 不用半透明白：X 态两条对角线在中心交叉，交叠处会再合成一次 alpha
 * （1 − (1 − .6)² ≈ .84），交叉点显眼地比线身亮——「线条明暗不一」的主因。
 * 合成成实色后，交叉与线身是同一个值，怎么叠都不变。
 */
const SWITCH_ICON_INK: string = '#9D9EA0'

// 组胶囊：一个胶囊 = 一组（当前动作的目标组数）。高 26，整行等分铺满。
// 组数多时靠 SET_PILL_MIN_WIDTH 兜底：宽度退到与高度相等（正圆点），不再继续变扁。
const SET_PILL_HEIGHT: number = 26
const SET_PILL_GAP: number = 8
// 取 26（= 高度）而不是 44：360dp 屏、左右 18 内边距、间距 8 时，
// 可用宽 324 只撑得住 6 组每格 47；第 7 组起每格算下来 39，顶穿 44 就溢出，
// 而 39 以下到 26 这一段仍是「格」的形状，25 以下才退化成细缝——所以下限压在 26。
const SET_PILL_MIN_WIDTH: number = 26

function formatClock(totalSeconds: number): string {
  const minutes: number = Math.floor(totalSeconds / 60)
  const seconds: number = totalSeconds % 60
  const mm: string = minutes < 10 ? '0' + minutes.toString() : minutes.toString()
  const ss: string = seconds < 10 ? '0' + seconds.toString() : seconds.toString()
  return mm + ':' + ss
}

@Component
export struct ActiveTimerBar {
  /** 当前动作名（顶栏中部，切换时上滑淡出/升入）。 */
  @Prop exerciseLabel: string = ''
  /** 名称滚动替换位移：0 → -28 旧名上滑淡出；28 → 0 新名升入。 */
  @Prop nameShift: number = 0
  @Prop nameOpacity: number = 1
  /** 本场已用时长（秒）。 */
  @Prop elapsedSeconds: number = 0
  /** 呼吸点/描边节拍（调用方的 pulseTimer 每半周期翻转）。 */
  @Prop livePulseLow: boolean = false
  /** 每组一个胶囊的状态：2 已完成、1 当前组、0 未做；空数组 = 本动作已结束。 */
  @Prop pillStates: number[] = []
  /** 弹层里的动作名列表。 */
  @Prop exerciseNames: string[] = []
  /** 弹层里被选中的动作下标。 */
  @Prop selectedIndex: number = 0
  /** 弹层开合（调用方 chooseExercise 会置 false，故走双向绑定）。 */
  @Link showExercisePicker: boolean

  /** 收起训练：落草稿与返回由调用方处理。 */
  onCollapse: () => void = (): void => {}
  /** 选中动作：动画与自动前进的取消由调用方处理。 */
  onChoose: (index: number) => void = (index: number): void => {}

  /** 动作切换图标的按压态（仅图标缩放，不缩整行：整行含动作名，缩了会抓不住重点）。 */
  @State private switchPressed: boolean = false
  @State private collapsePressed: boolean = false

  build() {
    Column({ space: 10 }) {
      Row() {
        this.collapseButton()
        Row({ space: 6 }) {
          Text(this.exerciseLabel)
            .fontFamily('Noto Sans SC')
            .fontSize(20)
            // 视觉审查 P1：限制系统字号放大（顶栏行高 44 固定，动作名放大即溢出）
            .maxFontScale(FontTokens.MAX_SCALE)
            .fontWeight(FontWeight.Bold)
            .fontColor(PrototypeTokens.TEXT_HI)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .opacity(this.nameOpacity)
            .translate({ y: this.nameShift })
          this.switchIcon()
        }
        .layoutWeight(1)
        .height(44)
        .justifyContent(FlexAlign.Center)
        .accessibilityText(this.showExercisePicker ? '切换动作，已展开' : '切换动作')
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.switchPressed = true
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.switchPressed = false
          }
        })
        .onClick(() => {
          this.showExercisePicker = !this.showExercisePicker
        })
        .bindPopup(this.showExercisePicker, {
          builder: (): void => {
            this.exercisePickerList()
          },
          placement: Placement.Bottom,
          popupColor: '#13161A',
          backgroundBlurStyle: BlurStyle.NONE,
          enableArrow: true,
          autoCancel: true,
          mask: true,
          // 点遮罩 / 按返回键关闭时 ArkUI 只回调、不改绑定的 @State。不同步的话图标会停在 X，
          // 后续翻转读到的是过期状态，图标与菜单会错开一拍。
          onStateChange: (e) => {
            this.showExercisePicker = e.isVisible
          },
          radius: 16
          // 不设 width：动作名长短差别大，固定宽度必然一边留空（140 时最长项只占 66dp）。
          // 内容有多宽菜单就多宽，上限由列表容器 Column 的 constraintSize(maxWidth) 兜住；
          // 安卓侧用 onSizeChanged 回写实测宽度，实现同一效果。
        })
        this.topTimer()
      }
      .width('100%')
      .height(44)
      .alignItems(VerticalAlign.Center)

      this.setPills()
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 10, bottom: 10 })
    // 原型 .wo-top: rgba(10,13,18,.96)。ArkUI 的 8 位色是 #AARRGGBB，
    // 曾误按 #RRGGBBAA 写成 #0A0D12F5（= 4% 透明 + RGB(13,18,245)），顶栏因此比主体偏蓝。
    .backgroundColor(PrototypeTokens.SCRIM_DEEP)
    .border({ width: { bottom: 1 }, color: PrototypeTokens.WHITE_A06 })
  }

  /**
   * 动作切换图标：收起态菜单三横线，展开态 X，两态之间是真正的路径形变。
   *
   * 用两条 ±45° 线段而不是 Path + commands：commands 是构造参数，不可补间。
   * 这两条线段的端点恰好就是两态的端点，且两态方向都是 ±45°，
   * 于是「段长 + 段心位移」的线性补间与端点线性插值逐帧等价——观感同逐帧重绘路径，
   * 实现上只是两个普通属性的隐式动画。
   *
   * 位移用 offset 而不是 translate：offset 是纯绘制偏移、不入 transform 矩阵，
   * 与 rotate 恒等解耦（同 SegmentedPill.slider 的 width + offset 同期补间先例）。
   * 角度补间在 ArkUI 是合法属性动画——先例见 PlanContent 卡片堆叠的
   * rotate({ angle: this.rel(index) * 6 }) + .animation(SPRING_SETTLE)。
   */
  @Builder
  private switchIcon() {
    Stack({ alignContent: Alignment.Center }) {
      // 上横线 → X 的「左上 → 右下」
      Row()
        .width(this.showExercisePicker ? SWITCH_ICON_CROSS_LEN : SWITCH_ICON_BAR_LEN)
        .height(SWITCH_ICON_STROKE)
        .borderRadius(SWITCH_ICON_STROKE / 2)
        .backgroundColor(SWITCH_ICON_INK)
        .offset({ y: this.showExercisePicker ? 0 : -SWITCH_ICON_BAR_SHIFT })
        .rotate({ angle: this.showExercisePicker ? 45 : 0 })
        .animation({ duration: MotionTokens.DURATION_COLOR_FAST, curve: MotionTokens.EASE_MOTION })
      // 中横线：两端向中心收拢到零长并淡出
      Row()
        .width(this.showExercisePicker ? 0 : SWITCH_ICON_BAR_LEN)
        .height(SWITCH_ICON_STROKE)
        .borderRadius(SWITCH_ICON_STROKE / 2)
        .backgroundColor(SWITCH_ICON_INK)
        .opacity(this.showExercisePicker ? 0 : 1)
        .animation({ duration: MotionTokens.DURATION_COLOR_FAST, curve: MotionTokens.EASE_MOTION })
      // 下横线 → X 的「左下 → 右上」
      Row()
        .width(this.showExercisePicker ? SWITCH_ICON_CROSS_LEN : SWITCH_ICON_BAR_LEN)
        .height(SWITCH_ICON_STROKE)
        .borderRadius(SWITCH_ICON_STROKE / 2)
        .backgroundColor(SWITCH_ICON_INK)
        .offset({ y: this.showExercisePicker ? 0 : SWITCH_ICON_BAR_SHIFT })
        .rotate({ angle: this.showExercisePicker ? -45 : 0 })
        .animation({ duration: MotionTokens.DURATION_COLOR_FAST, curve: MotionTokens.EASE_MOTION })
    }
    .width(SWITCH_ICON_SIZE)
    .height(SWITCH_ICON_SIZE)
    .scale({ x: this.switchPressed ? 0.88 : 1, y: this.switchPressed ? 0.88 : 1 })
    .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
  }

  /**
   * 收起按钮：纯线条 chevron-down，无底色块、无描边底、无常驻圆底（参考图左上角）。
   *
   * 用 Path 直接画折线而不是放 SVG 资源：IconTokens 的注释已写明 Image.fillColor 只换 fill、
   * 对 stroke 无效——需要随状态变色的线条图标必须自绘。
   */
  @Builder
  private collapseButton() {
    Stack({ alignContent: Alignment.Center }) {
      Path()
        .width(24)
        .height(24)
        .commands('M6 9.5 L12 15.5 L18 9.5')
        .fill(PrototypeTokens.TRANSPARENT)
        .stroke(PrototypeTokens.ACCENT)
        .strokeWidth(2.2)
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        // chevron 沿「收起」方向下移 2vp：按压方向反馈（对齐安卓 CollapseButton 的 chevronDip）。
        .offset({ y: this.collapsePressed ? 2 : 0 })
    }
    .width(44)
    .height(44)
    .scale({ x: this.collapsePressed ? MotionTokens.PRESS_ICON : 1, y: this.collapsePressed ? MotionTokens.PRESS_ICON : 1 })
    // 按压回弹弹簧（与安卓 `FtMotion.PRESS_SPRING_*` = spring(0.85, 504) 同源）。
    .animation({ curve: MotionTokens.SPRING_PRESS })
    .accessibilityText('收起训练')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.collapsePressed = true
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.collapsePressed = false
      }
    })
    .onClick(() => {
      this.onCollapse()
    })
  }

  /** 顶栏右端计时器：呼吸点 +「·总时长」+ 等宽 mm:ss。 */
  @Builder
  private topTimer() {
    Row({ space: 5 }) {
      Row()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(PrototypeTokens.ACCENT)
        .opacity(this.livePulseLow ? 0.45 : 1)
        .scale({ x: this.livePulseLow ? 0.78 : 1, y: this.livePulseLow ? 0.78 : 1 })
        .animation({ duration: MotionTokens.DURATION_PULSE / 2, curve: Curve.EaseInOut })
      Text('·总时长')
        .fontFamily('Noto Sans SC')
        .fontSize(11.5)
        // 视觉审查 P1：限制系统字号放大（顶栏右端三件套并排，放大后总时长会被挤出屏宽）
        .maxFontScale(FontTokens.MAX_SCALE)
        .fontColor(PrototypeTokens.WHITE_A60)
      Text(formatClock(this.elapsedSeconds))
        .fontFamily('Geist Mono')
        .fontSize(14)
        // 视觉审查 P1：限制系统字号放大（mm:ss 是顶栏宽度预算最紧的一段）
        .maxFontScale(FontTokens.MAX_SCALE)
        .fontWeight(FontWeight.Bold)
        .fontColor(PrototypeTokens.TEXT_HI)
    }
  }

  /** 组胶囊行：当前动作每组一个胶囊，整行等分铺满。 */
  @Builder
  private setPills() {
    if (this.pillStates.length === 0) {
      // 不套描边壳：胶囊的语义是「一格一组」，用一个壳装一句话会让这一行读成第 N+1 格。
      Text('本动作已结束')
        .fontFamily('Noto Sans SC')
        .fontSize(12)
        .fontColor(PrototypeTokens.WHITE_A40)
        .width('100%')
        .height(SET_PILL_HEIGHT)
        .textAlign(TextAlign.Center)
    } else {
      // 行尾不再放 n/total：组号在演示卡 caption（「第 N 组 · 正式组」）与记录分组头（「n 组」）
      // 各有一份，胶囊再来一份是第三重编码，还占掉约 30dp——6 组时每格从 54 被压到 47。
      // 「共几组」本来就能数格数读出来，这个比值不带来新信息。
      Row({ space: SET_PILL_GAP }) {
        ForEach(this.pillStates, (state: number, index: number) => {
          this.setPill(state, index)
        }, (state: number, index: number) => 'set_' + index.toString() + '_' + state.toString())
      }
      .width('100%')
    }
  }

  /** 单个组胶囊：已完成实心 accent、当前组呼吸描边、未做灰底。纯形态，不标数字。 */
  @Builder
  private setPill(state: number, index: number) {
    Row()
      .height(SET_PILL_HEIGHT)
      .constraintSize({ minWidth: SET_PILL_MIN_WIDTH })
      .layoutWeight(1)
      // 三态底色：已完成填满 ACCENT、当前组极淡 ACCENT（「下一个待填满的位置」）、未做玻璃灰。
      // 当前组原先是透明底 + 虚线描边——26 高的细条上虚线只剩一两个 dash，
      // 读起来像「描边没画好」而不是「进行中」，改实线 + 淡底后层级才立得住。
      .backgroundColor(
        state === 2
          ? PrototypeTokens.ACCENT
          : (state === 1 ? PrototypeTokens.ACCENT_A12 : PrototypeTokens.WHITE_A03)
      )
      .borderRadius(999)
      .border({
        width: state === 2 ? 0 : (state === 1 ? 1.5 : 1),
        // 当前组的描边跟着顶栏计时点同一个拍子呼吸（livePulseLow，800ms 半周期）。
        // 只动描边、不动底色：填充变暗会被读成「这一组的完成度退回去了」。
        // 同频而不是另起周期，是让两处读成同一个「系统在走」的节拍，不是两团互相盖住的噪音。
        color: state === 1
          ? (this.livePulseLow ? PrototypeTokens.ACCENT_A45 : PrototypeTokens.ACCENT)
          : PrototypeTokens.WHITE_A10,
        style: BorderStyle.Solid
      })
      // 不渲染数字后，组号与三态都只保留在无障碍描述里
      .accessibilityText('第 ' + (index + 1).toString() + ' 组，' + this.setPillStateLabel(state))
      .animation({ duration: MotionTokens.DURATION_MARKER, curve: MotionTokens.EASE_MOTION })
  }

  /** 胶囊的状态词：视觉上只有两态（实心 / 未做），读屏也只需两态。 */
  private setPillStateLabel(state: number): string {
    if (state === 2) {
      return '已完成'
    }
    return state === 1 ? '进行中' : '未开始'
  }

  /** 动作切换弹层内容：当前项右侧带对勾。 */
  @Builder
  private exercisePickerList() {
    Column() {
      ForEach(this.exerciseNames, (name: string, index: number) => {
        Row() {
          Text(name)
            .fontFamily('Noto Sans SC')
            .fontSize(14)
            .fontColor(index === this.selectedIndex ? PrototypeTokens.ACCENT : PrototypeTokens.WHITE_A70)
            // 不用 layoutWeight(1)：那会把勾选推到行尾，中间留一大片空档。
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (index === this.selectedIndex) {
            Text('✓')
              .fontFamily('HarmonyOS Sans')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(PrototypeTokens.ACCENT)
              .margin({ left: 6 })
          }
        }
        .width('100%')
        .height(48)
        .padding({ left: 14, right: 14 })
        .backgroundColor(index === this.selectedIndex ? PrototypeTokens.ACCENT_A10 : PrototypeTokens.TRANSPARENT)
        .onClick(() => {
          this.onChoose(index)
        })
      }, (name: string, index: number) => 'picker_' + index.toString() + '_' + name)
    }
    // 不设 width：宽度由最宽的一行决定（与安卓 widthIn(max) 同口径），
    // 上限 200 防止超长动作名把菜单撑到屏幕边。
    .constraintSize({ minWidth: 132, maxWidth: 200 })
    .padding({ top: 6, bottom: 6 })
  }
}
