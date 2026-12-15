# MATEYOU-SDK 功能清单

> 事实来源：本清单逐项核对代码（截至 2026-11-23），不是需求愿景。当前版本 **0.4.7** 的新增能力（原生渠道凭证注入、OSA 只读查询 `queryOsaMode()`、`0xEC` 4 字节兼容、连接阶段上报去重）与四端能力边界以 [SDK交付功能说明与调用清单](SDK交付功能说明与调用清单.md) 为准。
>
> - UTS 核心：`uni_modules/v19-ring-sdk/utssdk/`（`interface.uts`、`protocol.uts`、`session.uts`、`driver.uts`、`cloud.uts`、`cloud-history.uts`、`ble.uts` + `app-{android,ios,harmony}/index.uts`）
> - 经典 JS：`uni_modules/v19-ring-sdk/js_sdk/`
> - 原生源码：`native/{android,ios,harmony}/`
> - 服务端 SDK：`server-sdk/index.cjs`
> - 契约冻结基线：`v19app/docs/SDK-App联调契约.md`；自动守护 `npm run check:contract`
>
> 状态口径：**已实现**＝代码存在且有测试/静态核对；**真机待验证**＝代码与协议向量通过但未经设备实测；**不支持**＝当前代码无此能力，禁止业务层臆造。  
> 影响端范围：除非特别标注，均为 Android／iOS／HarmonyOS／经典 uni-app JS 四端一致。

---

## 1. 能力总览

SDK 分四层，边界不可混用：

| 层        | 组成                                               | 职责                                                | 不做什么                 |
| -------- | ------------------------------------------------ | ------------------------------------------------- | -------------------- |
| ① 设备连接层  | `RingSdk`（门面）、`RingDriver`、`RingBle`（各端原生）       | 蓝牙权限/扫描/连接/发现服务/订阅通知/写入/断连/解除系统配对                 | 不做账号登录、不做云端上报        |
| ② 协议会话层  | `RingSession`、`RingHistoryFramer`、`RingCommands` | 命令排队、响应匹配、多包历史收齐与分片重组、超时与 generation 隔离、血糖/绿光采集编排 | 不自动重试、不猜测未知字节含义      |
| ③ 云端上传层  | `RingCloudClient`、`createRingCloud`、Android `RingHistoryUploader` | Token 管理、设备绑定、六类健康数据上报（含 RRI `type=5`）；Android 额外提供历史读取→上传编排 | 不是 BLE 通道，不走 0xAA 指令 |
| ④ 服务端查询层 | `server-sdk` 的 `RingChannelClient`               | 渠道登录、用户 Token、九类算法结果查询（Node.js 18+）               | 不读环境变量、不落盘、不自动重试     |

另有数据转换工具 `sleepBaseFromContinuousHistory()`（把 `0x61/0x35` 连续样本分包转成基础睡眠上传记录，需显式调用、有校验、未真机验证）与 `skinToBodyTemperature()`、`isMeasurementError()` 等纯函数。

---

## 2. 平台与构建支持矩阵

| 端                    | 入口                             | BLE 传输                            | `createRingSdk` | `requestRingPermissions`                    | `removePairing`                                 |
| -------------------- | ------------------------------ | --------------------------------- | --------------- | ------------------------------------------- | ----------------------------------------------- |
| Android（uni-app x）   | `utssdk/app-android/index.uts` | `RingBle.kt` 自研 GATT              | ✅               | ✅ 仅此端导出（12+ 申请 BLUETOOTH_SCAN/CONNECT，旧版定位） | ✅ 反射 `BluetoothDevice.removeBond()`             |
| iOS（uni-app x）       | `utssdk/app-ios/index.uts`     | `RingBle.swift`                   | ✅               | ❌ 宿主自行申请                                    | ⚠️ 幂等空操作（iOS 无系统配对表概念）                          |
| HarmonyOS（uni-app x） | `utssdk/app-harmony/index.uts` | `RingBle.ets`                     | ✅               | ❌ 宿主自行申请                                    | ⚠️ 幂等空操作                                        |
| 经典 uni-app JS        | `utssdk/index.uts`、`js_sdk/`   | `ble.uts` / `ble.js`              | ✅               | ❌                                           | ❌ 调用即抛 `REMOVE_PAIRING_UNSUPPORTED_ON_JS_BUILD` |
| Android 原生           | `native/android/`              | Kotlin `RingSdk` + `RingBle`      | 直连原生类           | 由 App 负责                                    | 见上                                              |
| iOS 原生               | `native/ios/`                  | Swift `RingSdk` + `RingBle`       | 直连原生类           | 由 App 负责                                    | 见上                                              |
| Harmony 原生           | `native/harmony/`              | ArkTS `Index.ets` + `RingBle.ets` | 直连原生类           | 由 App 负责                                    | 见上                                              |

