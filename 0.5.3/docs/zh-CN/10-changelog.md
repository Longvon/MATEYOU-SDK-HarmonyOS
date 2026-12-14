# 10 · 版本变更摘要

> 基线：SDK 0.5.3 · [返回索引](README.md) · [English](../en/10-changelog.md)
> 本文只列集成方需要知道的对外可见变更。

## 0.5.3（2026-12-14）

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| Token 请求（`get-token-sdk` / `get-channel-token`）新增**传输层重试**，默认 2 次，可用 `config.tokenRetries`（0~5）调整；仅传输异常与 HTTP 5xx 重试，4xx / 业务 `code!=200` / 响应体非法不重试 | uni-app x 三端 + 经典 uni-app | 升级 `uni_modules` 插件到 0.5.3；无需改代码。0.5.2 及以前 Token 请求完全不重试，一次弱网抖动即整体失败 |
| 新增 **SDK 侧超时兜底**：宿主未实现 `RingHttpPost` 第 4 个参数 `timeoutMs` 时不再永久挂起，超时抛 `API_TIMEOUT: <阈值>ms`；宿主已实现超时则两者取先到者 | uni-app x 三端 + 经典 uni-app | 确认宿主外层兜底计时器阈值 **大于** `timeoutMs × (tokenRetries + 1)` + 退避（默认约 46 秒），否则会在 SDK 仍在重试时提前判定失败 |
| 并发 `authorize()` 改为**单飞**：共享同一次换 Token，不再让先发的那次抛 `AUTHORIZATION_SUPERSEDED` | uni-app x 三端 + 经典 uni-app | 换账号请串行（先 `clearUserToken()` 再 `authorize()`），或用新增的 `authorize(provider, true)` 强制发起 |
| `authorize()` 新增可选第二参数 `force`（默认 `false`）；`RingCloudConfig` 新增 `tokenRetries`（默认 2） | uni-app x 三端 + 经典 uni-app | 旧调用完全兼容；`tokenRetries` 传非 0~5 整数抛 `INVALID_TOKEN_RETRIES` |
| 业务接口（绑定 / 上报 / 查询 / 固件）同样套用 SDK 侧超时兜底 | uni-app x 三端 + 经典 uni-app | 无需改代码；重试次数仍由 `uploadRetries`（默认 3）控制 |

> **原生独立交付边界**：Android AAR 与 iOS 原生门面的 Token 请求本次无代码变更，两者本就具备 15 秒超时且无 `authorize` 并发抢占机制。0.5.3 已提供 `v19-ring-sdk-android-0.5.3` AAR 与 `v19-ring-sdk-ios-0.5.3` XCFramework 二进制交付包；**Harmony 0.5.3 字节码 HAR 已重编交付**（`v19-ring-sdk-harmony-0.5.3`，含 Token 修复、零实现源码），uni-app x 0.5.3 分平台插件包同步提供。

## 0.5.2（2026-12-10）

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| 固件升级地址查询契约（服务方补充）：`getFirmwareDownloadPath(deviceMac, versionNum)` 改为 Header 带 `devMac`、Body 仅 `versionNum`（旧签名多传 `hardwareVersion` 且不带 `devMac`）；iOS 端补齐该能力 | 全端 | 调用时传入设备 MAC 与固件版本号；`devMac` 用于同版本多设备唯一定位，空 `firmwareUrl` 表示无可用升级包 |
| 固件版本读取自动回退（Q6）：`AA 64 00` 真机返回「串码 + 4 字节 0」，末尾固件字段不可靠；检测到 4 段全 0 时 SDK 自动直读 GATT DIS `0x2A26` | 全端 | 无需改代码；`getFirmwareVersion()` 返回结构新增 `source` 字段（`0x64` / `DIS`），固件版本以 `source='DIS'` 的返回为准 |
| 返回值新增 `RingFirmwareInfo`：`version` / `segments` / `serial` / `source` | 全端 | 版本串码仍取自 `0x64`，固件版本读 `version`；经典 JS build 无 DIS 通道时保持原值并标注 |

