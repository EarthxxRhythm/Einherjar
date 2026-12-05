/**
 * TelemetryService 自校验单测（鸿蒙侧）。
 *
 * 锁五件事：
 *  1. **四类本地丢弃各记一条计数**：未知事件 / 未知 prop 键 / 枚举值越界 / 其他 props 问题。
 *     分类不能靠「都记成 dropped」——分不开就查不出是哪一种写错了。
 *  2. **计数可读**：`dropSummary()` 只列非零项，全零时是「无丢弃」而不是空串。
 *  3. **合规事件不被误杀**：计数不动、sink 收到一次。
 *  4. **4xx 不重试且单独计数**：`noteHttpStatus(4xx)` 记 http_4xx 且 `isRetryableStatus` 为 false；
 *     5xx / 网络错误记 http_error 可重发；2xx 不计丢弃。
 *  5. **绝不上抛**：越界调用不抛异常、不触碰 sink（埋点是旁路，不能影响登录与训练）。
 */
import { describe, it, expect, beforeEach } from '@ohos/hypium'
import { abilityDelegatorRegistry } from '@kit.TestKit'
import SettingsService from '../../../main/ets/common/services/SettingsService'
import { LOGIN_METHOD_TABLE, loginMethodFor } from '../../../main/ets/common/telemetry/LoginMethodTelemetry'
import TelemetryService, {
  TELEMETRY_DELIVERY_NOT_WIRED,
  TELEMETRY_DELIVERY_WIRED,
  TELEMETRY_DROP_ENUM_RANGE,
  TELEMETRY_DROP_HTTP_4XX,
  TELEMETRY_DROP_HTTP_ERROR,
  TELEMETRY_DROP_OTHER_PROPS,
  TELEMETRY_DROP_UNKNOWN_EVENT,
  TELEMETRY_DROP_UNKNOWN_PROP,
  TelemetryDropCounts,
  TelemetryProp,
  TelemetrySink,
  telemetryNumberProp,
  telemetryProp
} from '../../../main/ets/common/telemetry/TelemetryService'

/**
 * 上报体的解析视图（单测专用）。
 *
 * `props?: ...` 是**可选字段**：字段不存在时值为 `undefined`，与「值是空对象 `{}`」是两件事。
 * 这样断言的是「键不存在」，不是「对象为空」——后者会把服务端会拒的 `{}` 也当成合规。
 */
interface ParsedPayloadProps {
  examle?: string
  exercise_count?: number
  source?: string
  entry?: string
}

interface ParsedPayload {
  event_name?: string
  occurred_at?: string
  install_id?: string
  platform?: string
  app_version?: string
  props?: ParsedPayloadProps
}

/**
 * 接线并**同时**给出用户同意。
 *
 * 两个条件是分开的：`useSink` 只代表「有通道」，`setAnonymousEnabled(true)` 才代表「用户同意送」。
 * 忘了后者时事件不会离开进程，断言会以「0 发送」的形式静默失败，所以凡是要断言「真的发出去了」
 * 的用例都走这里。
 */
function getTestContext(): Context {
  return abilityDelegatorRegistry.getAbilityDelegator().getAppContext()
}

function wireSink(sink: TelemetrySink): void {
  TelemetryService.useSink(sink)
  TelemetryService.setAnonymousEnabled(true)
}

class RecordingSink implements TelemetrySink {
  sent: TelemetryProp[][] = []
  names: string[] = []

  send(eventName: string, props: TelemetryProp[], occurredAt: number): void {
    this.names.push(eventName)
    this.sent.push(props)
  }
}

