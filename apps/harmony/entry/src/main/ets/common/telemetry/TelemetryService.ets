/**
 * TelemetryService —— 埋点上报层（鸿蒙侧）。**默认关闭，端点未就绪时不发任何字节**。
 *
 * 与 `TelemetryEventCatalog.ets` 的分工：catalog 是「允许上报什么」的唯一清单（纯常量，
 * 由 `tools/check-parity.mjs` 第 6 项三方校验 + 第 8 项对齐 `contracts/telemetry-events.json`），
 * 本文件只负责「怎么送出去」。因此这里**不声明任何事件名**——调用点直接写事件名字面量，
 * 由 `isAllowed()` 按 catalog 校验；拼错、多传键、传了白名单外的枚举值，都会在上报前被丢弃。
 *
 * 丢弃**不再只是 console.warn**：每条丢弃按 reason 落本地计数（见 `TELEMETRY_DROP_*` 与
 * `dropCounts()`），四类本地校验 + 两类通道回执。为什么必须计数：丢弃是静默的，没有计数时
 * 「安卓少发一个事件」只能靠人肉比对漏斗；有计数就能直接读出「哪一类因为什么被丢了多少条」。
 * 计数只在内存里（不落盘、不上报），进程重启归零——它是诊断量，不是业务数据。
 *
 * 为什么现在不接网络：
 *  - 服务端 `telemetry_config.enabled` 默认 false（隐私政策未终审），此时写入会被触发器丢弃；
 *  - 客户端开关同口径默认关，且 HTTP 端点尚未交付。
 * 故 `sink` 默认 undefined = 关闭。交付端点后只需在任何启动位置调一次
 * `TelemetryService.useSink(new HttpTelemetrySink(...))`，调用点一行都不用改。
 * 届时 sink 只多做两件事：把 HTTP 状态码交给 `noteHttpStatus(code)`（4xx 记 `http_4xx`、
 * 其余非 2xx 记 `http_error`），以及按 `isRetryableStatus(code)` 决定是否重发——4xx 一律不重发。
 * 两条都必须吞异常：埋点是旁路，任何失败都不得冒泡到调用点（不弹窗、不阻断、不影响登录与训练）。
 *
 * 隐私红线（与 catalog 同一份）：props 只允许清单里的键与值；不得携带 userId / phone /
 * email / nickname / 身高体重 / planId / sessionId / 组次重量 / 任何系统设备标识 / 自由文本。
 */
import { TELEMETRY_EVENT_SPECS, TelemetryEventSpec, TelemetryPropSpec } from '../services/TelemetryEventCatalog'

/**
 * 单个上报属性（catalog 的 props 白名单逐条校验后才会进 sink）。
 *
 * 值分两条通道：枚举型走 [value]（字符串），数值型走 [valueNumber]（真数字）。
 * 为什么要分开：契约里 `workout_completed.exercise_count` 是 **integer**，服务端按
 * `jsonb_typeof(v_value) <> 'number'` 校验，发成 `"5"` 会被硬拒 400；而字符串字段一律按
 * 枚举比对。两条通道让「类型」在编译期就分开，不必靠调用方自觉。
 */
export interface TelemetryProp {
  key: string
  /** 字符串值（枚举型）。数值型 prop 此字段为 ''。 */
  value: string
  /** 数值型值（如 exercise_count）。undefined = 本 prop 不是数值型。 */
  valueNumber?: number
}

/** 上报通道。端点交付后实现本接口并注入即可，调用点不变。 */
export interface TelemetrySink {
  send(eventName: string, props: TelemetryProp[], occurredAt: number): void
}

/** 丢弃原因 1：事件名不在 catalog 里（拼错、或删了 catalog 条目忘了改调用点）。 */
export const TELEMETRY_DROP_UNKNOWN_EVENT: string = 'unknown_event'
/** 丢弃原因 2：prop 键不在该事件的声明里（传了 catalog 没有的键）。 */
export const TELEMETRY_DROP_UNKNOWN_PROP: string = 'unknown_prop_key'
/** 丢弃原因 3：prop 值不在声明的枚举里（白名单内的键、白名单外的值）。 */
export const TELEMETRY_DROP_ENUM_RANGE: string = 'enum_value_out_of_range'
/** 丢弃原因 4：其余 props 形状问题（最常见：事件声明不带 props，却传了 props）。 */
export const TELEMETRY_DROP_OTHER_PROPS: string = 'other_props'
/** 通道回执：HTTP 4xx（客户端错误，重发也不会有不同结果，**不重试**）。 */
export const TELEMETRY_DROP_HTTP_4XX: string = 'http_4xx'
/** 通道回执：其余失败（5xx / 网络不可达 / 超时），与 4xx 分开计数，便于区分「我们错了」和「对面挂了」。 */
export const TELEMETRY_DROP_HTTP_ERROR: string = 'http_error'