> `removePairing(mac)` 只解除**系统蓝牙配对**，不等于服务端解绑，也不关闭当前连接。标准顺序：服务端 `unbind()` → `disconnect()` → 按需 `removePairing(mac)`。

---

## 3. 设备连接与生命周期 API（`RingSdk` 门面，30 个冻结方法）

| 方法                                         | 说明                          | 关键约束                                     |
| ------------------------------------------ | --------------------------- | ---------------------------------------- |
| `open()`                                   | 初始化本机蓝牙适配器                  | 权限由宿主提前申请；不自动扫描                          |
| `getBluetoothState()`（0.4.3）              | 查询系统蓝牙开关，返回 on/off/unsupported/unknown | 与 `open()` 分离；不触发扫描/连接；SDK-API-2026-016   |
| `requestEnableBluetooth()`（0.4.3）         | 请求开启系统蓝牙                      | Android 弹授权框需前台 Activity；iOS 降级跳设置页；鸿蒙 `access.enableBluetooth()`；SDK-API-2026-016 |
| `onBluetoothStateChange(listener)`（0.4.3） | 订阅蓝牙开关变化，注册后立即回调一次当前状态 | 单监听器覆盖；dispose 自动注销；SDK-API-2026-016  |
| `offBluetoothStateChange()`（0.4.3）        | 取消蓝牙开关监听                      | 幂等；SDK-API-2026-016                            |
| `startScan(durationMs=10000)`              | 开始扫描，通过 `onDevice` 回调设备     | 1000～60000 ms；只控制扫描时长                    |
| `stopScan()`                               | 幂等停止扫描                      | 清定时器，回到 idle                             |
| `connect(deviceId)`                        | 停扫 → 发现服务/特征 → 订阅通知 → ready | 5 种状态可发起；generation 校验拦截迟到回调             |
| `disconnect()`                             | 失效会话 + 断底层连接                | 可再次 `connect`，不销毁实例                      |
| `request(bytes)`                           | 发送命令字节，返回 `RingPacket[]`    | 串行队列≤32；**Promise 完成 ≠ 业务成功，必须查 status** |
| `removePairing(mac)`                       | 解除系统配对                      | MAC 严格格式校验；平台差异见表 2；SDK-API-2026-005     |
| `getFirmwareVersion()`                     | 读取固件版本，返回 `RingFirmwareInfo` | 发 `AA 64 00` 解析第19～22字节；点分串为 SDK 约定，串码不解码；SDK-API-2026-006 |
| `getDeviceInfoStrings()`                   | 直读 GATT DIS 版本串，返回 `RingDeviceInfoStrings` | 读 `0x180A` 的 `0x2A26/27/28`；与 `getFirmwareVersion()` 来源不同，勿混用；需 ready + 平台接线；SDK-API-2026-007 |
| `setConnectionPriority(level)`             | 设置 BLE 连接优先级                 | `RING_PRIORITY_HIGH/BALANCED/LOW_POWER`（0/1/2）；Android 有效，iOS/Harmony/JS 幂等；SDK-API-2026-007 |
| `getRealtimeSnapshot()`                    | 同步取最新实时帧                    | 不发命令；未收到或已断连返回 null                      |
| `onOsaRealtimeData`（0.3.12，Android AAR）   | OSA 实时数据约 1 秒一次的专用回调          | `RingOsaRealtimeSample`；首帧立即、本机时刻节流、dispose 释放；与 onPacket 并行  |
| `startOsaRealtime(durationMs=36000000)`    | 开启 OSA 持续监测                  | `AA EE 00` + `AA 85 01`；默认 10 小时到点自动关      |
| `stopOsaRealtime()`                        | 主动关闭 OSA 持续监测               | 结束原因 `manual`；断连时为 `disconnected`           |
| `isOsaRealtimeActive` / `osaRealtimeRemainingMs` | OSA 会话状态与剩余毫秒只读属性     | 反映 SDK 会话，不代表设备模式位                        |
| `collectBloodGlucose(timeoutMs=300000)`    | 连续采集 180 条血糖原始特征            | 见 §5；采集期拒绝其他 request                     |
| `stopBloodGlucoseCollect()`                | 取消采集并强制断连                   | 需重连后再用                                   |
| `startGreenLight(hz)` / `stopGreenLight()` | 进入/退出绿光原始流                  | 仅 25/50/100 Hz；停止后必须断连重连                 |
| `reportLog(scope, message)`                | 兼容日志出口（INFO 级）              | 通过 `onLog` 回调；不影响协议流程                     |
| `setLogSink(sink, minLevel)`（0.4.1）       | 结构化日志订阅                    | `RingLogEntry{timeMs, level, scope, message}`；级别 DEBUG/INFO/WARN/ERROR，可过滤；SDK-API-2026-015 |
| `logEvent(level, scope, message)`（0.4.1）  | 宿主主动写一条日志                  | 与 SDK 内部日志同一时间线；敏感字段脱敏；不进入业务回调       |
| `isReconnecting`（getter）                  | 自动重连编排进行中                  | 退避等待或在途尝试均返回 true；SDK-API-2026-008       |
| `cancelReconnect()`                        | 主动取消自动重连                   | 未在重连时幂等；取消后回落 `disconnected`，不销毁实例；SDK-API-2026-008 |
| `dispose()`                                | 最终释放                        | 释放后实例不可复用                                |

