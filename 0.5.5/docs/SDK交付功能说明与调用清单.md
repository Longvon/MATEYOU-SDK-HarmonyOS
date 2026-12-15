# MATEYOU-SDK v0.4.7 · 交付功能说明与调用清单

> 面向渠道客户集成方的权威功能说明。事实来源：SDK 源码（`uni_modules/v19-ring-sdk/utssdk/`、`native/{android,ios,harmony}/`、`server-sdk/`）逐项核对，非需求愿景。
>
> **版本**：0.4.7 · **日期**：2026-12-04 · **影响端**：Android 原生 / iOS 原生 / Harmony 原生 / uni-app x（Android+iOS）
>
> 术语：
> - **已实现**＝代码存在且有测试/静态核对；**真机待验证**＝代码与协议向量通过但未经设备实测；**不支持**＝当前代码无此能力，禁止业务层臆造。
> - 除特别标注外，能力在四端一致。

---

## 一、设计原则：SDK 只有功能代码，授权由宿主外部提供

这是本次交付的核心架构约束，请集成方务必理解：

| 关注点 | SDK 侧（本交付包） | 宿主 App 侧（集成方实现） |
|---|---|---|
| 授权凭证（accessKey / accessSecret） | **不包含任何真实凭证**，只提供注入入口 | 由渠道方线下提供，App 在运行时从可信来源（服务端下发 / 安全存储）读取后注入 SDK |
| 用户身份与密码 | 不持有、不加密、不落盘 | App 持有用户唯一标识与密码，自行做 RSA 加密 |
| Token 获取 | 提供 `getUserToken()` 等方法，凭证作为参数传入 | App 调用换取 Token，再注入 SDK 的 `setUserToken` / `authorize` |
| 服务器通讯授权 | 在每个 `/api/system/` 请求上自动附带注入的 `accessKey`/`accessSecret` 公共头 + 用户 Token | 无需关心 header 拼接 |
| BLE / 协议 / 数据上传 | **全部在 SDK 完成** | 只做权限申请、UI 交互、Token/凭证的持有与注入 |

**结论**：SDK 是纯功能管道（蓝牙 + 协议 + 云端上传），不含任何授权信息；授权信息通过协议由渠道客户在自己的 App 中提供，由 App 在运行时注入 SDK。SDK 不持久化凭证、不写日志、不回显。

### 1.1 凭证注入入口（四端）

| 端 | 云端客户端构造 / 注入方式 |
|---|---|
| uni-app x / 经典 uni-app | `createRingCloud(cfg)` → `cloud.setChannelCredentials(accessKey, accessSecret)`；或 **对外单方法** `RingAuthClient.getUserToken(username, accessKey, accessSecret)`（用户名明文，密码 SDK 内置，SDK 内做 RSA 加密） |
| Android 原生 | `RingCloud(baseUrl, appName, timeZone, accessKey, accessSecret, ...)` —— **0.4.7 起构造必填** |
| iOS 原生 | `RingCloud(baseURL:appName:timeZone:accessKey:accessSecret:)` —— **0.4.7 起构造必填** |
| Harmony 原生 | `createRingCloud(cfg)` → `cloud.setChannelCredentials(accessKey, accessSecret)`（与 UTS 同源） |
| Node 后台 `server-sdk` | `new RingChannelClient({ accessKey, accessSecret, appName, ... })` 构造配置注入 |

> **服务端硬性要求**：自 2026-12-02 起，所有 `/api/system/` 业务接口（绑定 / 上传 / 解绑 / 固件 / 模块开关）在用户 Token 之外**强制要求** `accessKey`/`accessSecret` 公共头，缺失返回 `500 "AccessKey is required"`。构造时务必注入。

### 1.2 用户 Token 注入

```
方式 A（推荐）：cloud.setUserToken(token, expiresInMinutes)
方式 B：await cloud.authorize(provider)   // provider 为 App 提供的异步取 Token 函数
```

`expires_in` 单位是**分钟**（非秒），SDK 内部按 `分钟 × 60000` 计算过期时间。

---

## 二、SDK 四层能力总览