/** 交付状态：已注入通道（**仍不代表对端可达**，通道实现负责真正的投递）。 */
export const TELEMETRY_DELIVERY_WIRED: string = 'wired'
/** 交付状态：未接线。本轮不实现 HttpTelemetrySink，此时只能证明本地计数。 */
export const TELEMETRY_DELIVERY_NOT_WIRED: string = 'not_wired'

/** 按 reason 的本地丢弃计数快照（只读副本，调用方改不动内部状态）。 */
export interface TelemetryDropCounts {
  unknownEvent: number
  unknownPropKey: number
  enumOutOfRange: number
  otherProps: number
  http4xx: number
  httpError: number
}

class TelemetryService {
  /**
   * 上报通道。undefined = 关闭（默认）。
   *
   * 刻意不用「enabled + sink」两个开关：两个布尔量会组合出「enabled 但没通道」这种
   * 半开状态，判断点写错就静默失效。一个可空通道就是唯一真源。
   */
  private sink: TelemetrySink | undefined = undefined
  /** 已上报过的「一次性」事件名（见 `reportOnce`），避免每次刷新都重复发。 */
  private reportedOnce: string[] = []
  /** 本地丢弃计数（内存态，进程内累加；键是 `TELEMETRY_DROP_*` 那六个 reason）。 */
  private dropCount: TelemetryDropCounts = {
    unknownEvent: 0,
    unknownPropKey: 0,
    enumOutOfRange: 0,
    otherProps: 0,
    http4xx: 0,
    httpError: 0
  }
  /**
   * 用户的「匿名使用数据」同意（镜像自 `SettingsService.anonymous`，默认 false = 不同意）。
   *
   * **与 sink 是两件事**：sink 存在 = 有通道可送；本开关 = 用户同意送。两个都成立才会发。
   * 不能拿 `sink != undefined` 代表用户意愿——那等于「装上通道就无视用户开关」。
   */
  private anonymousEnabled: boolean = false

  /** 通道是否已接线（只看「有没有通道」，不看用户同意）。 */
  isWired(): boolean {
    return this.sink !== undefined
  }

  /** 是否**真的会发**：有通道 且 用户同意。两个条件缺一都不发。 */
  isEnabled(): boolean {
    return this.sink !== undefined && this.anonymousEnabled
  }

  /** 用户的「匿名使用数据」同意（默认 false；由设置服务在读写设置时镜像进来）。 */
  isAnonymousEnabled(): boolean {
    return this.anonymousEnabled
  }

  /**
   * 设置用户同意。默认 false —— 用户不开就什么都不发（opt-in）。
   *
   * 调用点只有设置服务（读设置 / 写开关）与测试；这样「界面上的开关」与「真的发不发」
   * 是同一份值，不会出现「关了还在发」。
   */
  setAnonymousEnabled(enabled: boolean): void {
    this.anonymousEnabled = enabled
  }

  /**
   * 交付状态。`'not_wired'` 时**一切「已发出 / 没发出」的结论都不成立**——`report()` 会在
   * 第一行早返回，能证明的只有本地计数。
   */
  deliveryState(): string {
    return this.sink === undefined ? TELEMETRY_DELIVERY_NOT_WIRED : TELEMETRY_DELIVERY_WIRED
  }

  /**
   * 断言「真的会走到通道」。sink 未接线时抛错，让依赖投递的断言显式红，而不是真空通过。
   *
   * 为什么必须有这道守卫：未接线时 `report()` 在第一行早返回，于是「开关关闭 → 零上报」
   * 这类用例**永远为真**——它证明的只是早返回，不是投递。
   * 写测试时把「本地计数」与「是否已投递」分开：前者不需要通道，后者必须先在调用点过这道守卫
   * （未接线时由用例自己判红或显式 skip）。
   */
  requireWiredSink(): void {
    if (this.sink === undefined) {
      throw new Error('[telemetry] sink 未接线（' + TELEMETRY_DELIVERY_NOT_WIRED + '）：' +
        '该断言只能证明本地计数，不能证明已投递；本轮不实现 HttpTelemetrySink，不得把零上报当投递证据')
    }
  }

