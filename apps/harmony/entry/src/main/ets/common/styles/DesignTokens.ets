import { curves } from '@kit.ArkUI'

/**
 * DesignTokens -- global visual design tokens.
 * Function #26
 *
 * 设计系统 v2（2026-12-26，docs/ui/design-system-v2.md）：
 * 表面收编为四级中性灰（页/卡/块/内嵌），结构不描边、靠明度台阶分层；
 * 绿色只标记状态与主操作。旧 SURFACE_ 与 BG_ 前缀名保留为别名并指向新等级，
 * 新代码只许引用 SURFACE_LEVEL_ 前缀。安卓 FtColor 同值，改一端必须改另一端。
 */

export class ColorTokens {
  static readonly APP_BG_HOME: string = '#0F0F0F'
  static readonly APP_BG_HOME_ELEVATED: string = '#171717'
  static readonly APP_BG_HOME_ACCENT: string = 'rgba(69,201,161,0.08)'

  static readonly ACCENT_PRIMARY: string = '#50ECA7'
  static readonly ACCENT_HOVER: string = '#53E7A5'
  static readonly ACCENT_SOFT: string = '#8CEBCC'
  static readonly ACCENT_DEEP: string = '#45C9A1'
  static readonly ACCENT_METAL: string = '#7E8F96'
  static readonly ACCENT_GOLD: string = '#B59869'

  static readonly PRIMARY: string = ColorTokens.ACCENT_PRIMARY
  static readonly PRIMARY_HOVER: string = ColorTokens.ACCENT_HOVER
  static readonly PRIMARY_PRESSED: string = ColorTokens.ACCENT_DEEP
  static readonly PRIMARY_DISABLED: string = '#34584F'
  static readonly ACCENT_GLOW: string = 'rgba(69,201,161,0.18)'

  static readonly ACCENT: string = ColorTokens.ACCENT_GOLD
  static readonly ACCENT_LIGHT: string = '#C8AF84'

  static readonly WHITE: string = '#FFFFFF'
  static readonly NEUTRAL_0: string = '#FFFFFF'
  static readonly NEUTRAL_50: string = '#EDF6F2'
  static readonly NEUTRAL_100: string = '#C8D5CF'
  static readonly NEUTRAL_200: string = '#A3B3AD'
  static readonly NEUTRAL_300: string = '#7A8D85'
  static readonly NEUTRAL_400: string = '#2A3934'
  static readonly NEUTRAL_500: string = '#000000'

  static readonly SUCCESS: string = '#54C89C'
  static readonly SUCCESS_LIGHT: string = ColorTokens.ACCENT_SOFT
  static readonly WARNING: string = ColorTokens.ACCENT_GOLD
  static readonly ERROR: string = '#D77C78'
  /**
   * 错误态底（退出登录按钮）：`#14D77C78` = alpha 0x14≈0.08 / 基色 ERROR。
   * 原为 `SettingsContent.ets` 内直写，Wave 3 收编——错误态语义归 DesignTokens。
   */
  static readonly ERROR_A08: string = '#14D77C78'
  /**
   * 错误态描边（退出登录按钮）：`#4DD77C78` = alpha 0x4D≈0.30 / 基色 ERROR。
   */
  static readonly ERROR_A30: string = '#4DD77C78'
  static readonly INFO: string = ColorTokens.ACCENT_METAL
  static readonly NEW_RECORD: string = ColorTokens.ACCENT_GOLD
  static readonly NEW_RECORD_BG: string = 'rgba(181,152,105,0.18)'
  static readonly SUCCESS_BG: string = 'rgba(69,201,161,0.16)'
  static readonly WARNING_BG: string = 'rgba(181,152,105,0.16)'
  static readonly ERROR_BG: string = 'rgba(215,124,120,0.16)'
  static readonly INFO_BG: string = 'rgba(126,143,150,0.16)'
  static readonly DATA_HIGHLIGHT: string = ColorTokens.ACCENT_SOFT
  static readonly DATA_HIGHLIGHT_BG: string = 'rgba(140,235,204,0.14)'

  // ── 表面四级（v2 真源；安卓 FtColor.level* 同值）──────────────────────
  // 深色只变亮：每级比所坐的面亮一阶。inset 是地板，不再往下嵌第五级；
  // inset 上不放 TEXT_TERTIARY 小字（#242424 上 4.43:1，未达 AA 正文）。
  /** 页：脚手架底、Sheet 底。 */
  static readonly SURFACE_LEVEL_PAGE: string = '#0F0F0F'
  /** 卡：卡片、分组行组。 */
  static readonly SURFACE_LEVEL_CARD: string = '#171717'
  /** 块：卡内的未选段、磁贴、输入井；悬浮物（菜单/弹窗/Dock 实底）同级。 */
  static readonly SURFACE_LEVEL_BLOCK: string = '#1F1F1F'
  /** 内嵌：块内的小标记、徽章、轨道。 */
  static readonly SURFACE_LEVEL_INSET: string = '#242424'
  /** 悬浮：深色下阴影不显，悬浮物靠比所盖卡片亮一级立住。 */
  static readonly SURFACE_LEVEL_FLOATING: string = '#1F1F1F'
  /** 分隔线：只分同一表面内的行，不勾勒轮廓。 */
  static readonly DIVIDER_V2: string = 'rgba(255,255,255,0.08)'