## 0.5.1（2026-12-10）

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| RRI 基础数据校验收紧（Q2）：`baseDataRecord` type=5 仅接受**每样本单值整数字符串**（如 `800`），逗号分隔串被拒 | 全端 | 上报 RRI 时按单值整数提交；逗号串将返回 `INVALID_BASE_SAMPLE` |

## 0.5.0（2026-12-08）

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| 新增红光/红外光测量协议（SDK-API-2026-027） | 全端 | 固件 ≥ 01.08.06 可用；调用 `startRedInfraredLight()` / `stopRedInfraredLight()`，停止后需重连 |
| 裸流按 4 字节小端 u32 解析，`kind='redInfraredLight'` | 全端 | 按 `samples` 数组取样本；不做通道拆分与单位换算 |
| 固件门禁：低于 01.08.06 写命令前拒绝 | 全端 | 更新戒指固件；错误码 `FIRMWARE_TOO_OLD_FOR_RED_INFRARED` |
| Android AAR 门面暴露新方法 | Android | 替换 AAR 为 0.5.0 |

## 0.4.9（2026-12-08）

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| 协议源码基线（0.4.9 为红光协议源码版，0.5.0 为真机交付版） | 全端 | 无 |

## 0.4.8（2026-12-04）

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| Android native 排队任务失败回调补齐，消除 Promise 永久挂起 | Android | 升级 AAR |
| 被动断连重连增加 `wasReady` 守卫，主动切换设备失败后不再回连旧设备 | Android | 无需改代码 |
| iOS 写看门狗增加 2500ms 余量；自动重连中单次失败不再上报 `disconnected` | iOS | 无需改代码 |

## 0.4.7（2026-12-04）

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| Android / iOS 原生 `RingCloud` 构造必填 `accessKey` / `accessSecret`（SDK-API-2026-023） | Android / iOS | 从安全存储读取后传入构造，禁止硬编码 |
| `0xEC` 兼容 3/4 字节帧，新增只读 `queryOsaMode()` | 全端 | 无需改代码 |
| 连接阶段 `CONNECTING` 只上报一次 | 全端 | UI 逻辑可简化去重 |

## 0.4.6 / 0.4.5

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| iOS 原生门面 `softFail()` 断连修复（超时/脏帧改软失败） | iOS | 升级源码/XCFramework |
| iOS `0x5C` 呼吸率长测量超时补齐 | iOS | 无需改代码 |

## 0.4.4 / 0.4.3

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| 拒绝帧误判修复、写取消联动、Swift 删除白名单、鸿蒙 HAR 入口纳入门禁 | 全端 | 升级对应产物 |
| 系统蓝牙开关四端对齐 `getBluetoothState` / `requestEnableBluetooth` / 状态监听（SDK-API-2026-016） | 全端 | 可接入独立的蓝牙开关 UI |

## 0.4.2 / 0.4.1 / 0.4.0

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| 修复自动重连退避链被写失败后的断连清理截断 | 全端 | 无需改代码 |
| 结构化日志 `setLogSink` / `logEvent`，敏感字段脱敏（SDK-API-2026-015） | 全端 | 可对接宿主日志窗口 |
| 对齐老 Longvon SDK 的全面补充：历史读→传→删编排、血糖两阶段、DFU 前段、OEM 多租户、设备名白名单 | 全端 | OEM 场景须配置 `appName` |

## 破坏性变更提示

| 版本 | 变更 | 迁移 |
| --- | --- | --- |
| 0.4.7 | `RingCloud` 构造新增必填凭证参数 | 构造时传入 `accessKey` / `accessSecret` |
| SDK-API-2026-026 | `getUserToken` 改为对外单方法（用户名明文 + 渠道凭证） | 旧四参数密文方法改名 `getUserTokenEncrypted()`，新集成用单方法 |
| 0.5.0 | 红光/红外光须走门面方法，不接受裸 `request(AA DA 00)` | 使用 `startRedInfraredLight()` |