  /** 注入通道；传 undefined 即关闭。计数不随通道重置（它统计的是本进程发生过什么）。 */
  useSink(sink: TelemetrySink | undefined): void {
    this.sink = sink
    this.reportedOnce = []
  }

  /**
   * 上报一个事件。关闭状态、事件名不在清单、props 越界时静默丢弃。
   *
   * 不发异常：埋点是旁路，任何校验失败都不该影响用户正在做的事。
   */
  report(eventName: string, props: TelemetryProp[] = []): void {
    if (this.sink === undefined) {
      return
    }
    if (!this.anonymousEnabled) {
      // 用户没同意：直接不发。**不记任何 reason**——没有请求、没有坏载荷、也不是投递失败，
      // 记成任何一类都会污染「谁被拒了」的读数。要判断是不是被闸口挡住，读
      // isAnonymousEnabled()；要分辨两种零上报，靠发送条数而不是计数。
      return
    }
    const reason: string = this.classify(eventName, props)
    if (reason.length > 0) {
      this.recordDrop(reason)
      console.warn('[telemetry] dropped event ' + eventName + ' reason=' + reason +
        ' count=' + this.dropCountOf(reason).toString())
      return
    }
    this.sink.send(eventName, props, Date.now())
  }

  /** 同一进程内最多上报一次（用于「卡片露出一次」这类语义）。 */
  reportOnce(eventName: string, props: TelemetryProp[] = []): void {
    if (this.reportedOnce.indexOf(eventName) >= 0) {
      return
    }
    this.reportedOnce.push(eventName)
    this.report(eventName, props)
  }

  /** 按 catalog 校验（外部调用点 / 单测用）：true = 可以上报。 */
  isAllowed(eventName: string, props: TelemetryProp[]): boolean {
    return this.classify(eventName, props).length === 0
  }

  /**
   * 记一条丢弃。sink 自己拦下的（例如它认为 payload 不合规）也走这里，保证「所有丢弃都有计数」。
   */
  recordDrop(reason: string): void {
    if (reason === TELEMETRY_DROP_UNKNOWN_EVENT) {
      this.dropCount.unknownEvent += 1
    } else if (reason === TELEMETRY_DROP_UNKNOWN_PROP) {
      this.dropCount.unknownPropKey += 1
    } else if (reason === TELEMETRY_DROP_ENUM_RANGE) {
      this.dropCount.enumOutOfRange += 1
    } else if (reason === TELEMETRY_DROP_OTHER_PROPS) {
      this.dropCount.otherProps += 1
    } else if (reason === TELEMETRY_DROP_HTTP_4XX) {
      this.dropCount.http4xx += 1
    } else if (reason === TELEMETRY_DROP_HTTP_ERROR) {
      this.dropCount.httpError += 1
    }
  }

  /** 某个 reason 的累计丢弃数（未知 reason 返回 0）。 */
  dropCountOf(reason: string): number {
    if (reason === TELEMETRY_DROP_UNKNOWN_EVENT) {
      return this.dropCount.unknownEvent
    }
    if (reason === TELEMETRY_DROP_UNKNOWN_PROP) {
      return this.dropCount.unknownPropKey
    }
    if (reason === TELEMETRY_DROP_ENUM_RANGE) {
      return this.dropCount.enumOutOfRange
    }
    if (reason === TELEMETRY_DROP_OTHER_PROPS) {
      return this.dropCount.otherProps
    }
    if (reason === TELEMETRY_DROP_HTTP_4XX) {
      return this.dropCount.http4xx
    }
    if (reason === TELEMETRY_DROP_HTTP_ERROR) {
      return this.dropCount.httpError
    }
    return 0
  }

  /** 计数快照（给调试页 / 日志 / 单测读；返回副本，外部改不动内部）。 */
  dropCounts(): TelemetryDropCounts {
    const snapshot: TelemetryDropCounts = {
      unknownEvent: this.dropCount.unknownEvent,
      unknownPropKey: this.dropCount.unknownPropKey,
      enumOutOfRange: this.dropCount.enumOutOfRange,
      otherProps: this.dropCount.otherProps,
      http4xx: this.dropCount.http4xx,
      httpError: this.dropCount.httpError
    }
    return snapshot
  }