状态机：`idle → scanning → connecting → ready → disconnected`；`onState` 回调字符串值。  
监听：`onDevice`、`onPacket`、`onState`、`onError`。`onPacket` 会收到进度/实时包，**不等于** request 完成回调。  
`isBloodGlucoseCollecting` 为只读属性，供 UI 互斥。

---

## 4. 命令工厂清单（`RingCommands` 共 48 个方法）

纯字节生成：不连蓝牙、不管理连接、不隐式重试。契约冻结 28 个（下表标注 ★），其余为扩展能力。  
原始 `request(bytes)` 可绕过高级工厂的参数校验，`allowFactoryCommands` 只是误操作保护，**不是安全边界**。

### 4.1 测量与状态（★＝契约冻结）

| 能力             | 方法                                                              | 指令                                  |
| -------------- | --------------------------------------------------------------- | ----------------------------------- |
| 时间同步／读取 ★      | `setTime` / `getTime` / `getDeviceTime`                         | `01 01` / `52 01` / `52 00`（秒＋整数时区） |
| 版本／电量／佩戴／呼吸 ★  | `getVersion` / `getBattery` / `getTouch` / `getRespiration`     | `73` / `0D` / `57` / `5C`           |
| 心率／血氧／体温／HRV ★ | `getHeartRate` / `getSpO2` / `getTemperature` / `getHrv`        | `59` / `5A` / `51`或`0F` / `53`      |
| 加速度／当天运动 ★     | `getAcceleration` / `getActivity`                               | `58` / `0E`                         |
| 快检 ★           | `quickCheck`                                                    | `D6`                                |
| 设备信息／测量开关      | `getDeviceInfo` / `getMeasurementModes` / `setMeasurementModes` | `64` / `66` / `67`（须恰好 7 个 0/1）     |
| 手动中止 ★         | `stopMeasurement(type)`                                         | `70`（type 1～7）                      |

### 4.2 历史数据

| 能力             | 方法                                                       | 指令                         |
| -------------- | -------------------------------------------------------- | -------------------------- |
| 历史读取／计数 ★      | `getHistory(type)` / `getHistoryCounts`                  | `61` / `62`                |
| 历史删除           | `deleteHistory(type)`                                    | `62`（删除白名单与读取 type 不同，勿复用） |
| 模式历史／当前模式／清空 ★ | `getModeHistory` / `getCurrentMode` / `clearModeHistory` | `EB` / `EC` / `EA`         |

- 历史类型（十六进制）：`01` 心率、`02` 血氧、`11` 步数、`21` 体温、`25` 距离、`28` 卡路里、`35` 睡眠原始体动＋心率、`36` 电量。
- `getModeHistory()`（`AA EB 00`）即安卓 `OSAHistory.readHistory()` 的字节等价命令；**SDK 内一次请求自动收齐全部分包后一次性返回**，没有“逐批连续读取”API。OSA 字段投影在 App 适配层 `readOsaHistory()`，SDK 不内置医学算法。详见 §9。
- 多包处理：`RingHistoryFramer` 按配置长度拼帧，`RingSession` 等齐 `packetCount`、按序排列、接受内容相同的重复包；缺包超时、数量变化、冲突重复包报错。解析不确定项写入 `RingPacket.warning`，不编造健康数据。
- **Android 0.3.6 起**：`RingHistoryUploader` 可把这些历史帧转换为官方上传记录并调用 `RingCloud` 上报；支持 0x35/0x02/0x21/0x11+0x25+0x28/0xEB，详见 §7.1。

