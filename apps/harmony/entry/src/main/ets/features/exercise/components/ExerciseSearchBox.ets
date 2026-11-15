/**
 * ExerciseSearchBox —— 动作库搜索输入行（放大镜图标 + TextInput + 聚焦态）。
 *
 * 搜索词由页面 `@State query` 持有，本组件用 `@Link` 直连（同一份数据，不持副本）；
 * 聚焦态是纯呈现状态，留在本组件内，页面不感知。
 *
 * 视觉与拆分前逐值一致：底色 / 描边 / 外发光 / 动效时长均取自原页面 `buildSearch`。
 */
import { MotionTokens } from '../../../common/styles/DesignTokens'
import { PrototypeTokens } from '../../../common/styles/PrototypeTokens'

/** 本模块用到的命名色值（与页面 LibPalette 同名同值，值不改动）。 */
class SearchPalette {
  static readonly ACCENT: string = PrototypeTokens.ACCENT
  static readonly TEXT_HI: string = PrototypeTokens.TEXT_HI
  static readonly WHITE_40: string = PrototypeTokens.WHITE_A40
  static readonly CHIP_BG: string = 'rgba(255,255,255,0.04)'
  static readonly CHIP_BORDER: string = 'rgba(255,255,255,0.10)'
  static readonly FOCUS_GLOW: string = 'rgba(80,236,167,0.22)'
}

@Component
export struct ExerciseSearchBox {
  /** 搜索词，指向页面 `@State query`。 */
  @Link query: string
  /** 聚焦态（仅影响描边与外发光）。 */
  @State private focused: boolean = false

  build() {
    Row({ space: 9 }) {
      SymbolGlyph($r('sys.symbol.magnifyingglass'))
        .fontSize(17)
        .fontColor([SearchPalette.WHITE_40])

      TextInput({ text: this.query, placeholder: '搜索动作、肌群或器械' })
        .layoutWeight(1)
        .height(44)
        .fontSize(14)
        .fontColor(SearchPalette.TEXT_HI)
        .placeholderColor(SearchPalette.WHITE_40)
        .placeholderFont({ size: 14 })
        .caretColor(SearchPalette.ACCENT)
        .backgroundColor(Color.Transparent)
        .padding({ left: 0, right: 0 })
        .onChange((value: string) => {
          this.query = value
        })
        .onFocus(() => {
          this.focused = true
        })
        .onBlur(() => {
          this.focused = false
        })
    }
    .width('100%')
    .height(44)
    .padding({ left: 14, right: 14 })
    .backgroundColor(this.focused ? 'rgba(255,255,255,0.055)' : SearchPalette.CHIP_BG)
    .borderRadius(14)
    .border({ width: 1, color: this.focused ? SearchPalette.ACCENT : SearchPalette.CHIP_BORDER })
    .outline({ width: this.focused ? 3 : 0, color: SearchPalette.FOCUS_GLOW })
    .animation({ duration: MotionTokens.DURATION_COLOR_FAST, curve: MotionTokens.EASE_MOTION })
  }
}