  // ── 旧表面名（v2 别名，勿在新代码引用；值已指向四级）──────────────────
  static readonly BG_PRIMARY: string = ColorTokens.SURFACE_LEVEL_PAGE
  static readonly BG_SECONDARY: string = ColorTokens.SURFACE_LEVEL_CARD
  static readonly BG_TERTIARY: string = ColorTokens.SURFACE_LEVEL_BLOCK
  static readonly BG_ELEVATED: string = ColorTokens.SURFACE_LEVEL_BLOCK
  static readonly SURFACE_PRIMARY: string = ColorTokens.SURFACE_LEVEL_CARD
  static readonly SURFACE_SECONDARY: string = ColorTokens.SURFACE_LEVEL_BLOCK
  static readonly SURFACE_STRONG: string = ColorTokens.SURFACE_LEVEL_INSET
  static readonly SURFACE_INPUT: string = ColorTokens.SURFACE_LEVEL_BLOCK
  static readonly SURFACE_DISABLED: string = ColorTokens.SURFACE_LEVEL_CARD
  static readonly SURFACE_ELEVATED: string = ColorTokens.SURFACE_LEVEL_BLOCK
  static readonly SURFACE_TERTIARY: string = ColorTokens.SURFACE_LEVEL_INSET
  static readonly SURFACE_PANEL: string = ColorTokens.SURFACE_LEVEL_CARD
  static readonly SURFACE_PANEL_RAISED: string = ColorTokens.SURFACE_LEVEL_BLOCK
  static readonly SURFACE_HEADER: string = ColorTokens.SURFACE_LEVEL_PAGE
  static readonly SURFACE_GLASS: string = 'rgba(255,255,255,0.06)'
  static readonly SURFACE_GLASS_STRONG: string = 'rgba(255,255,255,0.10)'
  static readonly SURFACE_GLASS_SOFT: string = 'rgba(255,255,255,0.04)'
  static readonly SURFACE_CARD_HERO: string = ColorTokens.SURFACE_LEVEL_CARD
  static readonly SURFACE_CARD_HERO_RAISED: string = ColorTokens.SURFACE_LEVEL_BLOCK
  static readonly SURFACE_CARD_SUBTLE: string = ColorTokens.SURFACE_LEVEL_CARD
  static readonly SURFACE_CARD_MUTED: string = ColorTokens.SURFACE_LEVEL_PAGE
  static readonly SURFACE_NAV: string = 'rgba(15,15,15,0.97)'
  /** 底栏悬浮胶囊轨道底色（F1 毛玻璃，见下）。与安卓同值，改一端必须改另一端。 */
  /** F1 毛玻璃底色（半透明；鸿蒙再叠 backgroundBlurStyle BACKGROUND_THIN）。与安卓 navCapsuleFill 同值。 */
  // 2026-12-27 可见性反馈：0.62 → 0.82（回顾页内容透过胶囊噪声过大），与安卓同值。
  static readonly NAV_CAPSULE_FILL: string = 'rgba(40,46,52,0.82)'
  /**
   * 已弃用（2026-12-29 返回钮改 A 极简大 Chevron、无容器，不再引用；
   * 保留 token 防未知引用断裂，勿在新代码使用）。
   * 原返回钮玻璃圆钮底色（2026-12-27 可见性加强；同日对齐安卓已落地口径
   * backGlassFill）：rgba(58,66,74,0.92)，比底栏胶囊提亮一档、不透明度
   * 0.82 → 0.92（鸿蒙初版 rgba(52,60,68,0.88) 已废）。圆钮面积小、压在
   * 子页内容上，与底栏共用 NAV_CAPSULE_FILL 时轮廓看不清（安卓真机反馈），
   * 故拆专用 token，底栏数值不动。鸿蒙再叠 backgroundBlurStyle
   * BACKGROUND_THIN 真模糊；与安卓返回钮同值，改一端必须改另一端。
   */
  static readonly BACK_BUTTON_FILL: string = 'rgba(58,66,74,0.92)'
  /** 选中项滑块：不加描边（滑到两格之间时描边会和相邻图标形成两个环）。 */
  /** F1 选中滑块：白色 16%（绿色只留给训练圆钮）。 */
  static readonly NAV_INDICATOR_FILL: string = 'rgba(255,255,255,0.16)'
  /**
   * 按下态的滑块填充（白色 0.16 → 0.24，只加深一档）。
   *
   * 按下态唯一的视觉表达就是这条加深，**不加描边、不加外发光**——底栏一屏里只有一枚滑块，
   * 再叠信号会和「滑块位移」抢注意力。与 Android `FtColor.navIndicatorFillPressed` 同值。
   */
  /** F1 按下态滑块：白色加深一档（规格未给按下值，沿用既有加深逻辑）。 */
  static readonly NAV_INDICATOR_FILL_PRESSED: string = 'rgba(255,255,255,0.24)'
  static readonly SURFACE_BUTTON_SECONDARY: string = ColorTokens.SURFACE_LEVEL_BLOCK
  static readonly SURFACE_BUTTON_SECONDARY_PRESSED: string = ColorTokens.SURFACE_LEVEL_INSET
  static readonly CTA_SECONDARY_BG: string = 'rgba(255,255,255,0.10)'
  static readonly CTA_SECONDARY_BG_HOVER: string = 'rgba(255,255,255,0.16)'
  /** v2：结构不描边（docs/ui/design-system-v2.md §2），保留名防引用断裂。 */
  static readonly CTA_SECONDARY_BORDER: string = 'rgba(0,0,0,0)'
  static readonly SURFACE_BUTTON_GHOST_PRESSED: string = 'rgba(69,201,161,0.10)'
  // v2：结构边框退化为发丝分隔（只分行、不勾轮廓）；状态/焦点边框不在此列。
  static readonly BORDER_DEFAULT: string = 'rgba(255,255,255,0.06)'
  static readonly BORDER_SUBTLE: string = 'rgba(255,255,255,0.04)'
  static readonly BORDER_STRONG: string = 'rgba(255,255,255,0.10)'
  static readonly BORDER_GLASS: string = 'rgba(255,255,255,0.06)'
  static readonly BORDER_GLASS_STRONG: string = 'rgba(255,255,255,0.10)'
  static readonly BORDER_HAIRLINE: string = 'rgba(255,255,255,0.06)'
  static readonly BORDER_ACCENT_SOFT: string = 'rgba(69,201,161,0.18)'
  static readonly BORDER_WARN_SOFT: string = 'rgba(181,152,105,0.18)'
  static readonly BORDER_ACCENT: string = 'rgba(69,201,161,0.32)'
  static readonly DIVIDER: string = ColorTokens.DIVIDER_V2
  static readonly FOCUS_RING: string = 'rgba(69,201,161,0.20)'

  static readonly TEXT_PRIMARY: string = '#EDF6F2'
  static readonly TEXT_SECONDARY: string = '#A3B3AD'
  // 由 #6E8078 提亮：11-14px 正文在 SURFACE_PRIMARY(#16211F) 上原为 3.95:1、BG_TERTIARY(#141F1D) 4.04:1，
  // 均未达 WCAG AA 正文 4.5:1（消费点 ExerciseDetailPage 的 label/description/infoRow，字号 11/13/14）。
  // #7A8D85 实测（v2 中性表面）：PAGE 5.45 / CARD 5.10 / BLOCK 4.69，三背景全达标；INSET 4.43 不放小字；
  // 与原值色差 12/255，低于 compare.py 阈值 16，不改动已收敛的像素基线。
  static readonly TEXT_TERTIARY: string = '#7A8D85'
  static readonly TEXT_ON_DARK: string = '#F3FBF7'
  static readonly TEXT_ON_DARK_SECONDARY: string = 'rgba(243,251,247,0.74)'
  static readonly TEXT_ON_DARK_TERTIARY: string = 'rgba(243,251,247,0.56)'
  static readonly TEXT_ON_DARK_FAINT: string = 'rgba(243,251,247,0.40)'
  static readonly TEXT_DISABLED: string = '#53625D'
  static readonly TEXT_ON_PRIMARY: string = '#09100F'

