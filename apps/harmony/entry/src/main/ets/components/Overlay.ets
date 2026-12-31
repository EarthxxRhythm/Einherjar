/**
 * Overlay —— 共享浮层组（设计系统 v2 §7）：Sheet 容器 / 菜单。
 * 与安卓 `ui/components/FtOverlay.kt` 同构同值。
 */
import { ColorTokens, MotionTokens } from '../common/styles/DesignTokens'
import { PrototypeTokens } from '../common/styles/PrototypeTokens'
import {
  clampSheetHeight,
  resolveSheetDetent,
  sheetDetents,
  sheetScrimFraction
} from '../common/utils/SheetGeometry'

const SCRIM_COLOR: string = '#66000000'

/**
 * Sheet 容器：两档吸附（56%/90%，内容矮则单档，几何走 SheetGeometry）。
 * 抓手拖动跟手、松手速度投影选档或关闭、遮罩同步变透、上拉橡皮筋。
 * contentHeightFraction 给内容自然高占视图比，决定单/双档。
 * 调用方以条件渲染控制 visible（与体重面板同构，不用 bindSheet）。
 */
@Component
export struct SheetPanel {
  @Prop contentHeightFraction: number = 0.9
  onDismiss?: () => void
  @BuilderParam content: () => void = this.emptyContent
  @State private heightVp: number = 0
  @State private dragging: boolean = false
  private viewHeightVp: number = 800
  private dragStartY: number = 0
  private dragStartHeight: number = 0
  private lastY: number = 0
  private lastTimestamp: number = 0
  private velocityY: number = 0

  @Builder
  private emptyContent() {
  }

  private detents(): number[] {
    return sheetDetents(this.viewHeightVp, this.viewHeightVp * this.contentHeightFraction)
  }

  aboutToAppear(): void {
    const detents: number[] = this.detents()
    this.heightVp = detents.length > 0 ? detents[0] : 0
  }

  private handleGrabberTouch(event: TouchEvent): void {
    const detents: number[] = this.detents()
    if (detents.length === 0) {
      return
    }
    if (event.type === TouchType.Down && event.touches.length > 0) {
      this.dragging = true
      this.dragStartY = event.touches[0].screenY
      this.dragStartHeight = this.heightVp
      this.lastY = event.touches[0].screenY
      this.lastTimestamp = event.timestamp
      this.velocityY = 0
    } else if (event.type === TouchType.Move && event.touches.length > 0 && this.dragging) {
      const y: number = event.touches[0].screenY
      const seconds: number = Math.max((event.timestamp - this.lastTimestamp) / 1e9, 1 / 240)
      const instant: number = (y - this.lastY) / seconds
      this.velocityY = instant * 0.6 + this.velocityY * 0.4
      this.lastY = y
      this.lastTimestamp = event.timestamp
      this.heightVp = clampSheetHeight(this.dragStartHeight - (y - this.dragStartY), detents)
    } else if ((event.type === TouchType.Up || event.type === TouchType.Cancel) && this.dragging) {
      this.dragging = false
      const target: number = resolveSheetDetent(this.heightVp, this.velocityY, detents)
      if (target < 0) {
        this.heightVp = 0
        setTimeout(() => {
          if (this.onDismiss !== undefined) {
            this.onDismiss()
          }
        }, 300)
      } else {
        this.heightVp = detents[target]
      }
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(SCRIM_COLOR)
        .opacity(sheetScrimFraction(this.heightVp, this.detents()))
        .onClick(() => {
          if (this.onDismiss !== undefined) {
            this.onDismiss()
          }
        })

      Column() {
        Row() {
          Row()
            .width(40)
            .height(4)
            .borderRadius(2)
            .backgroundColor('rgba(255,255,255,0.20)')
        }
        .width('100%')
        .height(28)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onTouch((event: TouchEvent) => {
          this.handleGrabberTouch(event)
        })

        this.content()
      }
      .width('100%')
      .height(this.heightVp)
      .padding({ left: 20, right: 20 })
      .backgroundColor(ColorTokens.SURFACE_LEVEL_FLOATING)
      .borderRadius({ topLeft: 28, topRight: 28 })
      .animation(this.dragging ? { duration: 0 } : { curve: MotionTokens.SPRING_SHEET })
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        const height: number = newArea.height as number
        if (height > 0) {
          this.viewHeightVp = height
        }
      })
    }
    .width('100%')
    .height('100%')
  }
}

/**
 * 菜单：从触发控件方向形变展开（scale 以右上为原点 + fade，popup 弹簧）。
 * 调用方负责锚定位置与条件渲染。
 */
@Component
export struct MenuPanel {
  @Prop items: string[] = []
  onSelect?: (index: number) => void
  onDismiss?: () => void

  build() {
    Column() {
      ForEach(this.items, (item: string, index: number) => {
        Row() {
          Text(item)
            .fontSize(15)
            .fontColor(PrototypeTokens.WHITE_A87)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .onClick(() => {
          if (this.onSelect !== undefined) {
            this.onSelect(index)
          }
          if (this.onDismiss !== undefined) {
            this.onDismiss()
          }
        })
      }, (item: string, index: number) => index.toString())
    }
    .constraintSize({ minWidth: 180, maxWidth: 260 })
    .padding({ top: 6, bottom: 6 })
    .backgroundColor(ColorTokens.SURFACE_LEVEL_FLOATING)
    .borderRadius(20)
    .transition(TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.85, y: 0.85, centerX: '100%', centerY: '0%' }))
      .animation({ curve: MotionTokens.SPRING_POPUP_OPEN }))
  }
}
