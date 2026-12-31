/**
 * Controls —— 共享控件组（设计系统 v2 §7）：开关 / 步进器 / 列表行 / 输入框。
 * 与安卓 `ui/components/FtControls.kt` 同构同值。页面只准用这些，不再手写。
 */
import { ColorTokens, MotionTokens } from '../common/styles/DesignTokens'
import { PrototypeTokens } from '../common/styles/PrototypeTokens'

/** 开关：透镜旋钮弹簧滑动，按下微胀。46×28，旋钮 22。 */
@Component
export struct SwitchPill {
  @Prop checked: boolean = false
  @Prop switchEnabled: boolean = true
  onCheckedChange?: (checked: boolean) => void
  @State private pressed: boolean = false

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width(22)
        .height(22)
        .borderRadius(11)
        .backgroundColor(this.checked ? ColorTokens.BUTTON_ON_PRIMARY : '#FFFFFF')
        .offset({ x: this.checked ? 20 : 2, y: 0 })
        .scale({ x: this.pressed && this.switchEnabled ? 1.12 : 1, y: this.pressed && this.switchEnabled ? 1.12 : 1 })
        .animation({ curve: MotionTokens.SPRING_SEG_SLIDE })
    }
    .width(46)
    .height(28)
    .alignContent(Alignment.Start)
    .padding({ top: 3, bottom: 3 })
    .backgroundColor(this.checked ? ColorTokens.PRIMARY : 'rgba(255,255,255,0.12)')
    .borderRadius(999)
    .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false
      }
    })
    .onClick(() => {
      if (this.switchEnabled && this.onCheckedChange !== undefined) {
        this.onCheckedChange(!this.checked)
      }
    })
  }
}

/** 步进器：训练输入语汇，内收按压、大触控 44，不膨胀。 */
@Component
export struct FtStepper {
  @Prop valueLabel: string = ''
  @Prop minusEnabled: boolean = true
  @Prop plusEnabled: boolean = true
  @Prop valueFontSize: number = 15
  @Prop expandValue: boolean = false
  onMinus?: () => void
  onPlus?: () => void
  @State private minusPressed: boolean = false
  @State private plusPressed: boolean = false

  private keyEnabled(isMinus: boolean): boolean {
    return isMinus ? this.minusEnabled : this.plusEnabled
  }

  private keyPressed(isMinus: boolean): boolean {
    return isMinus ? this.minusPressed : this.plusPressed
  }

  @Builder
  private stepperKey(glyph: string, isMinus: boolean) {
    Stack() {
      Text(glyph)
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.keyEnabled(isMinus) ? PrototypeTokens.WHITE_A87 : PrototypeTokens.WHITE_A40)
    }
    .width(44)
    .height(44)
    .alignContent(Alignment.Center)
    .backgroundColor(this.keyPressed(isMinus) && this.keyEnabled(isMinus) ? 'rgba(255,255,255,0.16)' : 'rgba(255,255,255,0.10)')
    .borderRadius(22)
    .scale({
      x: this.keyPressed(isMinus) && this.keyEnabled(isMinus) ? MotionTokens.PRESS_ICON : 1,
      y: this.keyPressed(isMinus) && this.keyEnabled(isMinus) ? MotionTokens.PRESS_ICON : 1
    })
    .animation({ duration: MotionTokens.DURATION_PRESS, curve: MotionTokens.EASE_MOTION })
    .onTouch((event: TouchEvent) => {
      const down: boolean = event.type === TouchType.Down
      if (isMinus) {
        this.minusPressed = down
      } else {
        this.plusPressed = down
      }
    })
    .onClick(() => {
      if (!this.keyEnabled(isMinus)) {
        return
      }
      if (isMinus && this.onMinus !== undefined) {
        this.onMinus()
      }
      if (!isMinus && this.onPlus !== undefined) {
        this.onPlus()
      }
    })
  }

  build() {
    Row() {
      this.stepperKey('−', true)
      Text(this.valueLabel)
        .fontSize(this.valueFontSize)
        .fontWeight(FontWeight.Medium)
        .fontColor(PrototypeTokens.WHITE_A87)
        .textAlign(TextAlign.Center)
        .constraintSize({ minWidth: 56 })
        .layoutWeight(this.expandValue ? 1 : 0)
      this.stepperKey('+', false)
    }
    .alignItems(VerticalAlign.Center)
    .padding(3)
    .backgroundColor(ColorTokens.SURFACE_LEVEL_BLOCK)
    .borderRadius(999)
  }
}

/** 列表行：标题/副标题 + 右侧值/尾部/箭头。分隔线由调用方在行间放。 */
@Component
export struct ListRow {
  @Prop title: string = ''
  @Prop subtitle: string = ''
  @Prop value: string = ''
  @Prop showChevron: boolean = false
  onRowClick?: () => void
  @BuilderParam trailing: () => void = this.emptyTrailing
  @State private pressed: boolean = false

  @Builder
  private emptyTrailing() {
  }

  build() {
    Row() {
      Column() {
        Text(this.title)
          .fontSize(15)
          .fontColor(PrototypeTokens.WHITE_A87)
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(12)
            .fontColor(PrototypeTokens.WHITE_A62)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.value.length > 0) {
        Text(this.value)
          .fontSize(13)
          .fontColor(PrototypeTokens.WHITE_A62)
      }
      this.trailing()
      if (this.showChevron) {
        Text('›')
          .fontSize(20)
          .fontColor(PrototypeTokens.WHITE_A40)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(
      this.pressed && this.onRowClick !== undefined ? 'rgba(255,255,255,0.06)' : 'rgba(0,0,0,0)')
    .onTouch((event: TouchEvent) => {
      this.pressed = event.type === TouchType.Down
    })
    .onClick(() => {
      if (this.onRowClick !== undefined) {
        this.onRowClick()
      }
    })
  }
}

/** 输入框：块级面、无结构描边；错误态才出现状态色描边。 */
@Component
export struct TextFieldBox {
  @Prop value: string = ''
  @Prop placeholder: string = ''
  @Prop isError: boolean = false
  onValueChange?: (value: string) => void

  build() {
    TextInput({ text: this.value, placeholder: this.placeholder })
      .width('100%')
      .height(48)
      .fontSize(15)
      .fontColor(PrototypeTokens.WHITE_A87)
      .placeholderColor(PrototypeTokens.WHITE_A40)
      .backgroundColor(ColorTokens.SURFACE_LEVEL_BLOCK)
      .borderRadius(16)
      .border({
        width: this.isError ? 1 : 0,
        color: ColorTokens.PRIMARY
      })
      .padding({ left: 16, right: 16 })
      .onChange((value: string) => {
        if (this.onValueChange !== undefined) {
          this.onValueChange(value)
        }
      })
  }
}