### 4.3 模式与实时

| 能力            | 方法                               | 指令                   |
| ------------- | -------------------------------- | -------------------- |
| OSAHS 模式进／出 ★ | `enterOsahs` / `exitOsahs`       | `EE 00` / `ED 00`    |
| 运动模式进／出 ★     | `enterSport` / `exitSport`       | `EE 09` / `ED 09`    |
| 实时回送启停 ★      | `startRealtime` / `stopRealtime` | `85 01` / `85 02`    |
| 绿光采集启停        | `startGreenLight` / `stopPpg`    | `DD 19/32/64` / `DC` |

### 4.4 PPG 文件

| 能力     | 方法                             | 指令      |
| ------ | ------------------------------ | ------- |
| 列举文件 ★ | `getPpgFiles`                  | `DB 01` |
| 读文件 ★  | `readPpgFile(fileNameBytes)`   | `DB 06` |
| 删文件 ★  | `deletePpgFile(fileNameBytes)` | `DB 07` |

流程：枚举列表 → 逐文件读取 → 业务确认保存 → 按需删除。文本通知以 `this is all` 结束；结束标记不作为文件名返回。列表容量护栏 `ppgFileListLimit`（默认 4096）。

### 4.5 血糖低层命令

| 能力       | 方法                                                                     | 指令                    |
| -------- | ---------------------------------------------------------------------- | --------------------- |
| 启动／数量／取样 | `startBloodGlucose` / `getBloodGlucoseCount` / `getBloodGlucoseSample` | `54` / `AA` / `AA 01` |

通常由 `collectBloodGlucose()` 编排；手动调用需自行管理停止与缓冲。

### 4.6 设备控制与工厂（工厂方法需 `allowFactoryCommands=true`）

| 能力                  | 方法                                                                                            | 指令                                      |
| ------------------- | --------------------------------------------------------------------------------------------- | --------------------------------------- |
| 出厂恢复／飞行模式／解绑 ★      | `factoryReset` / `flightMode` / `unbind`                                                      | `0C` / `6F` / `DE`                      |
| OTA 后运动数据继承 ★       | `inheritActivity(steps, km, kcal)`                                                            | `87`（**不是**固件升级传输）                      |
| 工厂串码／漏光／自检／关机／Flash | `writeSerial` / `lightLeakTest` / `selfTest` / `factoryShutdown` / `writeFlash` / `readFlash` | `68` / `69` / `71` / `72` / `7A` / `7B` |

---

## 5. 高阶采集流程

| 流程         | 入口                                             | 行为                                                                        | 边界                                                                                                     |
| ---------- | ---------------------------------------------- | ------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| 连续血糖采集     | `collectBloodGlucose(timeoutMs)`               | 开启 → 轮询数量 → 按数量取样 → 时间新鲜度+毫秒时间戳去重 → 满目标条数 → 停止；返回 `RingPacket[]` **原始特征** | 目标条数/有效期/轮询间隔取自 `RingConfig`（默认 180 / 20 分钟 / 1000 ms）；设备时间需先校准；超时全流程兜底 1000～300000 ms；**不输出血糖浓度、不上传** |
| 绿光原始流      | `startGreenLight(hz)`                          | 切到 4 字节小端无 AA 头的原始采样模式，经 `onPacket` 持续回传 `kind='greenLight'`              | 仅空闲时启动；禁止用普通 `request` 开 `DD`；停止后主动断连再重连，避免尾流被误判为应答                                                    |
| 实时回送       | `startRealtime()` + `onPacket`，或 `getRealtimeSnapshot()` 同步取值 | 设备持续推 `kind='realtime'` 包；四端门面在分发处缓存最新帧，`getRealtimeSnapshot()` 立即返回（未收到/已断连为 null） | 用于实时展示，不是历史读取；OSA 开启在 App 侧是 `AA EE 00` + `AA 85 01` 组合命令；停止帧保留最后数值并标 `status='stopped'`，按 `receivedAtMs` 判新鲜度 |
| OSA 历史（多包） | `getModeHistory()` → `readOsaHistory()`（App 侧） | 一次请求收齐 `EB` 多包，App 按安卓 `recordOSA` 布局投影、排序、去重、全 255 分段，仅保留 >4 条连续段        | SDK 不含解析算法；真机 0xEB 布局待验证                                                                               |

---

