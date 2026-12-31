/**
 * BottomTabBar —— 应用壳底部导航：左侧胶囊轨道（4 个纯图标目的地）+ 右侧独立训练键。
 *
 * ── 形态从哪来 ────────────────────────────────────────────────
 * 用户口径依次收敛：①「像 FlClash 那样丝滑」「胶囊形状」「训练单独放右侧」；②「放大图标、
 * 缩小文字」；③「缩小 tab 间距、tab 只保留图标」；④2026-12-03 定稿比例与动效（v2）。
 * F1 形态（Cindy 规格，2026-12-22 批准）= 毛玻璃胶囊 + 右侧独立训练圆钮：
 * 节距 62、滑块 48 正圆、轨道 262×60、图标 22、训练键 60、间距 10、距底 22。
 * 选中态白色系，强调绿只给训练圆钮。弹簧/拖动/jelly 逻辑不变。
 *
 * 层序不可颠倒（滑块压住轨道底、又不能遮图标）：
 *
 *   Row（整组居中，两侧留白由 resolveNavLayout 算：390vp 时各 29，320vp 时各 16）
 *     ├─ Stack  毛玻璃胶囊（参考 262×60；窄屏压格子，圆角 FULL）
 *     │    ├─ 层 1  滑块（48 正圆，白色 16%；offset 由槽位坐标驱动，可被手指拖走）
 *     │    └─ 层 2  4 枚纯图标按钮（每枚 slotWidth×48）
 *     └─ 训练圆钮（60 正圆，强调绿 + 哑铃图标 26）
 *
 * ── 动效（v2 核心）─────────────────────────────────────────
 * 规格 `design/specs/fittracker-nav-v2.md` §4，物理参数取自 FlClash 的 8 弹簧状态机。
 * 「丝滑」拆成四件可验证的事，缺一件都会读成硬切：
 *
 *   1. **按下即走**：手指落下的那一格立刻成为滑块目标（travel 弹簧），不等抬手——
 *      抬手只是「补一个斜率」，不是「开始运动」。
 *   2. **跟手与收尾两套弹簧**：拖动时用 follow（T=0.20/ζ=0.90，极硬）→ 不飘；
 *      松手换 travel（T=0.40/ζ=0.85）→ 有回弹。
 *   3. **抬起后高亮不立刻落**：等滑块到位（这里用固定 220ms 的到位窗口近似）再落——
 *      一整个轻点也会完整走完「升起—到位—回落」，约 470ms，与 iOS 同量级。
 *   4. **形变**：宽 ×(1+s)、高 ×(1−1.4s)，s 由速度与刹车推导，夹在 [−0.15, 0.20]。
 *
 * ── 形变为什么用 onTouch 差分而不是 displaySync ─────────────────
 * 规格 §5 给了两条路：优先 `@ohos.graphics.displaySync` 逐帧 tick，否则在 `onTouch`
 * 里用时间戳差分近似。**这里取后者**：displaySync 是一个持续运行的可变帧率渲染器，
 * 为「一枚滑块在拖动时的 ±20% 缩放」常驻一个独立帧源，与整套底栏的「一次点击 ~470ms
 * 生命周期」不成比例；而 onTouch 的 MOVE 事件本身就是按显示帧率下发的（真机 60/120Hz），
 * 时间戳差分得到的瞬时速度已经够用。代价是「手指停住不动」时不再有事件——
 * 用一个 60ms 的空闲定时器把形变目标归零补上这个缺口（见 `scheduleJellyRest`）。
 *
 * ── 为什么不再量宽 ───────────────────────────────────────────
 * 参考槽宽是常量 62，几何可静态推导；窄屏由 `resolveNavLayout` 压格子
 * （320vp：格 51、轨道 218、组 288、两侧各 16，恰好占满）。
 *
 * ── 边界 ─────────────────────────────────────────────────────
 * 只有 `@Link currentKey` 一个业务状态；动效状态（位移/缩放/形变）全部是本组件的私有
 * `@State`，不上抛到壳层。训练键不写 currentKey（它 pushUrl 进训练页，不是第 5 个 Tab）。
 * 图标是唯一视觉载体，所以 `accessibilityText` 是必需项而不是加分项。
 */
