/**
 * SettingsService — 应用设置持久化服务。
 *
 * 功能 #5 设置模块：通用偏好（语言 / 周开始日）与各类开关状态的本地存储。
 * 存储：fit_tracker_settings（Preferences），模块级单例，调用方直接导入默认实例。
 * 归属边界：
 *  - 体重单位不在此 store —— 复用 UserProfileService.weightUnit（单一数据源，随云同步 envelope 流转）；
 *  - 云同步为恒定自动（无开关项），不在本 store。
 *
 * `anonymous`（匿名使用数据）**已有消费点**：每次读设置 / 写该开关时镜像进 `TelemetryService`，
 * 关掉即一条埋点都不发（`TelemetryService.setAnonymousEnabled`）。它默认 false，属 opt-in。
 * 默认值与设置页原型（fittracker-settings.html）及现有 UI 初值一致。
 */
import { preferences } from '@kit.ArkData'
import { i18n } from '@kit.LocalizationKit'
import { WeekStart } from '../utils/WeekUtils'
import TelemetryService from '../telemetry/TelemetryService'

const STORE_NAME = 'fit_tracker_settings'
const KEY_LANGUAGE = 'language'
const KEY_WEEK_START = 'week_start'
const KEY_REMINDER = 'reminder'
const KEY_ACHIEVEMENT = 'achievement'
const KEY_SOUND = 'sound'
const KEY_KEEP_ON = 'keep_on'
const KEY_ANONYMOUS = 'anonymous'
/**
 * 体重目标（kg）；`0` = 用户从未设置。
 *
 * 归本 store 而不归 `UserProfileService`：单位是随云同步 envelope 流转的档案字段，而目标体重
 * 只是回顾页的展示辅助值——纳入 envelope 需同步改备份包与 `normalizePayloadForHash` 白名单，
 * 收益不抵风险（已在计划「同步失明陷阱」条目标注）。故仅本地持久化，换设备需重设。
 */
const KEY_WEIGHT_GOAL = 'weight_goal_kg'
/**
 * 「隐私政策已改、请在应用内告知」的一次性提示是否已看过。
 *
 * **键名带内容版本号**（`_v1`）：下次条款实质变更时改成 `_v2`，老用户会重新看到一次提示——
 * 这正是政策里那句「this policy will be updated accordingly and you will be notified in the app」
 * 的落地。不按「每版本弹一次」实现：那会让只改了措辞的补丁版本也弹，读成骚扰。
 */
const KEY_PRIVACY_NOTICE = 'privacy_notice_v1'

/** 目标体重合法区间（kg）——与回顾页目标弹窗的越界校验同口径。 */
const WEIGHT_GOAL_MIN_KG = 30
const WEIGHT_GOAL_MAX_KG = 200

export type AppLanguage = 'zh-CN' | 'en-US'
export type SettingsToggleKey = 'reminder' | 'achievement' | 'sound' | 'keepOn' | 'anonymous'

export interface AppSettings {
  language: AppLanguage
  weekStart: WeekStart
  reminder: boolean
  achievement: boolean
  sound: boolean
  keepOn: boolean
  anonymous: boolean
  /** 回顾页体重目标（kg）；`0` = 未设置（不画目标线）。 */
  weightGoalKg: number
}

const DEFAULT_SETTINGS: AppSettings = {
  language: 'zh-CN',
  weekStart: 'monday',
  reminder: true,
  achievement: false,
  sound: true,
  keepOn: true,
  anonymous: false,
  weightGoalKg: 0
}

/**
 * 把 BCP-47 语言标签归一为应用支持的语言。
 *
 * 只判语言前缀：应用仅提供 `zh_CN` / `en_US` 两套资源，`zh-Hant`、`fr` 等不匹配任何限定目录，
 * 最终都回落到 base 资源（简体中文），归 `zh-CN` 才与界面实际渲染一致。
 */
export function toAppLanguage(tag: string): AppLanguage {
  if (tag.toLowerCase().startsWith('en')) {
    return 'en-US'
  }
  return 'zh-CN'
}

/**
 * 当前实际生效的应用语言——设置页语言选中态的唯一真源。
 *
 * 优先级与 Android `currentLanguageTag()` 同口径：应用级语言偏好 → 系统语言。
 * 不能用 `loadSettings().language` 回显：该字段是「用户显式选择过的语言」，从未选择时恒为默认
 * `zh-CN`，而界面语言此时跟随系统——系统英文就会出现「界面英文、设置项却勾着简体中文」。
 */