## 6. 配置清单

### 6.1 `RingConfig`（23 个字段，均有默认值）

| 字段                                                                     | 默认                    | 作用／校验范围                                          |
| ---------------------------------------------------------------------- | --------------------- | ------------------------------------------------ |
| `scanServiceUuid`                                                      | `''`                  | 广播过滤 UUID；空则回退通信服务                               |
| `protocolProfile`                                                      | `'v08'`               | `v08` / `longvon`；Longvon 启用体温推算与 AADC00 绿光停止    |
| `serviceUuid` / `writeCharacteristicUuid` / `notifyCharacteristicUuid` | `''`                  | GATT 三 UUID，必须标准格式；扫描 UUID 与 GATT 服务 UUID **不同** |
| `writeType`                                                            | `'write'`             | `write` / `writeNoResponse`                      |
| `temperatureCommand`                                                   | `0x51`                | `0x51` / `0x0F`                                  |
| `timeoutMs`                                                            | 10000                 | 1000～300000 ms                                   |
| `measurementTimeoutMs`                                                 | 75000                 | 30000～300000 ms；测量与 PPG 请求总超时                    |
| `maxWriteBytes`                                                        | 20                    | 3～20 字节                                          |
| `historyLayout` / `historyLengthMode`                                  | `'raw'` / `'payload'` | `raw`/`byte-length`；`payload`/`total`；禁止自动猜测布局   |
| `allowFactoryCommands`                                                 | `false`               | 工厂方法误操作保护                                        |
| `glucoseTargetSamples`                                                 | 180                   | 1～1000（SDK-API-2026-004 配置化）                     |
| `glucoseSampleMaxAgeMs`                                                | 1200000               | 60000～3600000 ms                                 |
| `glucosePollIntervalMs`                                                | 1000                  | 100～10000 ms                                     |
| `ppgFileListLimit`                                                     | 4096                  | 100～100000 条                                     |
| `autoReconnect`                                                        | `true`                | 0.3.11 起默认开启；仅 ready 态被动断连触发，主动断连/超时不重连；需旧行为显式置 `false` |
| `reconnectMaxAttempts`                                                 | 3                     | 0～20；耗尽后上报 `RECONNECT_EXHAUSTED`                  |
| `reconnectBaseDelayMs` / `reconnectMaxDelayMs`                         | 1000 / 30000          | 基数 100～60000 ms，上限 100～300000 ms 且 ≥ 基数；指数退避 ±25% 抖动 |
| `defaultConnectionPriority`                                            | -1                    | -1 不设置；0=HIGH / 1=BALANCED / 2=LOW_POWER，ready 后自动应用并重放 |
| `scanMinRssi`                                                          | -127                  | -127～0 dBm；门面层过滤弱信号扫描结果                         |
| `scanRecoveryEnabled`                                                  | `true`                | 0.3.11 起扫描前先从系统已连接外设找回戒指；iOS 真实支持，Android/Harmony 幂等成功 |

`createLongvonConfig()` 返回独立新对象，填入两端原生源码核实过的四组 UUID 并置 `protocolProfile='longvon'`；不加载账号、不发网络鉴权。

### 6.2 `RingCloudConfig`（上传层）

`apiBaseUrl`（必须 HTTPS，规范化去尾斜杠）、`appName`、`language`、`timeZone`（Java 时区 ID，如 `Asia/Shanghai`）、`appVersion`、`system`、`timeoutMs`（默认 15000，1000～300000）。

### 6.3 服务端查询缓存（可选，SDK-API-2026-002）

`new RingChannelClient(config, fetchImpl, { queryCacheTtlMs, queryCacheMaxEntries })`  
默认 `ttl=0` 关闭缓存；仅缓存只读 `query()` 成功结果，参数隔离、命中拷贝、登录轮换清空、FIFO 上限（默认 64）。

---

## 7. 云端上传 API（`RingCloudClient`，契约冻结 9 个 + 扩展 2 个）