| 层 | 组成 | 职责 | 不做什么 |
|---|---|---|---|
| ① 设备连接层 | `RingSdk` 门面、`RingDriver`、`RingBle`（各端原生） | 蓝牙状态/扫描/连接/发现服务/订阅通知/分包写入/断连/解除系统配对 | 不做账号登录、不做云端上报 |
| ② 协议会话层 | `RingSession`、`RingHistoryFramer`、`RingCommands` | 命令排队、响应匹配、多包历史收齐与分片重组、超时与 generation 隔离、血糖/绿光采集编排 | 不自动重试、不猜测未知字节含义 |
| ③ 云端上传层 | `RingCloudClient`、`createRingCloud` | Token 管理、设备绑定/解绑、六类健康数据上报、固件路径、模块开关 | 不是 BLE 通道，不走 0xAA 指令 |
| ④ 服务端查询层 | `server-sdk` 的 `RingChannelClient`（Node.js 18+） | 渠道登录、用户 Token、九类算法结果查询 | 不读环境变量、不落盘、不自动重试 |

另有纯函数工具：`sleepBaseFromContinuousHistory()`（连续历史帧投影为睡眠基础样本，需显式调用）、`skinToBodyTemperature()`、`isMeasurementError()`、`parseFirmwareInfo()` 等。

---

## 三、功能项目清单

### 3.1 设备连接与生命周期（`RingSdk` 门面）

| 方法 | 说明 | 关键约束 |
|---|---|---|
| `open()` | 初始化蓝牙适配器 | 权限由宿主提前申请；不自动扫描 |
| `getBluetoothState()` | 查询系统蓝牙开关 on/off/unsupported/unknown | 与 `open()` 分离 |
| `requestEnableBluetooth()` | 请求开启系统蓝牙 | Android 需前台 Activity；iOS 降级跳设置页 |
| `onBluetoothStateChange()` / `offBluetoothStateChange()` | 订阅/取消蓝牙开关变化 | 单监听器覆盖，注册后立即回调一次 |
| `startScan(durationMs=10000)` / `stopScan()` | 扫描（onDevice 回调）/ 停止 | 1000～60000 ms |
| `connect(deviceId)` | 停扫 → 发现服务 → 订阅通知 → ready | generation 校验拦截迟到回调 |
| `disconnect()` / `cancelReconnect()` | 断开 / 取消自动重连 | 可再次 connect，不销毁实例 |
| `request(bytes)` | 发送命令，返回 `RingPacket[]` | 串行队列≤32；**Promise 完成 ≠ 业务成功，必须查 status** |
| `removePairing(mac)` | 解除系统蓝牙配对 | ≠ 云端解绑；标准顺序：云端 unbind → disconnect → removePairing |
| `getFirmwareVersion()` | 读固件版本 `RingFirmwareInfo` | 发 `AA 64 00`；点分串为 SDK 约定 |
| `getDeviceInfoStrings()` | 直读 GATT DIS 版本串 | 与 `getFirmwareVersion()` 来源不同，勿混用 |
| `setConnectionPriority(level)` | BLE 连接优先级 | HIGH/BALANCED/LOW_POWER；仅 Android 有效，其余幂等 |
| `getRealtimeSnapshot()` | 同步取最新实时帧 | 不发命令；断连返回 null |
| `getBluetoothState`/蓝牙开关/重连策略 | 见 `RingConfig` 的 `autoReconnect`/`reconnectMaxAttempts` 等 | 自动重连默认开启（`autoReconnect=true`、`reconnectMaxAttempts=3`，0.3.11 起）；仅 ready 态被动断连触发 |
| `dispose()` | 最终释放 | 释放后实例不可复用 |

回调属性：`onDevice`、`onPacket`、`onState`、`onError`、`onBluetoothStateChange`。

### 3.2 测量与高阶采集