export function resolveEffectiveAppLanguage(): AppLanguage {
  try {
    const preferred: string = i18n.System.getAppPreferredLanguage()
    if (preferred.length > 0) {
      return toAppLanguage(preferred)
    }
    return toAppLanguage(i18n.System.getSystemLanguage())
  } catch (e) {
    return 'zh-CN'
  }
}

class SettingsService {
  private lastPersistenceError: string = ''

  getLastPersistenceError(): string {
    return this.lastPersistenceError
  }

  async loadSettings(context: Context): Promise<AppSettings> {
    this.lastPersistenceError = ''
    try {
      const prefs = await preferences.getPreferences(context, STORE_NAME)
      const language = await prefs.get(KEY_LANGUAGE, DEFAULT_SETTINGS.language) as string
      const weekStart = await prefs.get(KEY_WEEK_START, DEFAULT_SETTINGS.weekStart) as string
      const reminder = await prefs.get(KEY_REMINDER, DEFAULT_SETTINGS.reminder) as boolean
      const achievement = await prefs.get(KEY_ACHIEVEMENT, DEFAULT_SETTINGS.achievement) as boolean
      const sound = await prefs.get(KEY_SOUND, DEFAULT_SETTINGS.sound) as boolean
      const keepOn = await prefs.get(KEY_KEEP_ON, DEFAULT_SETTINGS.keepOn) as boolean
      const anonymous = await prefs.get(KEY_ANONYMOUS, DEFAULT_SETTINGS.anonymous) as boolean
      const weightGoalKg = await prefs.get(KEY_WEIGHT_GOAL, DEFAULT_SETTINGS.weightGoalKg) as number
      const settings: AppSettings = {
        language: this.normalizeLanguage(language),
        weekStart: this.normalizeWeekStart(weekStart),
        reminder: reminder,
        achievement: achievement,
        sound: sound,
        keepOn: keepOn,
        anonymous: anonymous,
        weightGoalKg: this.normalizeGoalKg(weightGoalKg)
      }
      // 埋点闸口：用户同意只从设置来（唯一真源就是这里）。上报层不自己读盘、不缓存第二份，
      // 只在每次读/写设置时被镜像一次；`anonymous=false` → 一条都不发。
      TelemetryService.setAnonymousEnabled(settings.anonymous)
      return settings
    } catch (error) {
      this.lastPersistenceError = 'load_settings_failed'
      // 读盘失败一律按「未同意」处理：宁可少发，不拿异常当同意。
      TelemetryService.setAnonymousEnabled(false)
      return this.getDefaultSettings()
    }
  }

  async saveLanguage(context: Context, language: AppLanguage): Promise<void> {
    this.lastPersistenceError = ''
    try {
      const prefs = await preferences.getPreferences(context, STORE_NAME)
      await prefs.put(KEY_LANGUAGE, this.normalizeLanguage(language))
      await prefs.flush()
    } catch (error) {
      this.lastPersistenceError = 'save_language_failed'
    }
  }

  async saveWeekStart(context: Context, weekStart: WeekStart): Promise<void> {
    this.lastPersistenceError = ''
    try {
      const prefs = await preferences.getPreferences(context, STORE_NAME)
      await prefs.put(KEY_WEEK_START, this.normalizeWeekStart(weekStart))
      await prefs.flush()
    } catch (error) {
      this.lastPersistenceError = 'save_week_start_failed'
    }
  }

  async saveToggle(context: Context, key: SettingsToggleKey, enabled: boolean): Promise<void> {
    this.lastPersistenceError = ''
    try {
      const prefs = await preferences.getPreferences(context, STORE_NAME)
      await prefs.put(this.resolveToggleStoreKey(key), enabled)
      await prefs.flush()
      if (key === 'anonymous') {
        // 落盘成功后才镜像：写失败时上报层保持旧值，不会出现「界面显示关了、其实还会发」。
        TelemetryService.setAnonymousEnabled(enabled)
      }
    } catch (error) {
      this.lastPersistenceError = 'save_toggle_failed'
    }
  }

  /**
   * 持久化回顾页体重目标（kg）；传 `0` 表示清除目标。
   *
   * 越界值不写入（`normalizeGoalKg` 归零），避免把越界值带进下次启动的展示态。
   */
  async saveWeightGoal(context: Context, kg: number): Promise<void> {
    this.lastPersistenceError = ''
    try {
      const prefs = await preferences.getPreferences(context, STORE_NAME)
      await prefs.put(KEY_WEIGHT_GOAL, this.normalizeGoalKg(kg))
      await prefs.flush()
    } catch (error) {
      this.lastPersistenceError = 'save_weight_goal_failed'
    }
  }