  // ── 按钮三变体（docs/ui/buttons.md §2，与 Android `FtColor` 同值） ──────
  /** 主操作前景：深墨绿，冷翡翠面上的对比度 12.9:1。 */
  static readonly BUTTON_ON_PRIMARY: string = '#07100B'
  /** 次操作常态面（v2）：10% 白。去描边后靠面本身立住，故由 6% 上调。 */
  static readonly BUTTON_SECONDARY_BG: string = 'rgba(255,255,255,0.10)'
  /** 次操作按下态面（v2）：16% 白。 */
  static readonly BUTTON_SECONDARY_BG_PRESSED: string = 'rgba(255,255,255,0.16)'
  /** 次操作禁用面（v2）：4% 白。 */
  static readonly BUTTON_SECONDARY_BG_DISABLED: string = 'rgba(255,255,255,0.04)'
  /** 次操作文字：TEXT_HI 同值。 */
  static readonly BUTTON_SECONDARY_LABEL: string = '#F7FBF8'
  /** 次操作禁用文字：32% 白（与文字按钮禁用同值）。 */
  static readonly BUTTON_SECONDARY_LABEL_DISABLED: string = 'rgba(255,255,255,0.32)'
  /** v2 已弃用：次操作不再描边（docs/ui/design-system-v2.md §2），保留名防引用断裂。 */
  static readonly BUTTON_SECONDARY_BORDER: string = 'rgba(0,0,0,0)'
  /** v2 已弃用：同上。 */
  static readonly BUTTON_SECONDARY_BORDER_DISABLED: string = 'rgba(0,0,0,0)'
  /** 获焦描边：accent 60%（描边本身换成品牌绿，与外圈一起表达焦点）。 */
  static readonly BUTTON_FOCUS_BORDER: string = 'rgba(80,236,167,0.60)'
  /** 获焦外圈：accent 30%，2dp。 */
  static readonly BUTTON_FOCUS_RING: string = 'rgba(80,236,167,0.30)'
  /** 文字按钮常态：62% 白。 */
  static readonly BUTTON_TEXT: string = 'rgba(255,255,255,0.62)'
  /** 文字按钮按下：92% 白。 */
  static readonly BUTTON_TEXT_PRESSED: string = 'rgba(255,255,255,0.92)'

  static readonly OVERLAY_PRIMARY: string = 'rgba(69,201,161,0.12)'
  static readonly OVERLAY_SUCCESS: string = 'rgba(84,200,156,0.12)'
  static readonly OVERLAY_ACCENT: string = 'rgba(181,152,105,0.14)'
  /** F1 选中图标纯白 / 未选中 62% 白；Tab 不再用绿色。 */
  static readonly NAV_ACTIVE: string = '#F7FBF8'
  // 2026-12-27 可见性反馈：未选中图标 62% → 72% 白，与安卓同值。
  static readonly NAV_INACTIVE: string = 'rgba(255,255,255,0.72)'

  /** 已弃用（2026-12-26 去描边，底栏不再引用；2026-12-27 返回钮改用 BACK_BUTTON_BORDER）：原 F1 胶囊 1px 边框白色 12%，保留 token 防未知引用断裂。 */
  static readonly NAV_CAPSULE_BORDER: string = 'rgba(255,255,255,0.12)'

  /**
   * 已弃用（2026-12-29 同上）。原返回钮玻璃圆钮高光边（2026-12-27 可见性加强）：
   * 白色 28%（原 12%，鸿蒙初版 24% 已废），1vp。小圆钮靠这圈边在深色
   * 子页上立住轮廓；与安卓返回钮同值，改一端必须改另一端。
   */
  static readonly BACK_BUTTON_BORDER: string = 'rgba(255,255,255,0.28)'
  /** 已弃用（2026-12-29 同上）：原返回钮顶部高光白 14%。 */
  static readonly BACK_BUTTON_HIGHLIGHT: string = 'rgba(255,255,255,0.14)'

  /** 已弃用（2026-12-26 去描边，底栏不再引用）：原训练键内描边，保留 token 防未知引用断裂。 */
  static readonly NAV_WORKOUT_RIM: string = 'rgba(9,16,15,0.20)'
  /** F1 训练圆钮图标深色（压在强调绿 #50ECA7 上）。 */
  static readonly NAV_WORKOUT_ICON: string = '#07100B'
  static readonly NAV_TEXT_ACTIVE: string = '#F3FBF7'
  static readonly NAV_TEXT_INACTIVE: string = 'rgba(243,251,247,0.56)'
  static readonly STATE_SUCCESS_BORDER: string = 'rgba(69,201,161,0.22)'
  static readonly STATE_WARN_BORDER: string = 'rgba(181,152,105,0.22)'
  static readonly STATE_ERROR_BORDER: string = 'rgba(215,124,120,0.22)'

  /**
   * 表单字段错误态三色（输入框描边 / 填充 / 提示文字）。
   *
   * 用于「字段校验失败时输入框转红 + 字段名位置显示红色错误提示」这一统一交互，
   * 登录页、注册页、身体数据体重输入、回顾目标输入共用，避免各组件各自声明魔法值。
   */
  static readonly FIELD_ERROR_BORDER: string = '#FFFF5A52'
  static readonly FIELD_ERROR_FILL: string = '#14FF5A52'
  static readonly FIELD_ERROR_TEXT: string = '#FFFF7A72'

  static readonly PROGRESS_TRACK: string = 'rgba(255,255,255,0.08)'
  static readonly PROGRESS_FILL: string = '#45C9A1'
  static readonly PROGRESS_FILL_SOFT: string = '#8CEBCC'

  static readonly MUSCLE_CHEST: string = '#49C39D'
  static readonly MUSCLE_BACK: string = '#3CA282'
  static readonly MUSCLE_LEGS: string = '#B59869'
  static readonly MUSCLE_SHOULDERS: string = '#7E8F96'
  static readonly MUSCLE_ARMS: string = '#C97E77'
  static readonly MUSCLE_ABS: string = '#60C2AC'
  static readonly MUSCLE_DEFAULT: string = '#73867F'

  // ── 计划执行时间轴（回顾页 D 卡候选 C，与安卓同值，改一端必须改另一端）──
  /** 轴线：白 14% 级实色（候选稿 #343434），现有 token 无等值故新增。 */
  static readonly PLAN_TIMELINE_LINE: string = '#343434'
  /** 节点标签 / 未来环 / 计划名：白 45%。 */
  static readonly PLAN_TIMELINE_LABEL: string = 'rgba(255,255,255,0.45)'
  /** 计划日未练大节点填充：暖灰褐。 */
  static readonly PLAN_TIMELINE_MISSED: string = '#3A302C'
  /** 未练节点中心点：暖杏。 */
  static readonly PLAN_TIMELINE_MISSED_CENTER: string = '#D6A48C'
  /** 计划日练了非本计划大节点填充：深绿（中心 accent 点）。 */
  static readonly PLAN_TIMELINE_OFF_PLAN: string = '#264034'
  /** 非计划日休息小点：灰。 */
  static readonly PLAN_TIMELINE_REST_DOT: string = '#5F5F5F'
}

export class FontTokens {
  static readonly FAMILY_BASE: string = 'HarmonyOS Sans'
  static readonly FAMILY_MONO: string = 'HarmonyOS Sans Mono'

  static readonly DISPLAY_SIZE: number = 28
  static readonly DISPLAY_LINE_HEIGHT: number = 36
  static readonly DISPLAY_WEIGHT: number = FontWeight.Bold

  static readonly HEADLINE_SIZE: number = 20
  static readonly HEADLINE_LINE_HEIGHT: number = 28
  static readonly HEADLINE_WEIGHT: number = FontWeight.Bold

  static readonly TITLE_SIZE: number = 18
  static readonly TITLE_LINE_HEIGHT: number = 24
  static readonly TITLE_WEIGHT: number = FontWeight.Medium

  static readonly BODY_SIZE: number = 16
  static readonly BODY_LINE_HEIGHT: number = 22
  static readonly BODY_WEIGHT: number = FontWeight.Normal