import {
  ColorTokens,
  MotionTokens,
  RadiusTokens,
  ShadowTokens,
  SpacingTokens,
  TouchTokens
} from '../common/styles/DesignTokens'
import { PrototypeTokens } from '../common/styles/PrototypeTokens'
import HapticFeedbackService from '../common/services/HapticFeedbackService'
import {
  clampWithRubberBand,
  highlightHoldMs,
  indicatorOffsetX,
  litTabIndex,
  maxStretch,
  NavLayout,
  resolveNavLayout,
  jellyStretch,
  NavMetrics,
  projectThrow,
  slotIndexOf,
  slotPositionAt
} from '../common/utils/NavBarGeometry'
import { NavMotionGuard } from '../common/utils/NavMotionGuard'

interface BottomTabItem {
  key: string
  /** 只用于无障碍朗读与自动化定位（视觉上不画字）。 */
  label: string
}

function createBottomTabItem(key: string, label: string): BottomTabItem {
  const item: BottomTabItem = {
    key: key,
    label: label
  }
  return item
}

/**
 * 四个导航目的地的顺序即轨道内的槽位顺序。
 *
 * `workout` 不在本表：它是动作入口（pushUrl 进训练页），没有「选中」语义，
 * 由 build 里的 `workoutButton()` 单独画在轨道右侧。
 */
const BOTTOM_TAB_ITEMS: BottomTabItem[] = [
  createBottomTabItem('home', '今日'),
  createBottomTabItem('plan', '计划'),
  createBottomTabItem('review', '回顾'),
  createBottomTabItem('profile', '我的')
]

/**
 * v3：格宽、轨道宽、两侧留白都**按屏宽求解**（`resolveNavLayout`），不再有模块级常量。
 *
 * 390dp 参考屏：格 62 / 轨道 262 / 侧 29；320dp 窄屏：格 51 / 轨道 218 / 侧 16。
 * 图标 22、滑块 48、轨道高 60、训练键 60、间距 10 是固定值，取自 `NavMetrics`。
 */
const REFERENCE_VIEWPORT: number = 390
/**
 * 轨道左/上边缘到内容区的距离 = 描边 + 内边距。
 *
 * 两件事都用它：①箭头事件坐标换算成内容坐标（`TouchObject.x` 以**边框盒**左上角为原点）；
 * ②滑块 offset 的扣减（ArkUI 子组件布局原点是**内容区原点**）。
 * **不要**只减 `CAPSULE_PAD`——那会漏掉 1px 描边。
 */
const CONTENT_INSET: number = NavMetrics.BORDER + NavMetrics.CAPSULE_PAD

/**
 * 滑块到位后高亮回落的**等待窗口**由 `NavBarGeometry.highlightHoldMs(跨格数)` 给出：
 * `clamp(220 × |Δ|, 220, 400)`。到位判据有两层，取先到者：
 *
 * 1. `animateTo` 的 `onFinish`——真正到位时回调（单格轻点 ≈ 220ms）；
 * 2. 上述窗口的看门狗定时器——**连点会打断前一段动画**，`onFinish` 可能不再回调，
 *    没有它高亮会卡在 1.06 不动。
 *
 * 两者都用一个自增 token 收口，只有「最后一段动画」有权回落，避免旧定时器把新高亮提前拍下去。
 */

/** 形变归零的空闲阈值（ms）：手指停住超过它就不再保持拉伸。 */
const JELLY_IDLE_MS: number = 60

