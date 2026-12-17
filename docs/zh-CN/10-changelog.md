# 10 · 版本变更摘要

> 基线：SDK 0.5.8 · [返回索引](README.md) · [English](../en/10-changelog.md)
> 本文只列集成方需要知道的对外可见变更。

## 0.5.8（2026-12-17）

> 三端原生二进制交付补齐：以本仓库核心源码为真相源，Android AAR、Harmony 字节码 HAR 真重编到 0.5.8；iOS XCFramework 由 Mac 侧同事按交接包打包。功能与 0.5.7 一致，无接口变化。

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| Android 原生 AAR `v19-ring-sdk-android-0.5.8.zip` 从核心源码重编交付；含 OSA 期间可查电量说明、WRITE_BUSY 清槽兜底 | Android AAR | 升级到 0.5.8 交付包 |
| Harmony 字节码 HAR `v19-ring-sdk-harmony-0.5.8.zip` 由 DevEco `assembleHar` 真重编（无实现源码） | Harmony HAR | 升级到 0.5.8 交付包，`file:` 依赖改版本号 |
| iOS 0.5.8 XCFramework 由打包同事在 Mac 打包，源码与 0.5.7 一致（OSA 三处修复已在 0.5.5 二进制中） | iOS | 待 Mac 侧打包回填；当前可用 0.5.6 XCFramework |
| 文档基线统一到 0.5.8 | 文档 | 无代码改动 |

## 0.5.7（2026-12-17）

> 原生 Android AAR 交付版本刷新：以本仓库核心源码重编 `v19-ring-sdk-0.5.7.aar` 并出完整原生交付包。Kotlin 实现与 0.5.6 一致，AAR 字节相同。

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| 源码核实 OSA 实时测量期间可正常查询电量：`request()` 未对 OSA 实时监测标志做互斥，0x85 实时帧走 notify 旁路不占请求队列；与 iOS 0.5.5 行为一致，天然无旧版原生 SDK 的 4105「OSA实时数据 正在执行」问题 | Android AAR | 升级到 0.5.7（或沿用 0.5.6 同字节 AAR）；OSA 期间可直接调用电量查询，无需宿主规避 |
| WRITE_BUSY 场景由 `writeTaskWithBusyRetry`（清写槽 + 30ms 退避，最多 3 次）兜底，行为同 0.5.6 | Android AAR | 无需改代码 |
| 交付包 README / MANIFEST 明确写入「OSA 期间可查电量」说明 | 文档 | 无需改代码 |
| iOS / Harmony / uni-app x 二进制沿用 0.5.6（本次仅 Android 原生 AAR 重编，无功能改动） | 其它端 | 无需动作 |

## 0.5.6（2026-12-17）

> 客户反馈 Android 0.5.5 在 OSA 测量结束后立即同步戒指历史到云端报错 `osa_FAILED: getModeHistory failed; HISTORY_FAILED: NOT_READY_OR_WRITE_BUSY`（数据仍留戒指、下次连接重试），iOS 0.5.5 无此问题。截图显示睡眠/血氧/体温/步数/RRI 均 `code=200`，仅 OSA 一类失败——定位为**写通道忙竞态**，非云端上传失败，也非 0.5.5 OSA 三处修复回归。

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| OSA 结束时 SDK 连发 `AA 85 02`/`AA ED 00` 两条尽力写命令，固件常不回 ACK，底层写槽要等看门狗才释放；会话层 `WRITE_BUSY` 重试前先调用 `cancelWrite()` 清槽再退避，避免 4 次重试全落在写槽占用窗口导致误判断连 | uni-app x（UTS 会话层）/ Android AAR / Harmony HAR | 升级到 0.5.6；集成方 App 调用方式无需改动 |
| Android 原生 `RingSdk.kt` 新增 `writeTaskWithBusyRetry`：撞写忙先清槽再重试；非写忙错误仍按原逻辑断连；迟到回调有 `active===task` 保护 | Android AAR | 无需改代码 |
| iOS 原生门面本已有 `cancelWrite()` 清槽（0.5.5 `a0011cc`），本次 Swift 源码零改动，XCFramework 二进制沿用 0.5.5（已含 OSA 三处修复） | iOS | 无需改代码 |
| 新增 2 项写忙清槽回归自测（合计 104/104），发布门禁 19/19；Harmony 字节码 HAR 用 DevEco 真重编 | 测试/门禁 | 无需改代码 |

## 0.5.5（2026-12-15）

> 针对客户 `3D610031` / `3D3100F4` 整夜 OSA 数据反馈（昨日数据今晨重复上传、相邻包恰为 8 秒缝隙导致碎包、低氧时间点错位）的三处修复。0.5.4 曾判定「重复上传缺陷不在本 SDK」，本次以客户整夜数据复核后修正：本 SDK 的 OSA 删除指令确实错误。

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| OSA 上传成功后的删除指令由 `AA 62 EE`（实为「进入 OSA 模式」）改为专帧 `AA EA 00`；新增 `options.osaLegacyDeleteCommand`（默认 `false`）可回退 | uni-app x / Android AAR 编排 | 升级到 0.5.5；真机确认删除回包后再决定是否保留回退开关 |
| OSA 分段口径对齐正式 App：先丢全 255 填充点（连续压缩为 1 个），按 `hr==255` 切段，仅保留 `count>3` 的段；Android AAR `osaBatches` 同步 | 全端 OSA 历史上传 | 无需改代码；包缝交给服务端 8 秒规则合并 |
| reserve=238 / 9 的体动样本拆到 `sportDetailList`，新增 `uploadSport()` 走 `POST /api/ruoyi-system/sportRecord/insert`；新增 `options.uploadSportDetail`（默认 `true`） | uni-app x OSA 历史上传 | 无需改代码；若接口 404，需与后端确认生产环境是否要求 `/dev-api/` 前缀 |
| 回归自测扩至 15 项（删除指令 / 体动分流 / 分段口径契约），真实数据回放 16/16，发布门禁 19/19 | 测试/门禁 | 无需改代码 |

## 0.5.4（2026-12-15）

> 客户反馈两个 OSA 问题（数据重复上传/上传后删除异常、首次连接查询状态报「正在执行」）。当时核查确认状态查询互斥问题在另一套旧原生 SDK；重复上传/删除问题的结论已在 0.5.5 经客户整夜数据复核后修正。本版本将当时的核查结论与回归自测固化进门禁，无功能与接口变更。

| 变更 | 影响端 | 集成方动作 |
| --- | --- | --- |
| OSA 历史上传去重 + 全255分段 + 短段过滤 + 未来时间过滤 + 防重入门禁，经真实源码自测确认到位（删除指令问题见 0.5.5） | 无代码变更 | 无需改代码；如需与旧 SDK 对齐口径可升级到 0.5.4 |
| OSA 状态查询为宿主显式只读查询，无「连接成功自动查」与全局互斥队列，拒绝时抛错不冒充「已关闭」 | 无代码变更 | 无需改代码 |
| 新增 10 项 OSA 回归自测并纳入门禁（跨帧去重、分段、时间合法性、reserve 双口径、只读查询语义、防重入等） | 测试/门禁 | 无需改代码；发布门禁 19/19 通过 |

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