  /** 一行可读摘要（只列非零项；全零时给出「无丢弃」而不是空串）。 */
  dropSummary(): string {
    const parts: string[] = []
    this.appendCount(parts, TELEMETRY_DROP_UNKNOWN_EVENT, this.dropCount.unknownEvent)
    this.appendCount(parts, TELEMETRY_DROP_UNKNOWN_PROP, this.dropCount.unknownPropKey)
    this.appendCount(parts, TELEMETRY_DROP_ENUM_RANGE, this.dropCount.enumOutOfRange)
    this.appendCount(parts, TELEMETRY_DROP_OTHER_PROPS, this.dropCount.otherProps)
    this.appendCount(parts, TELEMETRY_DROP_HTTP_4XX, this.dropCount.http4xx)
    this.appendCount(parts, TELEMETRY_DROP_HTTP_ERROR, this.dropCount.httpError)
    if (parts.length === 0) {
      return '无丢弃'
    }
    return parts.join(' ')
  }

  /** 清空计数（单测用；进程重启本来就会归零）。 */
  resetDropCounts(): void {
    this.dropCount = {
      unknownEvent: 0,
      unknownPropKey: 0,
      enumOutOfRange: 0,
      otherProps: 0,
      http4xx: 0,
      httpError: 0
    }
  }

  /**
   * 记一条通道回执。**4xx 与其它失败分开计数**：4xx 说明请求本身有问题（事件名/payload/
   * 鉴权），重发不会有不同结果，故记 `http_4xx` 且 `isRetryableStatus` 返回 false；
   * 5xx / 网络不可达记 `http_error`，可重发。
   *
   * 吞掉一切异常语义：本方法不抛、不返回、不触碰 UI。2xx 直接返回（成功不计丢弃）。
   */
  noteHttpStatus(statusCode: number): void {
    if (statusCode >= 200 && statusCode < 300) {
      return
    }
    if (statusCode >= 400 && statusCode < 500) {
      this.recordDrop(TELEMETRY_DROP_HTTP_4XX)
      return
    }
    this.recordDrop(TELEMETRY_DROP_HTTP_ERROR)
  }

  /**
   * 该状态码是否值得重发。
   *
   * 4xx = false（重发不会有不同结果）；0 = 本地网络错误，可重发；其余（5xx / 未知）= true。
   */
  isRetryableStatus(statusCode: number): boolean {
    if (statusCode >= 400 && statusCode < 500) {
      return false
    }
    return true
  }

  /**
   * 组装一条上报体（PostgREST 单条对象，字段名见迁移头注）。
   *
   * **无 props 的事件必须整条省略 `props` 字段**，不能发 `[]`：
   * 服务端触发器按 `jsonb_typeof(new.props)` 校验，`[]` 的类型是 `array` 而不是 `object`，
   * 整行会被 `telemetry_reject('props_not_object')` 拒掉——而客户端 `isAllowed()` 只判
   * 「声明不带 props 时不许传 props」，`[]` 在本地是**放行**的，本地看起来一切正常。
   * 两端同口径（安卓 `buildPayload`），由 `TelemetryService.test.ets` 锁住。
   *
   * 身份字段（install_id / platform / app_version）由调用方给：本层是纯函数，
   * 不读设备、不读设置，才能被单测逐字断言。
   */
  buildPayload(
    eventName: string,
    props: TelemetryProp[],
    occurredAt: number,
    installId: string,
    platform: string,
    appVersion: string
  ): string {
    let body: string = '{"event_name":' + JSON.stringify(eventName) +
      ',"occurred_at":' + JSON.stringify(new Date(occurredAt).toISOString()) +
      ',"install_id":' + JSON.stringify(installId) +
      ',"platform":' + JSON.stringify(platform) +
      ',"app_version":' + JSON.stringify(appVersion)
    if (props.length > 0) {
      const parts: string[] = []
      for (let index = 0; index < props.length; index++) {
        const prop: TelemetryProp = props[index]
        // 数值型必须发**真数字**（不带引号）：服务端按 jsonb_typeof 校验，`"5"` 是 string，整行被拒。
        const encoded: string = prop.valueNumber === undefined
          ? JSON.stringify(prop.value)
          : prop.valueNumber.toString()
        parts.push(JSON.stringify(prop.key) + ':' + encoded)
      }
      body += ',"props":{' + parts.join(',') + '}'
    }
    return body + '}'
  }