@Preview
@Component
export struct BottomTabBar {
  @Link @Watch('onCurrentKeyChanged') currentKey: string
  workoutAction?: () => void
  /**
   * 当前屏宽下的几何。首帧先用 393dp 参考值起，`onAreaChange` 拿到真实宽度后立刻重算——
   * 这样不会出现「先按错误格宽画一帧再跳」的闪烁（差异只在窄屏/超宽屏上可见）。
   */
  @State private layout: NavLayout = resolveNavLayout(REFERENCE_VIEWPORT)

  // ── 动效状态（全部私有，不上抛） ──────────────────────────────
  /** 滑块当前槽位坐标（0 = 第 1 格中心）。由 animateTo 驱动，值即目标。 */
  @State private indicatorPos: number = 0
  /** 滑块是否可见：当前 key 不在本表（训练页等压栈态）时不画，避免「高亮第一格」的假选中。 */
  @State private indicatorVisible: boolean = false
  /** 轨道鼓起比例：按下 1.03，抬起回 1。 */
  @State private trackScale: number = 1
  /** 滑块抬起缩放：按下 1.06，到位后回 1。 */
  @State private indicatorLift: number = 1
  /** 形变量 s：宽 ×(1+s)、高 ×(1−1.4s)。 */
  @State private jelly: number = 0
  /** 按下态填充（白色 0.16 → 0.24）。 */
  @State private pressedFill: boolean = false
  /** 训练键自己的按压态（与轨道的 pressedFill 无关：它是另一枚实体）。 */
  @State private workoutPressed: boolean = false

  // ── 手势中间量（不需要触发渲染，故不是 @State） ────────────────
  private gestureActive: boolean = false
  private dragging: boolean = false
  private downContentX: number = 0
  private lastContentX: number = 0
  private lastTimestamp: number = 0
  private lastVelocity: number = 0
  private lastCrossedIndex: number = -1
  private liftTimer: number = -1
  /** 高亮回落的 token：只有最后一段动画/定时器有权回落（见 driveIndicator 注释）。 */
  private liftToken: number = 0
  private jellyTimer: number = -1
  /**
   * 拖动结束后抑制「点击」——拖到别的格再松手时，`onClick` 仍会落在**按下的那枚**按钮上，
   * 若放行就会先跳到起点格再被 UP 的提交纠正（两次导航）。用一次性开关吃掉这次点击。
   */
  private suppressTap: boolean = false

  aboutToAppear(): void {
    const index: number = this.selectedIndex()
    this.indicatorVisible = index >= 0
    if (index >= 0) {
      this.indicatorPos = index
    }
  }

  aboutToDisappear(): void {
    this.clearTimer(this.liftTimer)
    this.clearTimer(this.jellyTimer)
  }

  private clearTimer(id: number): void {
    if (id >= 0) {
      clearTimeout(id)
    }
  }

  private isCurrent(item: BottomTabItem): boolean {
    return item.key === this.currentKey
  }

  private selectedIndex(): number {
    for (let i = 0; i < BOTTOM_TAB_ITEMS.length; i++) {
      if (BOTTOM_TAB_ITEMS[i].key === this.currentKey) {
        return i
      }
    }
    // 当前 key 不在本表（训练页等压栈态）→ 不画滑块，而不是高亮第一格假装选中。
    return -1
  }

  /**
   * 图标资源按 key 取。
   *
   * 四个 `$rawfile` 字面量必须留在这里：`tools/check-icon-assets.mjs` 靠源码字面量
   * 判断「资产是否有引用」，拼字符串（`'pencil-tab-' + key + '.svg'`）会让四枚图标
   * 全部被判成孤儿。四个文件同族（Material Icons，fill-based 才可被 fillColor 染色）。
   */
  private iconResource(key: string): Resource {
    if (key === 'home') {
      return $rawfile('pencil-tab-home.svg')
    }
    if (key === 'plan') {
      return $rawfile('pencil-tab-plan.svg')
    }
    if (key === 'review') {
      return $rawfile('pencil-tab-review.svg')
    }
    return $rawfile('pencil-tab-profile.svg')
  }