| 方法                                      | 能力                                | 路径                                      |
| --------------------------------------- | --------------------------------- | --------------------------------------- |
| `setUserToken` / `clearUserToken` ★     | Token 注入／清除（清除会递增 authGeneration） | —                                       |
| `authorize(provider)`                   | 由 provider 获取 Token 后设置，过期代次拒绝    | 渠道鉴权                                    |
| `bindDevice(mac)` ★                     | 设备绑定                              | `sdk/devInfo/bindDevByMac`              |
| `unbindDevice(mac)` ★                   | 解除云端设备绑定（三段解绑的云端一环）           | `sdk/devInfo/removeDev`                 |
| `getFirmwareDownloadPath(deviceMac, versionNum)` ★ | 固件升级包路径查询（Header `devMac` / Body 仅 `versionNum`，返回 `RingFirmwarePathReply`） | `sdk/devInfo/firmware-update` |
| `uploadBase(device, records, active)` ★ | 基础数据（type 1～5，同批 type 一致）         | `baseDataRecord/batchInsert`            |
| `uploadSpo2(device, records)` ★         | 血氧                                | `dataSpo2Record/batchInsertNew`         |
| `uploadTemperature(device, records)` ★  | 体温                                | `dataCtmpRecord/batchInsertNew`         |
| `uploadSteps(device, records)` ★        | 步数/距离/卡路里                         | `dataStepsCalorieRecord/batchInsertNew` |
| `uploadOsa(device, batches)`            | OSA 历史（包+明细两层，时间窗校验）              | `lookeeRecord/osaDataInsert`            |

- 全部请求校验 HTTPS、Token 有效期、13 位毫秒 `devTime` 与 MAC，header 名排序后参与去重键。
- **in-flight 去重**：相同 url+header+body 的并发写请求共享同一 Promise；请求结束即清理，不缓存已完成结果（写操作缓存会导致后续真实调用被误判为成功）。
- 六类样本 `devTime` 排序（睡眠 `type=4`、RRI `type=5`、血氧、体温、步数、OSA）；`RingOsaSample.myspo2` 为整数；OSA 按包顺序保留、明细按时间排序。
- 上传数据结构：`RingBaseSample`、`RingSpo2Sample`、`RingTemperatureSample`、`RingStepsSample`、`RingOsaSample`、`RingOsaBatch`、`RingUploadDevice`；响应 `RingCloudReply`，异常 `RingCloudError(httpStatus, businessCode)`。
- `unbindDevice` / `getFirmwareDownloadPath` 为渠道专有路径（官方对外 API 文档未列），仅做无状态 HTTP 封装；固件路径查询返回 `RingFirmwarePathReply { code, msg, data: { firmwareUrl } }`，`firmwareUrl` 为空表示无可用升级包，DFU 升级不在 SDK 内（见 §11）。SDK-API-2026-007。

### 7.1 Android 历史数据同步（0.3.6 起，0.3.10 新增 RRI）

`RingHistoryUploader(sdk, cloud, mac, firmwareVersion, deviceName).sync(kinds, progress, done)` 是 Android AAR 的编排层：用 `RingSdk.request()` 串行读历史，用 `RingCloud` 上传，回调均在主线程；网络动作在工作线程。

| 选择项 | 读取命令 | 上传接口 | 转换口径 |
| --- | --- | --- | --- |
| `SLEEP_BASE` | `0x61 35` | `baseDataRecord/batchInsert` | 4 字节小端样本 → `type=4`、`dataValue` |
| `SPO2` | `0x61 02` | `dataSpo2Record/batchInsertNew` | 每样本 1 字节 → `mySpO2` 字符串 |
| `TEMPERATURE` | `0x61 21` | `dataCtmpRecord/batchInsertNew` | 每样本 1 字节 → `ctmp` 字符串；过滤 255，不做客户端换算 |
| `ACTIVITY` | `0x61 11` + `0x61 25` + `0x61 28` | `dataStepsCalorieRecord/batchInsertNew` | 2 字节小端；距离/卡路里 ÷100，三类长度必须一致 |
| `HEART_RATE` | `0x8A 00` | `baseDataRecord/batchInsert` | 14 字节头 + N×2 字节小端 RRI → `type=5`，**每样本单值一条**，有效 300～2000 ms |
| `OSA` | `0xEB 00` | `lookeeRecord/osaDataInsert` | 4 字节 hr/spo2/sport/reserve；全 255 分段，保留 >4 条有效段 |

约束：历史帧须为 14 字节业务头布局，长度字段为 `b[5]`（`b[5] == frameLen - 14`），`b[11]` 为采样间隔；`0x8A` 同一头布局但载荷为 2 字节小端 RRI，`b[5]` 为载荷字节数；否则明确报 `HISTORY_LAYOUT_UNCONFIRMED`。0.3.9 起单批超过 500 条自动顺序分批，任一批失败立即停止；上传成功后**不自动删除戒指历史**，也不自动重试。`RingCloudException` 透传服务端 `msg`；绑定返回“账号已绑定一个同样类型的设备”时继续上传，由数据接口判定归属，其他绑定失败仍终止。官方 §5.1 示例把多个 RRI 写成逗号分隔，但真机服务端对 `type=5` 只接受单个整数字符串（逗号分隔返回 `code=500 设备信息 不存在!`），故按渠道 App 口径逐样本上报，心率/压力由服务端异步计算。OSA 的 `0xEB` 布局仍属参考 App 口径，真机需最终确认。UTS/iOS/Harmony 已同步 `0x8A` 命令与解析，但不含此编排类。