  /**
   * 按 catalog 分类一条事件：'' = 合规；否则返回 `TELEMETRY_DROP_*` 里的一个 reason。
   *
   * 判定顺序即优先级：事件名 → 「事件声明不带 props」→ 逐条 prop 的键 → 逐条 prop 的值。
   * 顺序会决定一处错误被记成哪一类，故写死在这里（而不是散在调用点）。
   */
  private classify(eventName: string, props: TelemetryProp[]): string {
    let spec: TelemetryEventSpec | undefined = undefined
    for (let index = 0; index < TELEMETRY_EVENT_SPECS.length; index++) {
      if (TELEMETRY_EVENT_SPECS[index].name === eventName) {
        spec = TELEMETRY_EVENT_SPECS[index]
        break
      }
    }
    if (spec === undefined) {
      return TELEMETRY_DROP_UNKNOWN_EVENT
    }
    const allowedProps: TelemetryPropSpec[] = spec.props
    // 事件声明不带 props 时传了 props：不是「键未知」，是形状不对（常见于复制了别的调用点）。
    if (props.length > 0 && allowedProps.length === 0) {
      return TELEMETRY_DROP_OTHER_PROPS
    }
    for (let index = 0; index < props.length; index++) {
      const prop: TelemetryProp = props[index]
      let allowed: TelemetryPropSpec | undefined = undefined
      for (let allowedIndex = 0; allowedIndex < allowedProps.length; allowedIndex++) {
        if (allowedProps[allowedIndex].key === prop.key) {
          allowed = allowedProps[allowedIndex]
          break
        }
      }
      if (allowed === undefined) {
        return TELEMETRY_DROP_UNKNOWN_PROP
      }
      const values: string[] = allowed.values
      if (values.length === 0) {
        // 数值型键（如 exercise_count）：必须走 valueNumber 且在服务端区间内是整数。
        // 发字符串会被服务端按 `jsonb_typeof <> 'number'` 拒掉，所以本地先判成其他 props 问题。
        if (prop.valueNumber === undefined) {
          return TELEMETRY_DROP_OTHER_PROPS
        }
        if (!this.isAcceptableNumber(prop.valueNumber)) {
          return TELEMETRY_DROP_OTHER_PROPS
        }
        continue
      }
      // 枚举型键：不许改走数值通道（那会变成 number，服务端按枚举比对必然失败）。
      if (prop.valueNumber !== undefined) {
        return TELEMETRY_DROP_OTHER_PROPS
      }
      if (values.indexOf(prop.value) < 0) {
        return TELEMETRY_DROP_ENUM_RANGE
      }
    }
    return ''
  }

  /**
   * 数值型 prop 的本地形状检查：整数、非负、有限。
   *
   * **不在这里复刻服务端的区间白名单**（`exercise_count` 1..500 的定义在迁移 SQL 与
   * `contracts/telemetry-events.json` 里，是唯一真源）：本层只挡「类型/形状明显不合规」，
   * 越界值由服务端拒掉并回 4xx（将来按 `http_4xx` 计数）。多写一份区间就会多一个漂移点。
   */
  private isAcceptableNumber(value: number): boolean {
    if (!Number.isFinite(value)) {
      return false
    }
    if (value < 0) {
      return false
    }
    return Math.floor(value) === value
  }

  private appendCount(parts: string[], reason: string, count: number): void {
    if (count <= 0) {
      return
    }
    parts.push(reason + '=' + count.toString())
  }
}

/** 构造一条**枚举型** prop（调用点少写一层对象字面量，避免 ArkTS 的非字面量推断问题）。 */
export function telemetryProp(key: string, value: string): TelemetryProp {
  const prop: TelemetryProp = { key: key, value: value }
  return prop
}

/** 构造一条**数值型** prop（真数字，如 `exercise_count`）。 */
export function telemetryNumberProp(key: string, value: number): TelemetryProp {
  const prop: TelemetryProp = { key: key, value: '', valueNumber: value }
  return prop
}

export default new TelemetryService()