  static readonly BODY_BOLD_SIZE: number = 16
  static readonly BODY_BOLD_LINE_HEIGHT: number = 22
  static readonly BODY_BOLD_WEIGHT: number = FontWeight.Medium

  static readonly CAPTION_SIZE: number = 14
  static readonly CAPTION_LINE_HEIGHT: number = 18
  static readonly CAPTION_WEIGHT: number = FontWeight.Normal

  static readonly SMALL_SIZE: number = 13
  static readonly SMALL_LINE_HEIGHT: number = 18
  static readonly SMALL_WEIGHT: number = FontWeight.Normal

  static readonly TIMER_SIZE: number = 48
  static readonly TIMER_LINE_HEIGHT: number = 56
  static readonly TIMER_WEIGHT: number = FontWeight.Bold

  static readonly HERO_SIZE: number = 30
  static readonly HERO_LINE_HEIGHT: number = 48
  static readonly HERO_WEIGHT: number = FontWeight.Bold

  static readonly MICRO_SIZE: number = 11
  static readonly MICRO_LINE_HEIGHT: number = 14
  static readonly MICRO_WEIGHT: number = FontWeight.Normal

  static readonly DISPLAY_HOME_SIZE: number = 36
  static readonly DISPLAY_HOME_LINE_HEIGHT: number = 38
  static readonly DISPLAY_HOME_WEIGHT: number = FontWeight.Bold

  static readonly HERO_TITLE_SIZE: number = 32
  static readonly HERO_TITLE_LINE_HEIGHT: number = 34
  static readonly HERO_TITLE_WEIGHT: number = FontWeight.Bold

  static readonly SECTION_TITLE_SIZE: number = 22
  static readonly SECTION_TITLE_LINE_HEIGHT: number = 24
  static readonly SECTION_TITLE_WEIGHT: number = FontWeight.Medium

  static readonly CARD_TITLE_SIZE: number = 17
  static readonly CARD_TITLE_LINE_HEIGHT: number = 20
  static readonly CARD_TITLE_WEIGHT: number = FontWeight.Medium

  static readonly METRIC_VALUE_SIZE: number = 26
  static readonly METRIC_VALUE_LINE_HEIGHT: number = 28
  static readonly COMPLETE_METRIC_VALUE_SIZE: number = 24
  static readonly COMPLETE_METRIC_VALUE_LINE_HEIGHT: number = 26
  static readonly METRIC_VALUE_WEIGHT: number = FontWeight.Bold

  static readonly NAV_LABEL_SIZE: number = 13
  static readonly NAV_LABEL_LINE_HEIGHT: number = 16
  static readonly NAV_LABEL_WEIGHT: number = FontWeight.Medium

  static readonly META_LABEL_SIZE: number = 11
  static readonly META_LABEL_LINE_HEIGHT: number = 14
  static readonly META_LABEL_WEIGHT: number = FontWeight.Medium

  static readonly STATUS_PILL_SIZE: number = 11
  static readonly STATUS_PILL_LINE_HEIGHT: number = 14
  static readonly STATUS_PILL_WEIGHT: number = FontWeight.Medium

  /**
   * 系统字号放大上限（视觉审查 P1：限制系统字号放大）。
   *
   * 原型按 1.0 字号排版：胶囊 68 高、进度环 46、顶栏 44、弹层宽 342 都是固定几何，
   * 系统字号放到 2.0 时文字必然撑破。ArkUI 没有应用级字号上限开关，
   * 只能逐个 Text/Button 挂 `.maxFontScale()`，故把统一取值收在这里。
   * 1.3 ≈ 系统「大字号」档，再大就与固定几何冲突。
   */
  static readonly MAX_SCALE: number = 1.3
}

export class SpacingTokens {
  static readonly XXXS: number = 2
  static readonly XS: number = 4
  static readonly SM: number = 8
  static readonly MD: number = 16
  static readonly LG: number = 24
  static readonly XL: number = 32
  static readonly XXL: number = 48
  static readonly XXXL: number = 64
  static readonly PAGE_GUTTER: number = 16
  static readonly PAGE_GUTTER_WIDE: number = 20
  static readonly STACK_GAP_XS: number = 8
  static readonly STACK_GAP_SM: number = 12
  static readonly STACK_GAP_MD: number = 16
  static readonly STACK_GAP_LG: number = 24
  static readonly CARD_PADDING_SM: number = 16
  static readonly CARD_PADDING_MD: number = 20
  static readonly CARD_PADDING_LG: number = 24
  static readonly COMPLETE_METRIC_CARD_HEIGHT: number = 132
  static readonly SECTION_SPACING: number = 24
  static readonly MODULE_SPACING: number = 16
}

export class RadiusTokens {
  static readonly XS: number = 4
  static readonly SM: number = 8
  static readonly MD: number = 12
  static readonly LG: number = 16
  /** v2 圆角阶梯 16/20/24/28（连续曲率的平台近似，见 design-system-v2.md §2）。 */
  static readonly XL: number = 20
  static readonly FULL: number = 9999
  static readonly CONTROL: number = 20
  static readonly CARD_SM: number = 20
  static readonly CARD_MD: number = 24
  static readonly PANEL: number = 28
  static readonly TAB_ACTIVE: number = 18
  static readonly STATUS_PILL: number = 9999
}

export interface ShadowConfig {
  radius: number
  color: string
  offsetX: number
  offsetY: number
}

export class ShadowTokens {
  // v2：阴影只给悬浮物，且更淡更散（边界是渐变不是硬线）；列表卡片不用阴影。
  static readonly SM: ShadowConfig = {
    radius: 16,
    color: 'rgba(0,0,0,0.22)',
    offsetX: 0,
    offsetY: 6
  }

  static readonly MD: ShadowConfig = {
    radius: 24,
    color: 'rgba(0,0,0,0.28)',
    offsetX: 0,
    offsetY: 8
  }

  static readonly LG: ShadowConfig = {
    radius: 32,
    color: 'rgba(0,0,0,0.35)',
    offsetX: 0,
    offsetY: 12
  }

  static readonly ACCENT: ShadowConfig = {
    radius: 18,
    color: 'rgba(69,201,161,0.16)',
    offsetX: 0,
    offsetY: 8
  }

  static readonly GLASS: ShadowConfig = {
    radius: 20,
    color: 'rgba(0,0,0,0.18)',
    offsetX: 0,
    offsetY: 10
  }

  static readonly GLASS_STRONG: ShadowConfig = {
    radius: 28,
    color: 'rgba(0,0,0,0.24)',
    offsetX: 0,
    offsetY: 14
  }

  static readonly CTA: ShadowConfig = {
    radius: 22,
    color: 'rgba(69,201,161,0.22)',
    offsetX: 0,
    offsetY: 12
  }

  /** 胶囊柔阴影（2026-12-26 去描边；2026-12-27 可见性反馈加深）：0 12 32 rgba(0,0,0,0.45)，与安卓同值。 */
  // 2026-12-27 可见性反馈：黑 35% → 45%（仍柔，边界更实），与安卓 alpha 115 同值。
  static readonly NAV: ShadowConfig = {
    radius: 32,
    color: 'rgba(0,0,0,0.45)',
    offsetX: 0,
    offsetY: 12
  }