---

## 8. 服务端查询 SDK（`server-sdk/index.cjs`，Node.js 18+）

导出：`RingChannelClient`、`RingApiError`、`encryptRsa`（RSA 1024 / SPKI / PKCS#1 v1.5，明文 ≤117 字节）。

客户端方法：`getUserToken(encryptedUsername, encryptedPassword)`（密文直传兼容）、`getUserTokenByUsername(username)`（SDK-API-2026-026 单方法，明文用户名 + SDK 内置密码 + 内置 RSA 加密）、`loginChannel(...)`、`query(kind, params)`。

`query()` 九类：

| kind                                                                           | 路径                                                                                                                       | 游标／上限                                                    |
| ------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------- |
| `heartRate` / `temperature` / `spo2` / `steps` / `stress` / `momentum` / `rri` | `hr-data` / `temp-data` / `spo2-data` / `step-data` / `stress-data` / `momentum-one-minute-data` / `rri-ten-minute-data` | 多数列表单次 1000 条，带 `lastVersion` 游标（字符串 + BigInt 比较，避免精度丢失） |
| `sleep`                                                                        | `sleep-data`                                                                                                             | 单次 10 条                                                  |
| `osa`                                                                          | `osa-data`                                                                                                               | 指定用户指定日期全部记录，**无游标、不支持 lastVersion**                     |

> OSA 查询会在读取时重算区间占比/等级/呼吸率，响应可能明显慢于普通列表；这是服务端行为，非 SDK 缓存问题。

---

## 9. 返回值与错误约定

- `RingPacket`：`command`、`sequence`、`kind`、`status`、`raw`、`payload`、`values`（`Map<string, number>`）、`samples`、`warning`、`text`。


- `status`：`success`/`failure` 为已知结果；`received` 仅确认收到（解绑、清空历史等）；`noData`/`measuring` 是进度，禁止当结果。
- 契约冻结隐式键：`percent`（电量）、`chargeState`、`celsius`；增减须提单，`protocol.uts` 必须继续产出。
- 厂商错误态不得伪装成健康值：健康测量 `0`=`noData`、`1`=`notWorn`；`243`～`255` 中除 `249` 外的 12 个状态码为 `failure` + `errorCode` + `errorName`。
- **`249 (F9)` = 功能正常、正在测量**：心率 `59`、血氧 `5A`、呼吸率 `5C`、体温 `51`/`0F`、快检 `D6` 测量期间会连续输出；SDK 统一标为 `measuring`，保留 `values.measurementStatus=249` 供 UI 显示，同时过滤 `bpm`/`percent`/`respirationsPerMinute`/`celsius` 等读数。连续的 249 只走 `onPacket` 进度，不结束 `request`；真实读数到达后才完成。
- 协议无通用包长度、校验和、事务 ID；普通通知要求一通知一完整帧，历史包按配置拼帧；不能按 `AA` 扫描分隔（payload 可含 `AA`）。
- 超时使会话失效，必须断开重连，防止迟到应答配错下一次同命令请求。

---

## 10. 导出符号（四端入口冻结）

38 个通用冻结导出（四端一致）＋ 1 个 Android-only：  
`createRingSdk`、`createRingCloud`、`RingConfig`、`RingSdk`、`RingDevice`、`RingFirmwareInfo`、`RingPacket`、`RingRealtimeSnapshot`、`OsaRealtimeEndListener`、`RingCommands`、`RingCloudClient`、`RingCloudConfig`、`RingCloudReply`、`RingUploadDevice`、`RingSpo2Sample`、`RingTemperatureSample`、`RingStepsSample`、`RingBaseSample`、`createLongvonConfig`、`frame`、`hex`、`fromHex`、`decodePacket`、`decodeGreenLight`、`isMeasurementError`、`isMeasurementProgress`、`applyMeasurementStatus`、`measurementStatusName`、`isRetryableConnectError`、`updateRealtimeSnapshot`、`skinToBodyTemperature`、`RingHistoryFramer`、`RingDeviceInfoStrings`、`RING_PRIORITY_HIGH`、`RING_PRIORITY_BALANCED`、`RING_PRIORITY_LOW_POWER`、`RingFirmwarePathReply`、`RingFirmwarePathData`