  /**
   * 图标颜色：**只有滑块盖住的那一枚**是纯白，其余一律 62% 白（F1）。
   *
   * 归属按 `litTabIndex(滑块位置)` 算，不按 `currentKey`——这是「两个绿」的修法：
   * 拖动中颜色跟手走（滑块到第 2 格，第 2 枚就是主色），提交值仍只在松手时变。
   * FlClash 同构：镜片里的副本染色，镜片外全灰。
   */
  private iconColor(index: number): string {
    return litTabIndex(this.indicatorPos) === index ? ColorTokens.NAV_ACTIVE : ColorTokens.NAV_INACTIVE
  }


  /** 减少动画：弹簧换成 120ms 线性，形变/甩动/触觉一律不走。 */
  private reduced(): boolean {
    return NavMotionGuard.reduceMotion
  }

  /**
   * 把滑块推到一个槽位，可选「到位后回落高亮」。
   *
   * 两套弹簧的区别只在这里：跨格用 travel，跟手用 follow。
   * @param holdMs > 0 时挂一个高亮回落（见文件顶部说明）；0 表示不由本次驱动回落。
   */
  private driveIndicator(position: number, spring: ICurve, holdMs: number): void {
    const token: number = ++this.liftToken
    const settle = (): void => {
      if (token === this.liftToken) {
        this.indicatorLift = 1
        this.liftTimer = -1
      }
    }
    this.clearTimer(this.liftTimer)
    if (this.reduced()) {
      this.getUIContext().animateTo(
        { duration: MotionTokens.DURATION_NAV_REDUCED, curve: Curve.Linear },
        () => {
          this.indicatorPos = position
        }
      )
      // 降级：无到位等待，直接回落（规格 §4 第 7 条）。
      settle()
      return
    }
    this.getUIContext().animateTo({
      curve: spring,
      onFinish: () => {
        if (holdMs > 0) {
          settle()
        }
      }
    }, () => {
      this.indicatorPos = position
    })
    if (holdMs > 0) {
      this.liftTimer = setTimeout(settle, holdMs)
    }
  }

  /** 手指停住时不再有 MOVE 事件——用一个空闲定时器把形变目标归零。 */
  private scheduleJellyRest(): void {
    this.clearTimer(this.jellyTimer)
    this.jellyTimer = setTimeout(() => {
      this.jelly = 0
      this.jellyTimer = -1
    }, JELLY_IDLE_MS)
  }

  private notifyIndex(index: number): void {
    if (index < 0 || index >= BOTTOM_TAB_ITEMS.length) {
      return
    }
    const item: BottomTabItem = BOTTOM_TAB_ITEMS[index]
    if (item.key === this.currentKey) {
      return
    }
    this.currentKey = item.key
  }

  /**
   * 外部改了 `currentKey`（壳层 pushUrl 返回、深链直达）→ 滑块跟过去。
   * 自己提交时也会触发，靠「目标已到位」判据提前返回，不会重复驱动。
   */
  private onCurrentKeyChanged(): void {
    const index: number = this.selectedIndex()
    if (index < 0) {
      this.indicatorVisible = false
      return
    }
    this.indicatorVisible = true
    if (this.gestureActive) {
      // 按下期间的外部变更（罕见）不抢手势：抬手时按手指位置提交。
      return
    }
    if (Math.abs(this.indicatorPos - index) < NavMetrics.SETTLE_EPSILON) {
      return
    }
    this.driveIndicator(index, MotionTokens.NAV_SPRING_TRAVEL, 0)
  }

  private applyPress(active: boolean): void {
    this.trackScale = active ? NavMetrics.TRACK_PRESS_SCALE : 1
    this.pressedFill = active
    if (active) {
      this.indicatorLift = NavMetrics.INDICATOR_LIFT_SCALE
      this.clearTimer(this.liftTimer)
      this.liftTimer = -1
    }
    // 抬起时 lift 不在这里落——交给 driveIndicator 的 holdMs，等滑块到位。
  }