  /** 训练圆钮柔阴影（2026-12-26 同步柔化）：0 12 32 rgba(80,236,167,0.20)，与安卓同值。 */
  static readonly NAV_WORKOUT: ShadowConfig = {
    radius: 32,
    color: 'rgba(80,236,167,0.20)',
    offsetX: 0,
    offsetY: 12
  }

  // Bottom tab center pill elevation (HTML: 0 6px 14px rgba(0,0,0,.30) / active 0 8px 20px rgba(0,0,0,.34))
  static readonly TAB_PILL: ShadowConfig = {
    radius: 14,
    color: 'rgba(0,0,0,0.30)',
    offsetX: 0,
    offsetY: 6
  }

  static readonly TAB_PILL_ACTIVE: ShadowConfig = {
    radius: 20,
    color: 'rgba(0,0,0,0.34)',
    offsetX: 0,
    offsetY: 8
  }

  static readonly FOCUS: ShadowConfig = {
    radius: 14,
    color: 'rgba(69,201,161,0.12)',
    offsetX: 0,
    offsetY: 0
  }

  static readonly NONE: ShadowConfig = {
    radius: 0,
    color: 'rgba(0,0,0,0)',
    offsetX: 0,
    offsetY: 0
  }
}

export class MotionTokens {
  // Base durations (kept for compatibility)
  static readonly DURATION_MICRO: number = 120
  static readonly DURATION_FAST: number = 150
  static readonly DURATION_BASE: number = 250
  static readonly DURATION_SLOW: number = 400

  // Press / interaction durations
  static readonly DURATION_PRESS: number = 120
  static readonly DURATION_COLOR_FAST: number = 160
  static readonly DURATION_COLOR_BASE: number = 180
  static readonly DURATION_OVERLAY: number = 220
  static readonly DURATION_PANEL: number = 280
  /**
   * 分段控件选中块滑动（回顾页周/月、肌肉模式、RIR-RPE 等）。
   * 取 220ms 与 OVERLAY 同值：位移需要「起手即达、收尾缓停」，与淡入淡出同一节奏。
   * 单列 token 的原因同 `DURATION_CHROME`——与其它 220ms 语汇分开调参，不互相牵连。
   * 与 Android `FtMotion.DURATION_SEG_SLIDE` 同值，改一侧必须改另一侧。
   */
  static readonly DURATION_SEG_SLIDE: number = 220
  /**
   * Tab 内容切换交叉淡入（FlClash 口径）：220ms easeInOut 纯透明度，
   * 新旧页同时淡入淡出，无位移、无缩放。单列 token 不复用同为 220 的
   * `DURATION_OVERLAY`/`DURATION_SEG_SLIDE`——三者语汇不同、分开调参。
   * 曲线配 `EASE_TAB_CROSSFADE`。双端同值，改一侧必须改另一侧。
   */
  static readonly DURATION_TAB_CROSSFADE: number = 220

  // Training in-page keyframes
  static readonly DURATION_RECORD: number = 180
  static readonly DURATION_MARKER: number = 300
  static readonly DURATION_CORE: number = 460
  static readonly DELAY_CORE: number = 60
  static readonly DURATION_SEG_POP: number = 460
  // 段 pop 拆两段（与 Android `DURATION_SEG_POP*40/100` / `*60/100` 同构）：
  // 放大 184 + 回落 276 = 总 460ms。此前把总时长同时用作单程时长，
  // 实际放大 460 再回缩 460，总长 920ms——同一交互双端观感差一倍。
  static readonly DURATION_SEG_POP_UP: number = 184
  static readonly DURATION_SEG_POP_DOWN: number = 276

  // Confetti
  static readonly DURATION_CONFETTI_FLY: number = 1100
  static readonly DURATION_CONFETTI_FALL: number = 2600

  // Ambient pulse
  static readonly DURATION_PULSE: number = 1600

  // Progress / gauge fill (HTML `.35s` width fill on goals/rings)
  static readonly DURATION_PROGRESS: number = 350

  // Completion page
  static readonly DURATION_CF_POP: number = 500
  static readonly DELAY_CF_POP: number = 50
  static readonly DURATION_CF_RISE_FAST: number = 450
  static readonly DURATION_CF_RISE_BASE: number = 500

  // Easing curves (ArkUI ICurve). Background/color transitions use Curve.EaseInOut.
  static readonly EASE_MOTION: ICurve = curves.cubicBezierCurve(0.2, 0.7, 0.2, 1)
  static readonly EASE_PANEL: ICurve = curves.cubicBezierCurve(0.32, 0.72, 0.3, 1)
  static readonly EASE_FLY: ICurve = curves.cubicBezierCurve(0.16, 0.7, 0.3, 1)
  static readonly EASE_FALL: ICurve = curves.cubicBezierCurve(0.2, 0.55, 0.35, 1)

  /**
   * 过冲曲线（Duolingo 的 back-out）：`cubic-bezier(0.34, 1.56, 0.64, 1)`。
   * 控制点 y 上界 1.56 → 约 +6% 过冲，但仍是「定时」曲线，`duration` 照常生效。
   * 用于「弹一下再落定」的解锁/达成反馈（段 pop、数值跳动）。
   *
   * 待验证假设：ArkUI 是否允许 `cubicBezierCurve` 的 y > 1 并真实渲染过冲。
   * 若被裁剪成普通 ease，段 pop 会退化为无过冲——届时改用它
   * `curves.springMotion(0.35, 0.62)`（物理弹簧，duration 不生效）。
   */
  static readonly EASE_BACK_OUT: ICurve = curves.cubicBezierCurve(0.34, 1.56, 0.64, 1)

  /**
   * 通用 ease-out，取自 **Duolingo Web 端实测**：`cubic-bezier(0.22, 1, 0.36, 1)`
   * （designlang 从 duolingo.com 逐条抓取 CSS 得到）。与项目既有 `EASE_MOTION`
   * `(.2, .7, .2, 1)` 相比：起手更干脆、收尾更缓。
   */
  static readonly EASE_OUT_DUO: ICurve = curves.cubicBezierCurve(0.22, 1, 0.36, 1)

  /**
   * Tab 交叉淡入曲线（FlClash 口径）：Flutter `Curves.easeInOut` 的
   * 等价贝塞尔 (0.42, 0, 0.58, 1)，与 ArkUI `Curve.EaseInOut` 同形。
   * 不复用同值的 `EASE_SHAKE`（抖动语汇）与不同值的字符串版
   * `EASE_IN_OUT`（Material (0.4, 0, 0.2, 1)），避免改一处牵连另一处。
   * 时长配 `DURATION_TAB_CROSSFADE`（220ms）。
   */
  static readonly EASE_TAB_CROSSFADE: ICurve = curves.cubicBezierCurve(0.42, 0, 0.58, 1)

