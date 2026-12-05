/**
 * TelemetryService —— 埋点上报层（鸿蒙侧）。**默认关闭，端点未就绪时不发任何字节**。
 *
 * 与 `TelemetryEventCatalog.ets` 的分工：catalog 是「允许上报什么」的唯一清单（纯常量，
 * 由 `tools/check-parity.mjs` 第 6 项三方校验），本文件只负责「怎么送出去」。
 * 因此这里**不声明任何事件名**——调用点直接写事件名字面量，由 `isAllowed()` 按 catalog
 * 校验；拼错、多传键、传了白名单外的枚举值，都会在上报前被丢弃（并留一条 console.warn）。
 *
 * 为什么现在不接网络：
 *  - 服务端 `telemetry_config.enabled` 默认 false（隐私政策未终审），此时写入会被触发器丢弃；
 *  - 客户端开关同口径默认关，且 HTTP 端点尚未交付。
 * 故 `sink` 默认 undefined = 关闭。交付端点后只需在任何启动位置调一次
 * `TelemetryService.useSink(new HttpTelemetrySink(...))`，调用点一行都不用改。
 *
 * 隐私红线（与 catalog 同一份）：props 只允许清单里的键与值；不得携带 userId / phone /
 * email / nickname / 身高体重 / planId / sessionId / 组次重量 / 任何系统设备标识 / 自由文本。
 */
import { TELEMETRY_EVENT_SPECS, TelemetryEventSpec, TelemetryPropSpec } from '../services/TelemetryEventCatalog'

/** 单个上报属性（catalog 的 props 白名单逐条校验后才会进 sink）。 */
export interface TelemetryProp {
  key: string
  value: string
}

/** 上报通道。端点交付后实现本接口并注入即可，调用点不变。 */
export interface TelemetrySink {
  send(eventName: string, props: TelemetryProp[], occurredAt: number): void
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

  /** 当前是否会上报（UI/单测可读，便于断言「默认关闭」这条不变量）。 */
  isEnabled(): boolean {
    return this.sink !== undefined
  }

  /** 注入通道；传 undefined 即关闭。 */
  useSink(sink: TelemetrySink | undefined): void {
    this.sink = sink
    this.reportedOnce = []
  }

  /**
   * 上报一个事件。关闭状态、事件名不在清单、props 越界时静默丢弃。
   *
   * 不发异常：埋点是旁路，任何校验失败都不该影响用户正在做的事。
   */
  report(eventName: string, props: TelemetryProp[]): void {
    if (this.sink === undefined) {
      return
    }
    if (!this.isAllowed(eventName, props)) {
      console.warn('[telemetry] dropped event outside catalog: ' + eventName)
      return
    }
    this.sink.send(eventName, props, Date.now())
  }

  /** 同一进程内最多上报一次（用于「卡片露出一次」这类语义）。 */
  reportOnce(eventName: string, props: TelemetryProp[]): void {
    if (this.reportedOnce.indexOf(eventName) >= 0) {
      return
    }
    this.reportedOnce.push(eventName)
    this.report(eventName, props)
  }

  /**
   * 按 catalog 校验：事件名必须存在；事件声明不带 props 时一条都不许传；
   * 每个键必须在声明里、值必须落在枚举内（`values` 为空表示按数值形状校验，本层不拦）。
   */
  private isAllowed(eventName: string, props: TelemetryProp[]): boolean {
    let spec: TelemetryEventSpec | undefined = undefined
    for (let index = 0; index < TELEMETRY_EVENT_SPECS.length; index++) {
      if (TELEMETRY_EVENT_SPECS[index].name === eventName) {
        spec = TELEMETRY_EVENT_SPECS[index]
        break
      }
    }
    if (spec === undefined) {
      return false
    }
    const allowedProps: TelemetryPropSpec[] = spec.props
    if (props.length > 0 && allowedProps.length === 0) {
      return false
    }
    for (let index = 0; index < props.length; index++) {
      const prop: TelemetryProp = props[index]
      let matched: boolean = false
      for (let allowedIndex = 0; allowedIndex < allowedProps.length; allowedIndex++) {
        if (allowedProps[allowedIndex].key !== prop.key) {
          continue
        }
        const values: string[] = allowedProps[allowedIndex].values
        if (values.length === 0 || values.indexOf(prop.value) >= 0) {
          matched = true
        }
        break
      }
      if (!matched) {
        return false
      }
    }
    return true
  }
}

/** 构造一条 prop（调用点少写一层对象字面量，避免 ArkTS 的非字面量推断问题）。 */
export function telemetryProp(key: string, value: string): TelemetryProp {
  const prop: TelemetryProp = { key: key, value: value }
  return prop
}

export default new TelemetryService()