| 方法 | 说明 | 关键约束 |
|---|---|---|
| `RingCommands.*` | 53 个命令工厂（心率/血氧/体温/电量/HRV/呼吸率/佩戴/加速度/快检/历史/OSA/绿光/血糖/PPG 等） | 工厂类命令受 `allowFactoryCommands` 开关保护 |
| `collectBloodGlucose(timeoutMs=300000)` / `stopBloodGlucoseCollect()` | 血糖原始采集（180 条特征） | 只做原始采集编排，**不算浓度**；采集期拒绝其他 request；停止需重连 |
| `startGreenLight(hz)` / `stopGreenLight()` | 绿光原始流 | 仅 25/50/100 Hz；停止后必须断连重连 |
| `startOsaRealtime(durationMs)` / `stopOsaRealtime()` | OSA 持续监测 | `AA EE 00` + `AA 85 01`；默认 10 小时自动关 |
| `onOsaRealtimeData` / `onOsaRealtimeEnd` | OSA 实时样本/结束回调 | 约 1 秒节流；首帧立即 |
| `readHistoryDetail` / `RingHistoryFramer` | 设备本地历史读取与多包重组 | `historyLayout`/`historyLengthMode` 为待实机确认开关 |
| `setModuleSwitch` / `getModuleSwitch` | 设备/云端模块开关 | 云端开关由 App 从服务端下发后注入 |

### 3.3 云端上传与设备管理（`RingCloudClient`）

| 方法 | 说明 |
|---|---|
| `setChannelCredentials(ak, as)` / `hasChannelCredentials()` | 渠道凭证注入/检查（UTS/JS/Harmony） |
| `setUserToken()` / `clearUserToken()` / `authorize(provider)` | 用户 Token 管理 |
| `bindDevice(mac)` / `unbindDevice(mac)` | 云端绑定/解绑（≠ 设备 unbind 指令） |
| `uploadBase` / `uploadSpo2` / `uploadTemperature` / `uploadSteps` / `uploadOsa` | 五类健康数据上报（批量） |
| `getFirmwareDownloadPath(deviceMac, versionNum)` | 查固件升级包地址（Header `devMac` / Body 仅 `versionNum`；纯查询，不做 DFU 烧录） |
| `getModuleSwitch()` / `isModuleEnabled()` | 云端模块开关查询 |

### 3.4 授权与渠道查询

| 类 / 方法 | 说明 |
|---|---|
| `RingAuthClient.getUserToken(username, accessKey, accessSecret)` | **对外单方法**：明文用户名 + 渠道凭证，密码 SDK 内置固定值，SDK 内按文档 §25 做 RSA 加密后发送 username + password 两个密文 |
| `RingAuthClient.getChannelToken(encryptedUsername, encryptedPassword, accessKey, accessSecret)` | 渠道 Token |
| `RingChannelClient.login(u, p, ak, as)` / `query(kind, params)`（移动端） | 渠道登录 + 九类健康结果查询；`kind` 用对外路径词表 `hr-data` / `temp-data` / …（`utssdk/cloud.uts:544`） |
| `server-sdk.RingChannelClient`（Node 后台） | `getUserToken` / `loginChannel` / `query`；凭证由构造配置注入 |

Node `server-sdk` 九类查询 kind：`heartRate` / `temperature` / `spo2` / `steps` / `sleep` / `stress` / `osa` / `momentum` / `rri`（全称，以 `server-sdk/index.cjs:7-11` 为准）；移动端同名客户端使用路径词表，两者不可混用。

### 3.5 历史同步（`RingHistorySync`）

`run(kinds, options, progress)`：六类历史（体温 / 血氧 / 活动 / 睡眠基础 / RRI / OSA）读 → 解析 → 上传 → **仅 code=200 才删设备历史**。

### 3.6 DFU（有限支持）

SDK 只提供 `getFirmwareDownloadPath()`、`downloadFirmwareFile()`、`fetchFirmwareForDfu()`；**实际烧录 / 前台服务 / 进度 UI 由宿主完成**。

---

## 四、SDK 与 App 职责边界（调用清晰）

### 4.1 一次完整业务调用链

```
宿主 App                                    SDK
────────                                    ───
1. 持有 accessKey/accessSecret（线下提供）  →  ① createRingCloud / RingCloud(..., ak, as)
2. 持有用户唯一标识（明文）                →  ② getUserToken(username, ak, as) → SDK 内置密码+RSA 加密 → Token
3. setUserToken(token, 分钟)               →  ③ 云端客户端就绪
4. 申请蓝牙权限（平台）                      →  ④ open() → startScan() → connect()
5. 选择设备 → buildCommand('heartRate')    →  ⑤ request(bytes) → RingPacket[]
6. 读实测值 → uploadSpo2(records)          →  ⑥ 上传（SDK 自动附 Token + 渠道凭证头）
7. 需要解绑 → unbindDevice(mac)            →  ⑦ 云端解绑（与设备 unbind、系统配对解绑是三件事）
```