  /**
   * 物理弹簧（`springMotion`）。**注意**：按 ArkUI 官方《弹簧曲线》指南，
   * 该类曲线的 `duration` 参数**不生效**，时长由物理参数与属性变化量自动计算；
   * 因此不要塞进需要精确时序的编舞里，只用于可中断场景（按压回弹、拖拽松手回位）。
   *
   * **参数为项目自定**——Duolingo 未公开其弹簧数值（只有 "ease-out spring" 这类
   * 形容词）。dampingFraction < 1 才有回弹，值越小越弹。
   */
  static readonly SPRING_PRESS: ICurve = curves.springMotion(0.28, 0.85)
  static readonly SPRING_SETTLE: ICurve = curves.springMotion(0.40, 0.90)

  /**
   * 居中模态弹窗（首页体重 gate）进场弹簧：response 0.42s / dampingFraction 0.72。
   * 取 0.72 而非 SPRING_SETTLE 的 0.90——后者接近临界阻尼、几乎无过冲，
   * 「缩放 + 弹簧弹出」需要肉眼可见的回弹。参数为项目自定（同上方两枚）。
   */
  static readonly SPRING_MODAL_IN: ICurve = curves.springMotion(0.42, 0.72)
  /** 居中模态弹窗进场起始缩放。比全模态的 MODAL_POP_SCALE(0.92) 更收，突出「弹出来」。 */
  static readonly MODAL_GATE_SCALE: number = 0.86

  // ── 设计系统 v2 统一弹簧（FlClash/prism_ui 实测值，docs/ui/design-system-v2.md §3）──
  // 口径同底栏：springMotion(T, ζ)，T=2π/√k。安卓 FtMotion 同名 *_DAMPING/*_STIFFNESS 逐值对应。
  // 规则：位移/缩放一律弹簧、可打断继承速度；只有纯透明度可用 200–220ms easeInOut。
  /** 按压膨胀（不是缩小）：k=311, ζ=0.593。小控件最多放大 1.25 倍、总生长上限 16vp。 */
  static readonly SPRING_SWELL: ICurve = curves.springMotion(0.36, 0.59)
  static readonly SWELL_MAX_GROWTH: number = 16
  static readonly SWELL_MAX_SCALE: number = 1.25
  /** 拖动拉扯上限 = 短边 × 7/32，拉力走橡皮筋衰减。 */
  static readonly PULL_LIMIT_RATIO: number = 0.21875
  /** 分段控件滑块滑移：k=240, ζ=0.85，过冲约 0.6%。 */
  static readonly SPRING_SEG_SLIDE: ICurve = curves.springMotion(0.41, 0.85)
  /** 分段透镜按下抬起外扩：k=600, ζ=1.0，临界阻尼。 */
  static readonly SPRING_SEG_LIFT: ICurve = curves.springMotion(0.26, 1.0)
  /** 分段透镜拖动跟手：k=500, ζ=0.87。硬跟手不飘，落位才换 SEG_SLIDE。 */
  static readonly SPRING_SEG_FOLLOW: ICurve = curves.springMotion(0.28, 0.87)
  /** 透镜抬起外扩比例：横向微扩、纵向冲出轨道（与安卓同值）。 */
  static readonly LENS_LIFT_SCALE_X: number = 1.04
  static readonly LENS_LIFT_SCALE_Y: number = 1.18
  /** 底部 Sheet 吸附/呈现：临界阻尼，档位 56%/90%（见规格 §3）。 */
  static readonly SPRING_SHEET: ICurve = curves.springMotion(0.35, 1.0)
  /** 锚点菜单打开（从控件长出）：k=400, ζ=0.754，峰值过冲约 2.8%。 */
  static readonly SPRING_POPUP_OPEN: ICurve = curves.springMotion(0.31, 0.75)
  /** 锚点菜单关闭（缩回控件）：k=165, ζ=0.80，内容先模糊淡出。 */
  static readonly SPRING_POPUP_CLOSE: ICurve = curves.springMotion(0.49, 0.80)
  /** 居中弹窗进场：k=522, ζ=1.0，scale 1.2→1；退出只淡出不缩放。 */
  static readonly SPRING_ALERT_IN: ICurve = curves.springMotion(0.28, 1.0)
  static readonly ALERT_ENTER_SCALE: number = 1.2
  /** 页面推进：临界阻尼 T=0.30，旧页后退 30% 并变暗 10%。 */
  static readonly SPRING_PAGE_PUSH: ICurve = curves.springMotion(0.30, 1.0)
  /** 分组展开/折叠：k=632, ζ=1.0，整块抽出，不淡入不交错。 */
  static readonly SPRING_UNFOLD: ICurve = curves.springMotion(0.25, 1.0)
  /** 搜索框形变展开：k=390, ζ=0.75；关闭更快，见规格。 */
  static readonly SPRING_SEARCH: ICurve = curves.springMotion(0.32, 0.75)
  /** 内容 blur+fade 的模糊量（vp）：出现 4→0，消失先糊后缩。 */
  static readonly CONTENT_BLUR: number = 4

  // ── 底部导航 v2 弹簧语汇（FlClash 的 8 弹簧状态机取 6 枚）───────────────
  //
  // 参数口径：`springMotion(T, ζ)`，T 是**自然周期**（秒），ζ 是阻尼比。
  // FlClash 源码给的是 `k`(stiffness) 与 `dampingRatio`，两者换算（质量归一）：
  //     ω = √k，T = 2π/ω ⇒ k = 4π²/T²；ζ 直接沿用 dampingRatio（FlClash 里 ζ = 1 − bounce）。
  // 下面每条的注释都写出它对应的 FlClash k/ζ，便于回源头核对：
  //     travel 246.7/0.85 · follow 1024/0.9 · press 311/0.593 · lift 631.7/1.0
  //     jelly 100/0.4 · track 2741.6/1.0
  //
  // Android 侧 `FtMotion.NAV_SPRING_*` 用 Compose 的 `spring(ζ, k)`，**数值就是这里的 k/ζ**，
  // 两端改一侧必须改另一侧（`tools/check-nav-parity.test.mjs` 会比对）。
  //
  // 注意：`springMotion` 的 duration 不生效（见上方 SPRING_PRESS 注释），
  // 这些曲线**只能**配合 `animateTo`/`.animation({curve})` 使用，不要塞进需要精确时序的编舞。

  /** 滑块跨格移动：T=0.40s, ζ=0.85（k=246.7）。主运动，收尾轻弹。 */
  static readonly NAV_SPRING_TRAVEL: ICurve = curves.springMotion(0.40, 0.85)
  /** 拖动跟手：T=0.20s, ζ=0.90（k≈987）。极硬——跟手不飘靠这一条。 */
  static readonly NAV_SPRING_FOLLOW: ICurve = curves.springMotion(0.20, 0.90)
  /** 轨道按下鼓起 / 松手回落：T=0.36s, ζ=0.60（k≈311）。 */
  static readonly NAV_SPRING_PRESS: ICurve = curves.springMotion(0.36, 0.60)
  /** 滑块按下放大 / 到位后回落：T=0.25s, ζ=1.0（k≈632）。临界阻尼，干脆不过冲。 */
  static readonly NAV_SPRING_LIFT: ICurve = curves.springMotion(0.25, 1.0)
  /** 滑块形变（jelly）：T=0.63s, ζ=0.40（k=100）。ζ 明显 < 1 → 液体感的余振。 */
  static readonly NAV_SPRING_JELLY: ICurve = curves.springMotion(0.63, 0.40)
  /** 越界橡皮筋跟随：T=0.12s, ζ=1.0（k≈2742）。最快的一条，橡皮筋才有「即时」手感。 */
  static readonly NAV_SPRING_TRACK: ICurve = curves.springMotion(0.12, 1.0)