> 上述 38 个为守护脚本 §2.1 冻结清单（另有 Android-only 1 个）；四端入口还额外导出 `RingSession`、`validateConfig`、`parseFirmwareInfo`、`sleepBaseFromContinuousHistory` 及云端数据类型（`RingHttpPost`、`RingCloudToken`、`RingCloudError`、`RingOsaSample`、`RingOsaBatch` 等）。Android 端额外导出 `requestRingPermissions`。新增符号见 SDK-API-2026-007。  
> 任何导出面变化必须同步修改 `v19app/docs/SDK-App联调契约.md` 与 `scripts/check-sdk-contract.cjs`，并把插件整目录同步到 v19app。

---

## 11. 明确不支持／未覆盖（防止误用）

| 项                | 现状      | 归属／替代                                                                    |
| ---------------- | ------- | ------------------------------------------------------------------------ |
| OTA 固件下载/DFU     | 不支持（仅路径查询） | `getFirmwareDownloadPath()` 可查升级包地址；DFU 烧录依赖第三方库，待立项独立模块（缺口文档 §2.3 C2）       |
| OSA 医学算法／睡眠报告    | 不内置     | `readOSADataCallBack` 只报“历史读取完成”，不返回完整报告；App 做字段投影，算法/报告由云端              |
| 连续/轮询读取 OSA 数据   | Android 0.3.12 起有逐秒回调 | Android AAR `onOsaRealtimeData`：实时流按本机接收时刻约每 1 秒回调一条结构化样本（§4.4）；历史一次性收齐（§4.2）。其他端仍无专用 API，实时走 `startRealtime` 流由 App 自行消费 |
| OSA 状态持久化        | 不支持     | SDK 会话层内存态，冷启动重置；App `store.osaOpen` 同为内存态                               |
| 自动重连                | ✅ 支持（0.3.11 起默认开） | 仅 ready 态被动断连触发，有界重试+指数退避/抖动，可 `cancelReconnect()`；需旧行为时设 `config.autoReconnect=false`；命令超时/协议错误引起的主动断连仍归 App 决策（SDK-API-2026-008） |
| 上报失败队列             | 不支持     | 归 App 层（产品优化方案 P1-4）；云端调用失败由调用方决定重试               |
| 解除系统配对在 JS 构建    | 抛错      | 仅 Android 真生效；iOS/Harmony 幂等空操作                                          |
| 原始 `request` 的越权 | 不阻止     | 宿主只向可信业务暴露；`allowFactoryCommands` 非安全边界                                  |
| 睡眠阶段算法、未知字节含义    | 不虚构     | 不确定项写 `warning` 或拒绝，不伪造健康记录                                              |

## 12. 验证状态

- 自动化测试：`npm test` 覆盖跨语言 golden vectors、连接生命周期、`removePairing`、DIS GATT 直读与连接优先级（SDK-API-2026-007）、自动重连/功耗策略与回调保护（SDK-API-2026-008）、配置校验、电量/心率/血氧/HRV/PI、历史分片重组与缺键失败、会话串行与超时隔离、血糖 180 条采集与取消、PPG 文本与文件、云端上传/解绑/固件路径与 in-flight 去重、远端调用适配层专项（SDK-API-2026-009）、服务端缓存 TTL/FIFO。协议/会话累计 59 项通过，另有 cloud / cloud-remote / perf-cache 专项全绿。
- 契约守护：`npm run check:contract` 校验四端入口 61 通用冻结导出 + 1 Android-only + App 实际导入、30 个 RingSdk + 9 个 RingCloudClient 冻结门面方法、31 冻结命令、3 个隐式键、MATEYOU-SDK↔v19app 插件逐文件一致。
- 原生检查：`scripts/test-android.ps1`（Kotlin 编译 + 17 GoldenTest）、`check-arkts.cjs`、`check-harmony-types.cjs` 全通过；Swift 无本机编译器（Windows），仅源码交付。
- **真机待验证**：0xEB OSA 历史帧布局与解析样本、`osaDataInsert` 上报成功响应、测量模式写入回读、序列号字段、绿光字节序、体温推算、iOS ATS/Harmony 连接稳定性。详见 `docs/真机联调执行清单.md`、`docs/VALIDATION.md`。
- 变更台账：`docs/接口变更提单.md`（SDK-API-2026-001～016）。