  private handleTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.onTrackDown(event)
    } else if (event.type === TouchType.Move) {
      this.onTrackMove(event)
    } else if (event.type === TouchType.Up) {
      this.onTrackUp(event)
    } else if (event.type === TouchType.Cancel) {
      this.onTrackCancel()
    }
  }

  private onTrackDown(event: TouchEvent): void {
    if (event.touches.length === 0) {
      return
    }
    const contentX: number = event.touches[0].x - CONTENT_INSET
    const index: number = slotIndexOf(contentX, this.layout.slotWidth)
    this.gestureActive = true
    this.dragging = false
    this.downContentX = contentX
    this.lastContentX = contentX
    this.lastTimestamp = event.timestamp
    this.lastVelocity = 0
    this.lastCrossedIndex = index
    this.indicatorVisible = true
    this.applyPress(true)
    // 按下即走：手指落在哪一格，滑块立刻往哪一格去（travel 弹簧）；高亮在抬起时才回落。
    this.driveIndicator(index, MotionTokens.NAV_SPRING_TRAVEL, 0)
  }

  private onTrackMove(event: TouchEvent): void {
    if (!this.gestureActive || event.touches.length === 0) {
      return
    }
    const contentX: number = event.touches[0].x - CONTENT_INSET
    // 时间戳单位是纳秒（TouchEvent.timestamp）；下限 1/240s 防止除零与尖峰。
    const seconds: number = Math.max((event.timestamp - this.lastTimestamp) / 1e9, 1 / 240)
    const deltaX: number = contentX - this.lastContentX
    const instantVelocity: number = deltaX / seconds / this.layout.slotWidth
    const previousVelocity: number = this.lastVelocity
    // 一阶低通：单帧差分抖动很大，0.6 新 + 0.4 旧足以跟手又不过冲。
    this.lastVelocity = instantVelocity * 0.6 + previousVelocity * 0.4
    this.lastContentX = contentX
    this.lastTimestamp = event.timestamp

    if (!this.dragging && Math.abs(contentX - this.downContentX) > NavMetrics.DRAG_SLOP) {
      this.dragging = true
    }
    if (!this.dragging) {
      return
    }

    const rawPosition: number = slotPositionAt(contentX, this.layout.slotWidth)
    this.driveIndicator(clampWithRubberBand(rawPosition, this.layout.slotWidth),
      MotionTokens.NAV_SPRING_FOLLOW, 0)

    const crossed: number = Math.round(clampWithRubberBand(rawPosition, this.layout.slotWidth))
    if (crossed !== this.lastCrossedIndex) {
      this.lastCrossedIndex = crossed
      if (!this.reduced()) {
        HapticFeedbackService.selection()
      }
    }

    if (!this.reduced()) {
      // 刹车减速 = 速度幅值在缩短（加速度与速度反向）时为正。
      const braking: number = Math.max(0, (Math.abs(previousVelocity) - Math.abs(this.lastVelocity)) / seconds)
      this.jelly = jellyStretch(this.lastVelocity, braking)
      this.scheduleJellyRest()
    }
  }

  private onTrackUp(event: TouchEvent): void {
    if (!this.gestureActive) {
      return
    }
    const points: TouchObject[] = event.changedTouches.length > 0 ? event.changedTouches : event.touches
    if (points.length === 0) {
      this.onTrackCancel()
      return
    }
    const contentX: number = points[0].x - CONTENT_INSET
    const fingerPosition: number = slotPositionAt(contentX, this.layout.slotWidth)
    const wasDragging: boolean = this.dragging

    let targetIndex: number = slotIndexOf(contentX, this.layout.slotWidth)
    if (wasDragging) {
      targetIndex = this.reduced() ? targetIndex : projectThrow(fingerPosition, this.lastVelocity)
    }

    this.gestureActive = false
    this.dragging = false
    this.jelly = 0
    this.applyPress(false)
    // 高亮等滑块到位再落：窗口按「跨了几格」缩放（单格 220ms，跨两格及以上封顶 400ms）。
    const holdMs: number = this.reduced() ? 0 : highlightHoldMs(targetIndex - fingerPosition)
    this.driveIndicator(targetIndex, MotionTokens.NAV_SPRING_TRAVEL, holdMs)
    this.notifyIndex(targetIndex)
    if (wasDragging) {
      // 吃掉这次「落在起点格上的点击」，见 suppressTap 注释。
      this.suppressTap = true
      setTimeout(() => {
        this.suppressTap = false
      }, 0)
    }
  }

  private onTrackCancel(): void {
    this.gestureActive = false
    this.dragging = false
    this.jelly = 0
    this.suppressTap = false
    this.applyPress(false)
    const index: number = this.selectedIndex()
    if (index >= 0) {
      this.driveIndicator(index, MotionTokens.NAV_SPRING_TRAVEL,
        this.reduced() ? 0 : highlightHoldMs(0))
    } else {
      this.indicatorLift = 1
    }
  }

  /** 层 1：滑块。四层嵌套各管一条弹簧，互不覆盖。 */
  @Builder
  private indicator() {
    // 定位层：只有 offset，由 animateTo（travel / follow）驱动。
    Row() {
      // 抬起层：按下放大 1.06，到位后落回（lift 弹簧）。
      Row() {
        // 形变层：宽 ×(1+s)、高 ×(1−1.4s)（jelly 弹簧）。
        Row() {
          // 填充层：只改颜色，按下加深一档（press 弹簧）。
          Row()
            .width(this.layout.indicatorSize)
            .height(this.layout.indicatorSize)
            .backgroundColor(this.pressedFill ?
              ColorTokens.NAV_INDICATOR_FILL_PRESSED : ColorTokens.NAV_INDICATOR_FILL)
            .borderRadius(RadiusTokens.FULL)
            .animation({ curve: MotionTokens.NAV_SPRING_PRESS })
        }
        .width(this.layout.indicatorSize)
        .height(this.layout.indicatorSize)
        // v4：形变只走横向（夹到不超格宽），竖向恒为 1 → 滑块高度固定 48，永不出条。
        .scale({
          x: 1 + Math.min(this.jelly, maxStretch(this.indicatorLift, this.layout.indicatorSize,
            this.layout.slotWidth)),
          y: 1
        })
        .animation({ curve: MotionTokens.NAV_SPRING_JELLY })
      }
      .width(this.layout.indicatorSize)
      .height(this.layout.indicatorSize)
      .scale({ x: this.indicatorLift, y: this.indicatorLift })
      .animation({ curve: MotionTokens.NAV_SPRING_LIFT })
    }
    .width(this.layout.indicatorSize)
    .height(this.layout.indicatorSize)
    // 不描边：滑块滑到两格之间时，边框会和相邻图标叠成两个环（真机截帧确认），
    // 纯填充的滑块滑过去才读成「一个实体在动」。
    // x 要减掉 CONTENT_INSET（描边+内边距）：ArkUI 的子组件布局原点已经是**内容区原点**，
    // 而共享纯函数返回的是以轨道左边缘为原点的坐标。减完 = 62i + 7，
    // 与「滑块在格内居中」逐字对应：偏移 = slotWidth × i + (slotWidth − 48) / 2
    // （漏减 1vp 描边就会整体右偏）。
    .offset({
      x: indicatorOffsetX(this.indicatorPos, this.layout.slotWidth) - CONTENT_INSET,
      // 竖向偏移必须是 0：轨道 Stack 的 `alignContent: Alignment.Start` 是「水平靠左、**竖向居中**」，
      // 48 的滑块在 48 的内容高里恰好居中。
      //
      // 2026-12-05 真机实测（Narrow320，960×1600）：原来这里写 `(contentHeight − 48)/2 = −2`，
      // 等于在居中的基础上再减一次，滑块上缝 3px / 下缝 13px（偏高 1.67vp），肉眼读作「顶到条顶」。
      // 改为 0 后上下缝各 9px（3vp），中心差 0。安卓端不需要这层（Compose 已实测 +0.00dp）。
      y: 0
    })
  }

  /**
   * 层 2：一枚导航按钮（纯图标）。
   *
   * 不画文字后，四枚图标静止色一律 62% 白，**只有滑块盖住的那一枚**用纯白
   * （FlClash 路线：镜片内副本染色、镜片外全灰）。归属看 `litTabIndex(滑块位置)` 而不是
   * `currentKey`——后者会读出「两个选中」。`fillColor` 只换 SVG 的 fill，所以四枚图标
   * 必须是 fill-based（stroke 图标染不动）。
   *
   * 按下/拖动的手势由轨道（父 Stack）统一接管：只有统一接管，手指从「今日」划到
   * 「计划」才能是一枚滑块跟手走，而不是两枚按钮各自亮一下。
   */
  @Builder
  private tabButton(item: BottomTabItem) {
    // 外层是 `layout.slotWidth × layout.contentHeight()` 的点击格（窄屏压格子后会自动变窄），
    // 内层图标保持 `layout.iconSize` 的真实边长居中：不把槽宽直接设在 Image 上靠 objectFit 撑，
    // 那是在赌 SVG 的固有尺寸。
    Stack() {
      Image(this.iconResource(item.key))
        .width(this.layout.iconSize)
        .height(this.layout.iconSize)
        // fillColor 只换 fill——这四枚是 fill-based（stroke 图标染不动）。
        .fillColor(this.iconColor(BOTTOM_TAB_ITEMS.indexOf(item)))
        .animation({ duration: MotionTokens.DURATION_COLOR_FAST, curve: MotionTokens.EASE_MOTION })
    }
    .width(this.layout.slotWidth)
    .height(this.layout.contentHeight())
    // 读屏的 selected 跟**提交值**（currentKey），不跟拖动中的颜色——否则拖动会被念成
    // 一次选中变更。这是本轮唯一的「颜色与语义分离」点，改之前先读 §6。
    .accessibilityText(item.label + (this.isCurrent(item) ? '，已选中' : ''))
    .onClick(() => {
      // 拖动由父层提交；这里只接「原地轻点」。拖到别格再松手时 onClick 会落在起点格，
      // 故用 suppressTap 吃掉它（见字段注释）。
      if (this.suppressTap) {
        return
      }
      this.notifyIndex(BOTTOM_TAB_ITEMS.indexOf(item))
    })
  }

  /** 胶囊轨道：滑块在下、按钮在上；按下/拖动/抬手全部在轨道上收口。 */
  @Builder
  private tabTrack() {
    Stack({ alignContent: Alignment.Start }) {
      if (this.indicatorVisible) {
        this.indicator()
      }
      Row() {
        ForEach(BOTTOM_TAB_ITEMS, (item: BottomTabItem) => {
          this.tabButton(item)
        }, (item: BottomTabItem) => item.key)
      }
      .height(this.layout.contentHeight())
      .alignItems(VerticalAlign.Center)
    }
    .width(this.layout.trackWidth)
    .height(this.layout.trackHeight)
    // F1：左右内边距 6、上下 5（内容高恰 48）；毛玻璃 = 半透明底 + 背景模糊。
    .padding({
      left: NavMetrics.CAPSULE_PAD,
      right: NavMetrics.CAPSULE_PAD,
      top: NavMetrics.CAPSULE_PAD_VERTICAL,
      bottom: NavMetrics.CAPSULE_PAD_VERTICAL
    })
    .backgroundColor(ColorTokens.NAV_CAPSULE_FILL)
    .backgroundBlurStyle(BlurStyle.BACKGROUND_THIN)
    .borderRadius(RadiusTokens.FULL)
    // 2026-12-26 真机反馈：边界不要描边，靠柔阴影浮起；2026-12-27 可见性反馈阴影黑 35% → 45%。
    // 胶囊不透明度同步 0.62 → 0.82、未选中图标 62% → 72% 白（令牌层），壳层另加底部 scrim。
    // 尺寸全部来自 `layout`（390vp 参考 262×60，窄屏压格子后更窄）；
    // 内边距算在组件尺寸内 → 内容宽 = trackWidth − 2×PAD = slotWidth × 4。
    .shadow(ShadowTokens.NAV)
    // 以中心为锚点鼓起：底栏贴底，向上长比向下长更自然。
    .scale({ x: this.trackScale, y: this.trackScale })
    .animation({ curve: MotionTokens.NAV_SPRING_PRESS })
    .onTouch((event: TouchEvent) => {
      this.handleTouch(event)
    })
  }

  /** 训练键：动作入口，不属于 Tab 轨道，故不在手势状态机里。 */
  @Builder
  private workoutButton() {
    Stack() {
      // 训练图标是生图裁切位图（2026-12-26 用户选定，矢量描摹作废）：
      // 深色已烘焙进 PNG，不 fillColor 染色（会把片心绿环一起染掉）。
      Image($rawfile('pencil-tab-workout.png'))
        .width(NavMetrics.WORKOUT_ICON_SIZE)
        .height(NavMetrics.WORKOUT_ICON_SIZE)
    }
    .width(this.layout.workoutSize)
    .height(this.layout.workoutSize)
    // Stack 默认居中（alignContent: Center），不再需要 justifyContent。
    .borderRadius(RadiusTokens.FULL)
    .backgroundColor(ColorTokens.ACCENT_PRIMARY)
    // 2026-12-26 去描边：训练圆钮同样不描边，靠柔化的绿色阴影与色差分界。
    .shadow(ShadowTokens.NAV_WORKOUT)
    .scale({ x: this.workoutPressed ? MotionTokens.PRESS_TAB_PILL : 1,
      y: this.workoutPressed ? MotionTokens.PRESS_TAB_PILL : 1 })
    .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
    .accessibilityText('训练')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.workoutPressed = true
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.workoutPressed = false
      }
    })
    .onClick(() => {
      if (this.workoutAction !== undefined) {
        this.workoutAction()
      }
    })
  }

  build() {
    // F1：整组（轨道 + 10 + 训练键）在屏内居中，两侧留白由 `resolveNavLayout` 算出；
    // 距底 22（系统手势条安全区由壳层贴底定位兜底）。
    Row({ space: this.layout.gap }) {
      this.tabTrack()
      this.workoutButton()
    }
    .width('100%')
    .padding({
      left: this.layout.sideInset,
      right: this.layout.sideInset,
      top: SpacingTokens.SM,
      bottom: NavMetrics.BOTTOM_INSET
    })
    // 底栏区域本身透明：轨道与训练键各自是悬浮实体，方色块会让圆角浮不起来。
    .backgroundColor(PrototypeTokens.TRANSPARENT)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onAreaChange((oldArea: Area, newArea: Area) => {
      const width: number = this.toVp(newArea.width)
      if (width > 0 && Math.abs(width - this.measuredWidth) > 0.5) {
        this.measuredWidth = width
        this.layout = resolveNavLayout(width)
      }
    })
  }

  /** 最近一次量到的可用宽度（vp）；用来避免 onAreaChange 抖动时反复重算布局。 */
  private measuredWidth: number = 0

  /** `Area.width` 的静态类型是 `Length`（number | string | Resource），这里只认前两种。 */
  private toVp(value: Length): number {
    if (typeof value === 'number') {
      return value
    }
    const numeric: number = Number.parseFloat(String(value))
    return Number.isFinite(numeric) ? numeric : 0
  }
}