  /**
   * 减少动画降级下的固定时长（毫秒）。
   *
   * 规格要求 ≤150ms；取 120（与 `DURATION_PRESS` 同值）——降级不是「变慢的动画」，
   * 而是「几乎 instantaneous 的切换」，仍在可感知范围内。
   */
  static readonly DURATION_NAV_REDUCED: number = 120

  // ── 入场语汇（与 Android `FtMotion.DURATION_ENTER / DURATION_STAGGER / EASE_ENTER` 同值）──
  // 卡片按块错峰上浮淡入。此前 Harmony 缺这组 token，首页/个人页是硬切，而 Android 有节奏。
  static readonly DURATION_ENTER: number = 320
  static readonly DURATION_STAGGER: number = 40
  // 曲线复用文件底部既有的 `EASE_ENTER`（string 版，值同为 cubic-bezier(0.2, 0.8, 0.2, 1)）。
  // 不再定义 ICurve 版本——同名会触发 ArkTS 的 Duplicate identifier。
  // 逐帧补间需要 `curve.interpolate(t)` 求缓动值（string 版只能交给 animateTo），
  // 故另起一名 `EASE_ENTER_CURVE`，两版数值相同，见下方环形进度补间。
  static readonly EASE_ENTER_CURVE: ICurve = curves.cubicBezierCurve(0.2, 0.8, 0.2, 1)

  // ── 环形进度补间（首页今日卡「本周进度」环 + 中心数字）──
  // 与 Android `FtMotion.DURATION_RING_FILL` 同值：同一条曲线（EASE_ENTER）、同一时长，
  // 环的扫过角度与中心数字由同一个缓动值驱动，保证「同步」不是两条独立动画的巧合。
  static readonly DURATION_RING_FILL: number = 1200

  // 全模态弹出转场（训练预览页）：中心缩放的起始比例
  static readonly MODAL_POP_SCALE: number = 0.92
  // 弹出转场时长——比 sheet 面板语汇（DURATION_PANEL/OVERLAY）更短更利落，
  // 故单独取值，不动共享 token，避免连带改到动作库/身体数据的 sheet。
  static readonly DURATION_MODAL_POP: number = 200
  static readonly DURATION_MODAL_SCRIM: number = 160

  // 按钮按压缩放（docs/ui/buttons.md §2）：平面按压只做 0.99 内收，时长 DURATION_PRESS。
  // 与 Android `FtMotion.PRESS_CTA_SCALE` 同值。
  static readonly PRESS_CTA_SCALE: number = 0.99

  // Press scale factors（v2 已弃用方向：新组件按压用 SPRING_SWELL 膨胀；
  // 训练输入等高频控件保留内收，见 design-system-v2.md §3 训练场景克制）
  static readonly PRESS_PRIMARY: number = 0.985
  static readonly PRESS_CHIP: number = 0.97
  static readonly PRESS_ICON: number = 0.96
  static readonly PRESS_SHORTCUT: number = 0.98
  static readonly PRESS_SEGMENT: number = 0.97
  static readonly PRESS_TAB_PILL: number = 0.96
  static readonly PRESS_BACK: number = 0.94
  /**
   * 关闭键「×」的按压收起比例。比 `PRESS_BACK`(0.94) 更收——12vp 的线条在 0.94 下
   * 几乎看不出位移，配合 `SPRING_PRESS` 需要足够行程才能看出「按下—弹回」。
   */
  static readonly PRESS_CLOSE: number = 0.86

  // 字段错误「左右抖动」——输入框在 X 轴上来回位移，用于校验失败的即时反馈。
  // 规格逐字对应设计给出的 CSS `@keyframes shake`：峰值 10px、10 段 × 50ms（总 500ms）。
  // 设计基准 390vp 屏下 1px = 1vp（原型画布 390×844，见 CanvasScale.ets 注释）。
  static readonly SHAKE_AMPLITUDE: number = 10
  static readonly DURATION_SHAKE_STEP: number = 50
  // 抖动曲线：CSS `ease-in-out` 的等价贝塞尔 (0.42, 0, 0.58, 1)。
  // 不复用 EASE_MOTION——那是按压语汇（更快收束），抖动需在每段关键帧间隔内缓入缓出。
  static readonly EASE_SHAKE: ICurve = curves.cubicBezierCurve(0.42, 0, 0.58, 1)

  static readonly EASE_IN_OUT: string = 'cubic-bezier(0.4, 0.0, 0.2, 1.0)'
  static readonly EASE_OUT: string = 'cubic-bezier(0.0, 0.0, 0.2, 1.0)'
  static readonly EASE_STANDARD: string = 'cubic-bezier(0.28, 0, 0.22, 1)'
  static readonly EASE_ENTER: string = 'cubic-bezier(0.2, 0.8, 0.2, 1)'
  static readonly EASE_PRESS: string = 'cubic-bezier(0.4, 0.0, 0.2, 1.0)'
}

/**
 * 首页「本周进度」环的视觉参数。
 *
 * 双端逐值同源：Android 侧颜色在 `FtColor.ring*`、尺寸在其 `HomeScreen.kt` 内的私有 `RingTokens`。
 *
 * 为什么环是自绘而不是 `Progress` 组件：`ProgressType.Ring` 的 style 只有
 * `strokeWidth` / `scaleCount` / `scaleWidth` / `enableSmoothEffect`，
 * 圆头端帽所需的 `strokeRadius` 仅声明在 `LinearStyleOptions`（SDK `progress.d.ts`）——
 * 组件路径做不出圆头，而平切端头正是这个环原先最显眼的廉价感来源。
 */
export class RingTokens {
  /** 环控件边长（vp）。半径由 `(SIZE - STROKE) / 2` 导出。 */
  static readonly SIZE: number = 96
  /** 主弧与未完成轨道的描边宽 */
  static readonly STROKE: number = 7
  /** 玻璃包边：环带内外各 1vp 的极淡轮廓，制造「玻璃管」观感 */
  static readonly GLASS_WIDTH: number = 9
  /** 近晕 / 远晕：两层圆弧衰减替代 blur，无 GPU 滤镜依赖，双端可同构 */
  static readonly GLOW_NEAR_WIDTH: number = 11
  static readonly GLOW_FAR_WIDTH: number = 16

  static readonly TRACK: string = 'rgba(255,255,255,0.12)'
  /** 达成态轨道淡出，让闭环本身更亮 */
  static readonly TRACK_DONE: string = 'rgba(255,255,255,0.06)'
  static readonly GLASS: string = 'rgba(255,255,255,0.05)'
  static readonly GLOW_NEAR: string = 'rgba(80,236,167,0.16)'
  static readonly GLOW_FAR: string = 'rgba(80,236,167,0.10)'
  /** 达成态光晕：常态 ×1.4（0.16→0.224、0.10→0.14） */
  static readonly GLOW_NEAR_DONE: string = 'rgba(80,236,167,0.224)'
  static readonly GLOW_FAR_DONE: string = 'rgba(80,236,167,0.14)'
  static readonly INNER_BORDER: string = 'rgba(255,255,255,0.06)'