  /**
   * 一次性条款变更提示是否还没看过（true = 该提示一次）。
   *
   * **读盘失败返回 true（按「未看过」处理）**：这是政策自拘束条款承诺的告知
   * （"you will be notified in the app"），漏告知 = 条款未履行且**无法事后补**；
   * 多告知只是可撤回的小代价（用户点掉、下次启动不再弹）。
   * 方向不能反：fail-closed 的是「有没有读出来」，不是「用户看没看过」。
   */
  async isPrivacyNoticePending(context: Context): Promise<boolean> {
    try {
      const prefs = await preferences.getPreferences(context, STORE_NAME)
      const seen = await prefs.get(KEY_PRIVACY_NOTICE, false) as boolean
      return !seen
    } catch (error) {
      // 读不出来 = 不知道用户看过没有 → 按未看过处理，并留一条可查记录（不是静默放行）。
      console.warn('[settings] privacy_notice state unreadable; treating as not-yet-shown')
      return true
    }
  }

  /**
   * 记下「已提示过」。
   *
   * **写失败与读失败方向相反**：写失败不重试、也不报错——下次启动会再提示一次，
   * 那只是可撤回的重复；而读失败必须按未看过（见上）。两者混成一句注释最容易反向。
   */
  async markPrivacyNoticeShown(context: Context): Promise<void> {
    try {
      const prefs = await preferences.getPreferences(context, STORE_NAME)
      await prefs.put(KEY_PRIVACY_NOTICE, true)
      await prefs.flush()
    } catch (error) {
      // 静默：提示是旁路，不能因写盘失败阻断任何流程
    }
  }

  getDefaultSettings(): AppSettings {
    return {
      language: DEFAULT_SETTINGS.language,
      weekStart: DEFAULT_SETTINGS.weekStart,
      reminder: DEFAULT_SETTINGS.reminder,
      achievement: DEFAULT_SETTINGS.achievement,
      sound: DEFAULT_SETTINGS.sound,
      keepOn: DEFAULT_SETTINGS.keepOn,
      anonymous: DEFAULT_SETTINGS.anonymous,
      weightGoalKg: DEFAULT_SETTINGS.weightGoalKg
    }
  }

  async clearSettings(context: Context): Promise<void> {
    this.lastPersistenceError = ''
    try {
      const prefs = await preferences.getPreferences(context, STORE_NAME)
      await prefs.delete(KEY_LANGUAGE)
      await prefs.delete(KEY_WEEK_START)
      await prefs.delete(KEY_REMINDER)
      await prefs.delete(KEY_ACHIEVEMENT)
      await prefs.delete(KEY_SOUND)
      await prefs.delete(KEY_KEEP_ON)
      await prefs.delete(KEY_ANONYMOUS)
      await prefs.delete(KEY_WEIGHT_GOAL)
      await prefs.flush()
    } catch (error) {
      this.lastPersistenceError = 'clear_settings_failed'
    }
  }

  private resolveToggleStoreKey(key: SettingsToggleKey): string {
    if (key === 'achievement') {
      return KEY_ACHIEVEMENT
    }
    if (key === 'sound') {
      return KEY_SOUND
    }
    if (key === 'keepOn') {
      return KEY_KEEP_ON
    }
    if (key === 'anonymous') {
      return KEY_ANONYMOUS
    }
    return KEY_REMINDER
  }

  private normalizeLanguage(value: string): AppLanguage {
    if (value === 'en-US') {
      return 'en-US'
    }
    return 'zh-CN'
  }

  private normalizeWeekStart(value: string): WeekStart {
    if (value === 'sunday') {
      return 'sunday'
    }
    return 'monday'
  }

  /**
   * 目标体重归一到「合法值或 0」。
   *
   * `0`、负数、`NaN`、越界值一律归 0（= 未设置）——UI 据此渲染空态。不静默收敛到边界值：
   * 那会把用户输入的 250 kg 变成 200 kg 并当作真实目标保存。
   */
  private normalizeGoalKg(value: number): number {
    if (!Number.isFinite(value)) {
      return 0
    }
    if (value < WEIGHT_GOAL_MIN_KG || value > WEIGHT_GOAL_MAX_KG) {
      return 0
    }
    return value
  }
}

export default new SettingsService()