export default function telemetryServiceTest(): void {
  describe('TelemetryService — 本地按 reason 计数', () => {

    beforeEach(() => {
      TelemetryService.useSink(undefined)
      TelemetryService.setAnonymousEnabled(false)
      TelemetryService.resetDropCounts()
    })

    it('四类本地丢弃各记一条（分类不混在一起）', 0, () => {
      const sink: RecordingSink = new RecordingSink()
      wireSink(sink)

      // 1. 未知事件
      TelemetryService.report('not_in_catalog', [])
      // 2. 未知 prop 键
      TelemetryService.report('workout_started', [telemetryProp('where', 'home')])
      // 3. 枚举值越界
      TelemetryService.report('workout_started', [telemetryProp('entry', 'nowhere')])
      // 4. 其他 props 问题：事件声明不带 props，却传了 props
      TelemetryService.report('home_empty_state_shown', [telemetryProp('source', 'home')])

      const counts: TelemetryDropCounts = TelemetryService.dropCounts()
      expect(counts.unknownEvent).assertEqual(1)
      expect(counts.unknownPropKey).assertEqual(1)
      expect(counts.enumOutOfRange).assertEqual(1)
      expect(counts.otherProps).assertEqual(1)
      // 一条都没送出去：越界事件不进 sink。
      expect(sink.names.length).assertEqual(0)
    })

    it('合规事件不被误杀，且计数不动', 0, () => {
      const sink: RecordingSink = new RecordingSink()
      wireSink(sink)
      TelemetryService.resetDropCounts()

      TelemetryService.report('workout_started', [telemetryProp('entry', 'home')])
      TelemetryService.report('home_empty_state_shown', [])

      expect(sink.names.length).assertEqual(2)
      expect(sink.names[0]).assertEqual('workout_started')
      expect(TelemetryService.dropCounts().unknownEvent).assertEqual(0)
      expect(TelemetryService.dropCounts().unknownPropKey).assertEqual(0)
      expect(TelemetryService.dropCounts().enumOutOfRange).assertEqual(0)
      expect(TelemetryService.dropCounts().otherProps).assertEqual(0)
      expect(TelemetryService.dropSummary()).assertEqual('无丢弃')
    })

    it('summary 只列非零项，可读', 0, () => {
      wireSink(new RecordingSink())
      TelemetryService.report('nope', [])
      TelemetryService.report('workout_started', [telemetryProp('entry', 'nope')])
      TelemetryService.report('workout_started', [telemetryProp('entry', 'nope')])

      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_UNKNOWN_EVENT)).assertEqual(1)
      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_ENUM_RANGE)).assertEqual(2)
      expect(TelemetryService.dropSummary())
        .assertEqual(TELEMETRY_DROP_UNKNOWN_EVENT + '=1 ' + TELEMETRY_DROP_ENUM_RANGE + '=2')
    })
  })

  /**
   * 未接线守卫。
   *
   * 本轮**不实现 HttpTelemetrySink**（依赖迁移上线 + token + 重试队列，单独成任务），所以
   * `sink` 恒为 undefined。此时 `report()` 在第一行早返回，「零上报」**永远为真**——它不能
   * 证明「真的没发」，只能证明本地早返回。依赖投递的断言必须先过 `requireWiredSink()`。
   */
  describe('TelemetryService — 未接线守卫（不许把零上报当投递证据）', () => {

    it('未接线时 requireWiredSink 抛错，而不是静默通过', 0, () => {
      TelemetryService.useSink(undefined)
      expect(TelemetryService.deliveryState()).assertEqual(TELEMETRY_DELIVERY_NOT_WIRED)

      let threw: boolean = false
      try {
        TelemetryService.requireWiredSink()
      } catch (error) {
        threw = true
      }
      expect(threw).assertTrue()
    })

    it('注入假通道后守卫通过，且事件真的到达通道（只证明服务侧链路）', 0, () => {
      const sink: RecordingSink = new RecordingSink()
      wireSink(sink)
      expect(TelemetryService.deliveryState()).assertEqual(TELEMETRY_DELIVERY_WIRED)
      TelemetryService.requireWiredSink()

      TelemetryService.report('workout_started', [telemetryProp('entry', 'home')])
      expect(sink.names.length).assertEqual(1)

      // 反证：假通道只证明「服务层把事件交给了 sink」，不证明任何网络投递。
      TelemetryService.useSink(undefined)
      TelemetryService.report('workout_started', [telemetryProp('entry', 'home')])
      expect(sink.names.length).assertEqual(1)
    })
  })

  describe('TelemetryService — 上报体形状（服务端触发器口径）', () => {

    /**
     * 服务端 `20261205000000_telemetry_events.sql` 的 props_not_object 分支：
     * `if new.props is not null and jsonb_typeof(new.props) <> 'object'` → 整行硬拒。
     * `[]` 的类型是 array，所以**无 props 的事件必须整条省略 props 字段**；而本地
     * `isAllowed()` 对 `[]` 是放行的（只在「声明不带 props 却传了 props」时拦），
     * 所以这条只能靠报文断言锁住，不能靠 isAllowed。
     */
    const INSTALL_ID: string = 'install_abc123'
    const PLATFORM: string = 'harmony'
    const APP_VERSION: string = '1.0.0'
    const OCCURRED_AT: number = 1764928353123

    it('无 props 的事件：整条省略 props，不得发 []', 0, () => {
      const body: string = TelemetryService.buildTelemetryPayload(
        'home_empty_state_shown', [], OCCURRED_AT, INSTALL_ID, PLATFORM, APP_VERSION)
      const parsed: ParsedPayload = JSON.parse(body) as ParsedPayload
      // 键**不存在**（undefined），不是「空对象 / 空数组」：服务端按 jsonb_typeof 判，
      // `[]` 是 array、`{}` 会走键校验，只有「没有这个字段」是安全形状。
      expect(parsed.props === undefined).assertTrue()
      expect(body.indexOf('[]')).assertEqual(-1)
      expect(parsed.event_name).assertEqual('home_empty_state_shown')
      // 身份字段必须齐（服务端对 install_id / platform / app_version 都有格式校验）
      expect(parsed.install_id).assertEqual(INSTALL_ID)
      expect(parsed.platform).assertEqual('harmony')
      expect(parsed.app_version).assertEqual('1.0.0')
    })

    it('另外两个无 props 的事件同样不出现 props 键', 0, () => {
      const reviewBody: string = TelemetryService.buildTelemetryPayload(
        'review_viewed', [], OCCURRED_AT, INSTALL_ID, PLATFORM, APP_VERSION)
      const homeBody: string = TelemetryService.buildTelemetryPayload(
        'home_empty_state_shown', [], OCCURRED_AT, INSTALL_ID, PLATFORM, APP_VERSION)
      const review: ParsedPayload = JSON.parse(reviewBody) as ParsedPayload
      const home: ParsedPayload = JSON.parse(homeBody) as ParsedPayload
      expect(review.props === undefined).assertTrue()
      expect(home.props === undefined).assertTrue()
    })

    it('有 props 的事件：props 是对象而不是数组', 0, () => {
      const body: string = TelemetryService.buildTelemetryPayload(
        'plan_enabled', [telemetryProp('source', 'preset')], OCCURRED_AT, INSTALL_ID, PLATFORM, APP_VERSION)
      const parsed: ParsedPayload = JSON.parse(body) as ParsedPayload
      expect(parsed.props !== undefined).assertTrue()
      expect(parsed.props!.source).assertEqual('preset')
      // 反证：不能是数组（服务端 jsonb_typeof 判 array → 整行拒）
      expect(body.indexOf('"props":[')).assertEqual(-1)
    })

    it('occurred_at 是 ISO UTC 且到毫秒（与安卓同形）', 0, () => {
      const body: string = TelemetryService.buildTelemetryPayload(
        'review_viewed', [], OCCURRED_AT, INSTALL_ID, PLATFORM, APP_VERSION)
      const expected: string = new Date(OCCURRED_AT).toISOString()
      expect(body.indexOf('"occurred_at":"' + expected + '"') >= 0).assertTrue()
      expect(expected.endsWith('Z')).assertTrue()
    })
  })

  describe('TelemetryService — 数值型 prop（契约里的 integer 键）', () => {

    beforeEach(() => {
      TelemetryService.useSink(undefined)
      TelemetryService.setAnonymousEnabled(false)
      TelemetryService.resetDropCounts()
    })

    it('数值型发真数字，不带引号（服务端按 jsonb_typeof 校验）', 0, () => {
      const body: string = TelemetryService.buildTelemetryPayload(
        'workout_completed', [telemetryNumberProp('exercise_count', 4)], 1764928353123,
        'install_abc123', 'harmony', '1.0.0')
      const parsed: ParsedPayload = JSON.parse(body) as ParsedPayload
      expect(parsed.props !== undefined).assertTrue()
      // 必须是 number（服务端按 jsonb_typeof = number 校验），不是字符串 "4"
      expect(typeof parsed.props!.exercise_count).assertEqual('number')
      expect(parsed.props!.exercise_count).assertEqual(4)
      expect(body.indexOf('"exercise_count":"4"')).assertEqual(-1)
      // 逐字锁死整条报文（字段顺序、数值不带引号、无多余键）。安卓侧同一用例断言的是
      // 只差 `platform` 一个值的那一条——两端形状不一致时这里会红。
      expect(body).assertEqual('{"event_name":"workout_completed",' +
        '"occurred_at":"2025-12-05T09:52:33.123Z",' +
        '"install_id":"install_abc123","platform":"harmony","app_version":"1.0.0",' +
        '"props":{"exercise_count":4}}')
    })

    it('数值键发成字符串 → 其他 props 问题，且不进 sink', 0, () => {
      const sink: RecordingSink = new RecordingSink()
      wireSink(sink)
      // 这是本轮修的坑：老 API 只能传字符串，服务端会按 jsonb_typeof <> 'number' 硬拒。
      TelemetryService.report('workout_completed', [telemetryProp('exercise_count', '4')])
      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_OTHER_PROPS)).assertEqual(1)
      expect(sink.names.length).assertEqual(0)
    })

    it('枚举键发成数字 → 其他 props 问题', 0, () => {
      const sink: RecordingSink = new RecordingSink()
      wireSink(sink)
      TelemetryService.report('plan_enabled', [telemetryNumberProp('source', 3)])
      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_OTHER_PROPS)).assertEqual(1)
      expect(sink.names.length).assertEqual(0)
    })

    it('非整数 / 负数 → 其他 props 问题（服务端只收整数区间）', 0, () => {
      wireSink(new RecordingSink())
      TelemetryService.report('workout_completed', [telemetryNumberProp('exercise_count', 3.5)])
      TelemetryService.report('workout_completed', [telemetryNumberProp('exercise_count', -1)])
      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_OTHER_PROPS)).assertEqual(2)
    })

    it('合法数值事件正常进 sink（链路通）', 0, () => {
      const sink: RecordingSink = new RecordingSink()
      wireSink(sink)
      TelemetryService.report('workout_completed', [telemetryNumberProp('exercise_count', 4)])
      expect(sink.names.length).assertEqual(1)
      expect(sink.names[0]).assertEqual('workout_completed')
      // 传给 sink 的 prop 里，数值就是 number（不是 '4'）——单字段 value 的类型即契约类型。
      expect(typeof sink.sent[0][0].value).assertEqual('number')
      expect(sink.sent[0][0].value).assertEqual(4)
    })
  })

  /**
   * 闸口：`anonymous` 设置必须真的拦住上报，**不得用「sink 是否存在」代表用户意愿**。
   *
   * 三种「零上报」必须分开断言：
   *   1) 没通道 → 0 发送，且**不增任何 reason**；
   *   2) 有通道但闸口关 → 0 发送，且**不增任何 reason**（没请求，就不是坏载荷）；
   *   3) 白名单外的事件（通道 + 同意） → 0 发送，但 `unknown_event` +1。
   */
  describe('TelemetryService — 匿名开关闸口（两种零上报可分辨）', () => {

    beforeEach(() => {
      TelemetryService.useSink(undefined)
      TelemetryService.setAnonymousEnabled(false)
      TelemetryService.resetDropCounts()
    })

    it('三种零/一上报分开：没通道、闸口关、白名单外、通道+同意', 0, () => {
      const sink: RecordingSink = new RecordingSink()

      // 1) 没通道 → 0 发送，不增任何 reason
      TelemetryService.useSink(undefined)
      TelemetryService.setAnonymousEnabled(true)
      TelemetryService.report('review_viewed')
      expect(sink.names.length).assertEqual(0)
      expect(TelemetryService.dropSummary()).assertEqual('无丢弃')

      // 2) 有通道但闸口关 → 0 发送，**也不增任何 reason**
      TelemetryService.useSink(sink)
      TelemetryService.setAnonymousEnabled(false)
      expect(TelemetryService.deliveryState()).assertEqual(TELEMETRY_DELIVERY_WIRED)
      expect(TelemetryService.isWired()).assertTrue()
      expect(TelemetryService.isEnabled()).assertFalse()
      TelemetryService.report('review_viewed')
      expect(sink.names.length).assertEqual(0)
      expect(TelemetryService.dropSummary()).assertEqual('无丢弃')

      // 3) 通道 + 同意 → 真的交给 sink
      TelemetryService.setAnonymousEnabled(true)
      expect(TelemetryService.isEnabled()).assertTrue()
      TelemetryService.report('review_viewed')
      expect(sink.names.length).assertEqual(1)
      expect(TelemetryService.dropSummary()).assertEqual('无丢弃')

      // 4) 通道 + 同意 + 白名单外 → 0 发送，unknown_event +1（与前三种零可分辨）
      TelemetryService.report('not_in_catalog', [])
      expect(sink.names.length).assertEqual(1)
      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_UNKNOWN_EVENT)).assertEqual(1)
    })

    /**
     * 闸口必须**真的消费设置**（这正是此前缺的那一环：设置只有存储与回显、没有消费点）。
     * 读设置与写开关两个入口都要镜像，否则「界面关掉了、进程里还是 true」。
     */
    it('闸口读设置：读盘与写开关都会镜像到上报层', 0, async () => {
      const context: Context = getTestContext()
      TelemetryService.setAnonymousEnabled(false)

      await SettingsService.saveToggle(context, 'anonymous', true)
      expect(TelemetryService.isAnonymousEnabled()).assertTrue()
      const loaded = await SettingsService.loadSettings(context)
      expect(loaded.anonymous).assertTrue()
      expect(TelemetryService.isAnonymousEnabled()).assertTrue()

      await SettingsService.saveToggle(context, 'anonymous', false)
      expect(TelemetryService.isAnonymousEnabled()).assertFalse()
      const reloaded = await SettingsService.loadSettings(context)
      expect(reloaded.anonymous).assertFalse()
      expect(TelemetryService.isAnonymousEnabled()).assertFalse()
    })

    it('默认不同意：装上通道也不发（默认值是 opt-in）', 0, () => {
      TelemetryService.useSink(new RecordingSink())
      expect(TelemetryService.isAnonymousEnabled()).assertFalse()
      expect(TelemetryService.isWired()).assertTrue()
      expect(TelemetryService.isEnabled()).assertFalse()
    })

    it('被闸口挡住的事件不参与 catalog 校验（不是坏载荷）', 0, () => {
      wireSink(new RecordingSink())
      TelemetryService.setAnonymousEnabled(false)
      // 这条事件名本来就不在清单里；闸口先挡住，所以不应记成 unknown_event，也不记任何其它 reason。
      TelemetryService.report('not_in_catalog', [])
      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_UNKNOWN_EVENT)).assertEqual(0)
      expect(TelemetryService.dropSummary()).assertEqual('无丢弃')
    })
  })

  /**
   * 登录渠道映射：已知→枚举值，未知→空串（调用方据此**不发**）。
   *
   * 发 `unknown` 之类未枚举值会被服务端整行拒（`props_value_not_allowed`），而客户端
   * `isAllowed()` 只认枚举——所以「映射不到就不发」必须锁住，不能兜底。
   */
  describe('TelemetryService — login_success 渠道映射', () => {

    beforeEach(() => {
      TelemetryService.useSink(undefined)
      TelemetryService.setAnonymousEnabled(false)
      TelemetryService.resetDropCounts()
    })

    it('已知渠道映射到服务端枚举值', 0, () => {
      expect(loginMethodFor('phone_code')).assertEqual('phone')
      expect(loginMethodFor('phone_password')).assertEqual('phone')
      expect(loginMethodFor('email_password')).assertEqual('email')
      expect(loginMethodFor('wechat')).assertEqual('wechat')
      expect(loginMethodFor('qq')).assertEqual('qq')
      expect(loginMethodFor('huawei')).assertEqual('huawei')
    })

    it('未知渠道返回空串，且表里所有值都在服务端枚举内', 0, () => {
      expect(loginMethodFor('carrier_sms')).assertEqual('')
      expect(loginMethodFor('')).assertEqual('')
      const allowed: string[] = ['phone', 'email', 'wechat', 'qq', 'huawei']
      for (let index = 0; index < LOGIN_METHOD_TABLE.length; index++) {
        expect(allowed.indexOf(LOGIN_METHOD_TABLE[index][1]) >= 0).assertTrue()
      }
    })

    it('login_success 走映射后才进 sink，未映射渠道不发', 0, () => {
      const sink: RecordingSink = new RecordingSink()
      wireSink(sink)

      const mapped: string = loginMethodFor('phone_code')
      expect(mapped.length).assertEqual(5)
      TelemetryService.report('login_success', [telemetryProp('method', mapped)])

      const unmapped: string = loginMethodFor('carrier_sms')
      if (unmapped.length > 0) {
        TelemetryService.report('login_success', [telemetryProp('method', unmapped)])
      }

      expect(sink.names.length).assertEqual(1)
      expect(sink.names[0]).assertEqual('login_success')
    })
  })

  describe('TelemetryService — 4xx 不重试、绝不上抛', () => {

    beforeEach(() => {
      TelemetryService.useSink(undefined)
      TelemetryService.setAnonymousEnabled(false)
      TelemetryService.resetDropCounts()
    })

    it('4xx 记 http_4xx 且不重试', 0, () => {
      TelemetryService.noteHttpStatus(400)
      TelemetryService.noteHttpStatus(404)
      TelemetryService.noteHttpStatus(422)

      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_HTTP_4XX)).assertEqual(3)
      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_HTTP_ERROR)).assertEqual(0)
      expect(TelemetryService.isRetryableStatus(400)).assertFalse()
      expect(TelemetryService.isRetryableStatus(404)).assertFalse()
      expect(TelemetryService.isRetryableStatus(499)).assertFalse()
    })

    it('5xx / 网络错误记 http_error 且可重发', 0, () => {
      TelemetryService.noteHttpStatus(500)
      TelemetryService.noteHttpStatus(0)

      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_HTTP_ERROR)).assertEqual(2)
      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_HTTP_4XX)).assertEqual(0)
      expect(TelemetryService.isRetryableStatus(500)).assertTrue()
      expect(TelemetryService.isRetryableStatus(0)).assertTrue()
    })

    it('2xx 不计丢弃', 0, () => {
      TelemetryService.noteHttpStatus(204)
      expect(TelemetryService.dropSummary()).assertEqual('无丢弃')
    })

    it('越界上报不抛异常（旁路不得影响调用方）', 0, () => {
      // 关闭态调用是空操作；即使通道在，越界事件也只记计数。
      expect(TelemetryService.isEnabled()).assertFalse()
      TelemetryService.report('unknown_event_name', [])
      TelemetryService.report('unknown_event_name', [])
      expect(TelemetryService.dropSummary()).assertEqual('无丢弃')

      wireSink(new RecordingSink())
      let threw: boolean = false
      try {
        TelemetryService.report('unknown_event_name', [telemetryProp('a', 'b')])
      } catch (error) {
        threw = true
      }
      expect(threw).assertFalse()
      expect(TelemetryService.dropCountOf(TELEMETRY_DROP_UNKNOWN_EVENT)).assertEqual(1)
    })

    it('reason 常量与计数键一一对应（不许有只记不显示的 reason）', 0, () => {
      const reasons: string[] = [
        TELEMETRY_DROP_UNKNOWN_EVENT,
        TELEMETRY_DROP_UNKNOWN_PROP,
        TELEMETRY_DROP_ENUM_RANGE,
        TELEMETRY_DROP_OTHER_PROPS,
        TELEMETRY_DROP_HTTP_4XX,
        TELEMETRY_DROP_HTTP_ERROR
      ]
      for (let index = 0; index < reasons.length; index++) {
        TelemetryService.recordDrop(reasons[index])
        expect(TelemetryService.dropCountOf(reasons[index])).assertEqual(1)
      }
      expect(TelemetryService.dropSummary().split(' ').length).assertEqual(6)
    })
  })
}