  /** 低于该进度不画弧与光晕：圆头端帽在 0 附近会留下一个孤立圆点 */
  static readonly MIN_ARC: number = 0.004
  /** 达成态阈值（浮点比较留出补间收尾余量） */
  static readonly DONE_ARC: number = 0.999
}

export class TouchTokens {
  static readonly MIN_TARGET: number = 48
  static readonly TAB_ICON: number = 24
  static readonly TAB_BAR_HEIGHT: number = 56
  static readonly INPUT_HEIGHT: number = 48
  static readonly BUTTON_HEIGHT_DEFAULT: number = 48
  static readonly BUTTON_HEIGHT_SMALL: number = 36
  static readonly BUTTON_HEIGHT_LARGE: number = 56
  static readonly BUTTON_HEIGHT_HERO: number = 56
  static readonly SEGMENT_HEIGHT: number = 40
  static readonly STATUS_PILL_HEIGHT: number = 28
  static readonly MINI_BUTTON_HEIGHT: number = 36
  static readonly CARD_MEDIA_HEIGHT: number = 120
  static readonly CARD_COVER_SIZE: number = 64
  static readonly CARD_MIN_HEIGHT_SM: number = 104
  static readonly CARD_MIN_HEIGHT_MD: number = 118
  static readonly HERO_CARD_MIN_HEIGHT: number = 220
  static readonly AVATAR_SIZE: number = 56
  static readonly HERO_HEIGHT: number = 200
  static readonly TAB_BAR_HEIGHT_HOME: number = 56
  static readonly TAB_ACTIVE_DOT: number = 44
  static readonly TOP_CONTEXT_BUTTON: number = 44
  static readonly CALENDAR_CELL: number = 32
  static readonly PROGRESS_BAR_HEIGHT: number = 12
  static readonly TIMELINE_COL_WIDTH: number = 20
  static readonly MUSCLE_TAG_PADDING_V: number = 1
  static readonly MUSCLE_TAG_PADDING_H: number = 6
}

export class GridTokens {
  static readonly BREAKPOINT_SM: number = 320
  static readonly BREAKPOINT_MD: number = 600
  static readonly BREAKPOINT_LG: number = 840
  static readonly COLUMNS_SM: number = 4
  static readonly COLUMNS_MD: number = 8
  static readonly COLUMNS_LG: number = 12
  static readonly GUTTER: number = 12
  static readonly MARGIN: number = 16
  static readonly PAGE_MAX_WIDTH_MOBILE: number = 430
  static readonly PAGE_MARGIN_MOBILE: number = 16
  static readonly PAGE_MARGIN_WIDE: number = 20
  static readonly CARD_GAP: number = 16
}

export class MuscleColorMap {
  static getColor(muscle: string): string {
    if (muscle === '胸') { return ColorTokens.MUSCLE_CHEST }
    if (muscle === '背') { return ColorTokens.MUSCLE_BACK }
    if (muscle === '腿') { return ColorTokens.MUSCLE_LEGS }
    if (muscle === '肩') { return ColorTokens.MUSCLE_SHOULDERS }
    if (muscle === '臂') { return ColorTokens.MUSCLE_ARMS }
    if (muscle === '腹') { return ColorTokens.MUSCLE_ABS }
    return ColorTokens.MUSCLE_DEFAULT
  }
}

export class StopwatchTokens {
  static readonly DIAL_BASE: string = '#171717'
  static readonly DIAL_OVERLAY: string = 'rgba(69,201,161,0.04)'
  static readonly DIAL_INNER: string = 'rgba(69,201,161,0.02)'
  static readonly BEZEL_STROKE: string = 'rgba(255,255,255,0.10)'
  static readonly SECOND_HAND: string = '#45C9A1'
  static readonly MINUTE_HAND: string = '#EDF6F2'
  static readonly TICK_MAJOR: string = 'rgba(237,246,242,0.92)'
  static readonly TICK_MINOR: string = 'rgba(237,246,242,0.24)'
  static readonly SUBDIAL_FILL: string = '#1F1F1F'
  static readonly SUBDIAL_STROKE: string = 'rgba(255,255,255,0.10)'
  static readonly CENTER_RING: string = 'rgba(69,201,161,0.24)'
  static readonly RUNNING_GLOW: string = 'rgba(181,152,105,0.24)'
  static readonly CASE_SIZE: number = 280
  static readonly CONTAINER_HEIGHT: number = 320
}

/**
 * 图标口径 v1。
 *
 * 视框/描边/端点三项取自既有 pencil-lucide-* 族实测规格（24 视框、stroke-width 2、
 * round cap 与 join），是当前唯一风格自洽的一族，故以其为基准而不再新造第三套。
 *
 * 尺寸梯度对齐 TouchTokens.TAB_ICON = 24，避免两处各自声明图标边长。
 *
 * ⚠ 染色边界：ArkUI 的 Image.fillColor 只替换 SVG 的 fill，对 stroke 无效。
 *   - stroke-based 图标（pencil-lucide-* 这批）色彩写死在文件里，无法运行时改色；
 *   - 需要随状态/主题变色的图标，必须是 fill-based（如 pencil-tab-workout.svg）。
 *   详见 apps/harmony/tools/check-icon-assets.mjs 的文档头。
 */
export class IconTokens {
  static readonly VIEWBOX: number = 24
  static readonly STROKE_WIDTH: number = 2
  static readonly SIZE_XS: number = 12
  static readonly SIZE_SM: number = 16
  static readonly SIZE_MD: number = 20
  static readonly SIZE_LG: number = 24
  static readonly SIZE_XL: number = 30
}

/**
 * 媒体口径 —— 动作演示图/卡的圆角、比例与加载过渡。
 *
 * 两个圆角值来自实测现状而非拍脑袋：列表卡 14（原 ExerciseLibraryPage.ets:62 的
 * LIB_MEDIA_RADIUS）、内联卡 16（原 ActiveContent.ets 的 DEMO_PHOTO_RADIUS，注释
 * 写明与 demoCard 标题条对齐）。本波只做收编、不改数值——改数值等于改像素基线。
 *
 * 为什么圆角要分两档而不统一：列表卡在 4:3 网格里、内联卡在正方形容器里，
 * 视觉圆角半径需与各自的卡面尺寸成比例；统一成一个值必然有一侧显得过钝或过方。
 */
export class MediaTokens {
  static readonly RADIUS_GRID: number = 14
  static readonly RADIUS_INLINE: number = 16
  static readonly ASPECT_CARD: number = 4 / 3
  static readonly FADE_DURATION: number = 180
  static readonly PLACEHOLDER_ICON: number = 30
  static readonly PLACEHOLDER_BG: string = 'rgba(255,255,255,0.04)'
  static readonly PLACEHOLDER_ICON_COLOR: string = 'rgba(255,255,255,0.32)'
}