### 4.2 明确归属

**SDK 完成**：BLE 状态/扫描/连接/重连、GATT 订阅与分包写入、0xAA 帧构造与解析、命令工厂 53 项、会话队列与 generation 隔离、历史多包重组、血糖/绿光/OSA 采集编排、云端绑定/上传/查询、日志脱敏。

**宿主 App 完成**：平台权限申请、设备 UI 选择、用户标识与密码的持有及 RSA 加密、Token 与渠道凭证的持有/注入/安全存储、模块开关表注入、DFU 烧录与进度 UI、算法结果查询（走 Node 后台 `server-sdk`）、iOS 设备 MAC 来源确认（iOS 的 deviceId 是系统 UUID，非 MAC）。

**关键边界**：`server` 不 import SDK；`sdk` 不发官方 API HTTP（仅 SDK 云端客户端）；解绑三件事（设备 `unbind` 指令 / 云端 `unbindDevice` / 系统配对 `removePairing`）互不替代。

---

## 五、四端交付形态与接入

| 交付包 | 形态 | 是否含源码 | 接入方式 |
|---|---|---|---|
| `v19-ring-sdk-android-bin-0.4.7` | Android AAR（二进制） | 否 | `implementation(files("libs/v19-ring-sdk-0.4.7.aar"))` |
| `v19-ring-sdk-ios-bin-0.4.7` | iOS XCFramework（二进制，含 `.swiftinterface`） | 否 | 拖入工程 / SPM 本地引用 |
| `v19-ring-sdk-harmony-bin-0.4.7` | HarmonyOS **字节码 HAR**（`.abc` + `.d.ets` 声明） | 否（无实现源码） | `oh-package.json5` 声明 `file:` 依赖 |
| `v19-ring-uniappx-{android,ios}-0.4.7` | uni-app x UTS 插件 | **是**（UTS 源码，DCloud 机制） | 放入 `uni_modules`，HBuilderX 自定义基座编译 |

> **uniappx 形态说明**：DCloud 的 UTS 插件以源码形态分发，由宿主 HBuilderX 在打包时编译为原生二进制（Kotlin/Swift）。这是平台机制决定的，无法提供"无源码的 uniappx 插件包"。若渠道客户要求 uniappx 端也无源码，应改用对应的原生 AAR/XCFramework 集成。

---

## 六、待实机确认开关与已知边界

| 项 | 现值 ↔ 备选 | 影响 |
|---|---|---|
| `temperatureCommand` | 81(0x51) ↔ 15(0x0F) | 体温读取命令 |
| `writeType` | write ↔ writeNoResponse | 写特征属性 |
| `historyLengthMode` | payload ↔ total | 历史包长度是否含 6 字节头 |
| `historyLayout` | raw ↔ byte-length | 历史元数据布局 |

**明确不做**：DFU 下载烧录（仅提供地址）、血糖浓度/睡眠分期等算法结果（走服务端查询）、账号注册（走宿主后台）。

**Promise 完成 ≠ 业务成功**：必须检查 `RingPacket.status`（failure / notWorn 不算成功）。**超时后连接必须重建**：协议无通用事务 ID，不能在失效连接上重试。

---

## 七、变更与兼容

- 0.4.7（SDK-API-2026-023）：Android / iOS 原生 `RingCloud` 构造必填 `accessKey`/`accessSecret`，对齐服务端 12-02 强制校验。
- 0.4.5/0.4.6：iOS 原生门面 `softFail()` 断连修复 + 呼吸率 `0x5C` 长超时补齐。
- 0.4.4：拒绝帧误判修复、写取消联动、Swift 删除白名单、鸿蒙 HAR 入口纳入门禁。
- 契约（SDK-API-2026-026）：对外单方法 `getUserToken(username, accessKey, accessSecret)` 请求体为 `username` + `password` 两个 RSA 密文，均由 SDK 内部按文档 §25 生成——用户名为客户明文传入、密码为 SDK 内置固定值；公开文档 §3 列 username + password，口径一致。旧四参数密文方法改名 `getUserTokenEncrypted()` 兼容保留。后台 `server-sdk` 提供 `getUserTokenByUsername(username)`。
