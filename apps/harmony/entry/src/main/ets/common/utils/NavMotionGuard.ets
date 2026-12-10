/**
 * NavMotionGuard —— 导航动效的系统级降级开关（「减少动画」）。
 *
 * ── 为什么不是读系统设置 ────────────────────────────────────────
 * Android 有现成的 `Settings.Global.ANIMATOR_DURATION_SCALE`（=0 即关动画），
 * 安卓侧 `FtNavMotion.reduced()` 直接读它。HarmonyOS **没有**对应的公开接口：
 * 已查 `@ohos.animator` / `@ohos.accessibility` / `@ohos.settings` 与官方文档检索，
 * 均无「动画时长缩放」或「移除动画」的读取入口。故这里退化为应用内开关：
 *
 *   1. 默认 `false`（全动效）；
 *   2. 由壳层/设置页在拿到等价信号时置为 `true`，本组件无需重启即可降级；
 *   3. 降级语义与 Android 完全一致（见规格 §4 第 7 条）：位移 120ms 线性、
 *      无形变、无甩动、无触觉。
 *
 * 这是**已知能力缺口**，不是遗漏：Android 读系统、Harmony 读应用内标志，
 * 已记入 `design/04_component_specs/bottom_nav.md` 的「双端差异」表。
 */
export class NavMotionGuard {
  /** 为 true 时导航动效全部降级（≤150ms、无形变、无甩动、无触觉）。 */
  static reduceMotion: boolean = false
}
