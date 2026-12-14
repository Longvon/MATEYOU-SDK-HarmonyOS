# 04 · 门面 API 参考

> 基线：SDK 0.5.3 · [返回索引](README.md) · [English](../en/04-api-reference.md)
> 事实来源：`uni_modules/v19-ring-sdk/utssdk/`、`native/{android,ios,harmony}/`、`server-sdk/`。方法签名以源码为准。

## 1. `RingSdk` 门面 —— 设备连接与生命周期

| 方法 | 说明 | 关键约束 |
| --- | --- | --- |
| `open()` | 初始化蓝牙适配器 | 权限由宿主提前申请；不自动扫描 |
| `getBluetoothState()` | 查询系统蓝牙开关 `on`/`off`/`unsupported`/`unknown` | 与 `open()` 分离（SDK-API-2026-016） |
| `requestEnableBluetooth()` | 请求开启系统蓝牙 | Android 需前台 Activity；iOS 降级跳设置页 |
| `onBluetoothStateChange()` / `offBluetoothStateChange()` | 订阅/取消蓝牙开关变化 | 单监听器覆盖，注册后立即回调一次 |
| `startScan(durationMs=10000)` / `stopScan()` | 扫描（`onDevice` 回调）/ 停止 | 1000～60000 ms |
| `connect(deviceId)` | 停扫 → 发现服务 → 订阅通知 → ready | generation 校验拦截迟到回调 |
| `disconnect()` / `cancelReconnect()` | 断开 / 取消自动重连 | 可再次 `connect()`，不销毁实例 |
| `request(bytes)` | 发送命令，返回 `RingPacket[]` | 串行队列 ≤32；**Promise 完成 ≠ 业务成功，必须查 status** |
| `removePairing(mac)` | 解除系统蓝牙配对 | ≠ 云端解绑；顺序：云端 unbind → disconnect → removePairing |
| `getFirmwareVersion()` | 读固件版本 `RingFirmwareInfo`（`version`/`segments`/`serial`/`source`） | 先发 `AA 64 00`；固件段全 0 时自动回退 GATT DIS `0x2A26`，`source` 标识 `0x64`/`DIS`，详见 [05 BLE 协议](05-ble-protocol.md) §5 |
| `getDeviceInfoStrings()` | 直读 GATT DIS 全部版本串（固件/硬件/软件） | 与 `getFirmwareVersion()` 的 DIS 回退通道不同，勿混用 |
| `setConnectionPriority(level)` | BLE 连接优先级 | `HIGH`/`BALANCED`/`LOW_POWER`；仅 Android 有效，其余幂等 |
| `getRealtimeSnapshot()` | 同步取最新实时帧 | 不发命令；断连返回 null |
| `dispose()` | 最终释放 | 释放后实例不可复用 |

**回调属性**：`onDevice`、`onPacket`、`onState`、`onError`、`onBluetoothStateChange`。

**自动重连**：默认开启（`autoReconnect=true`、`reconnectMaxAttempts=3`，0.3.11 起），仅 `ready` 态被动断连触发；可用 `onReconnectState` 订阅状态用于界面展示。

## 2. 测量与高阶采集

| 方法 | 说明 | 关键约束 |
| --- | --- | --- |
| `RingCommands.*` | 命令工厂（心率/血氧/体温/电量/HRV/呼吸率/佩戴/加速度/快检/历史/OSA/绿光/血糖/PPG 等） | 工厂类命令受 `allowFactoryCommands` 开关保护 |
| `collectBloodGlucose(timeoutMs=300000)` / `stopBloodGlucoseCollect()` | 血糖原始采集（180 条特征） | 只做原始采集编排，**不算浓度**；采集期拒绝其他 request；停止后需重连 |
| `startGreenLight(hz)` / `stopGreenLight()` | 绿光原始流 | 仅 25/50/100 Hz；停止后必须断连重连 |
| `startOsaRealtime(durationMs)` / `stopOsaRealtime()` | OSA 持续监测 | `AA EE 00` + `AA 85 01`；默认 10 小时自动关 |
| `onOsaRealtimeData` / `onOsaRealtimeEnd` | OSA 实时样本/结束回调 | 约 1 秒节流，首帧立即 |
| `startRedInfraredLight(firmwareVersion?)` / `stopRedInfraredLight()` | 红光/红外光流（0.5.0 新增） | 固件 ≥ 01.08.06；独占会话；停止后需重连，详见 [05 BLE 协议](05-ble-protocol.md) §6 |
| `readHistoryDetail` / `RingHistoryFramer` | 设备本地历史读取与多包重组 | `historyLayout` / `historyLengthMode` 为待实机确认开关 |
| `setModuleSwitch` / `getModuleSwitch` | 设备/云端模块开关 | 云端开关由 App 从服务端下发后注入 |

## 3. `RingCloudClient` —— 云端上传与设备管理

| 方法 | 说明 |
| --- | --- |
| `setChannelCredentials(ak, as)` / `hasChannelCredentials()` | 渠道凭证注入/检查（UTS/JS/Harmony） |
| `setUserToken()` / `clearUserToken()` / `authorize(provider, force?)` | 用户 Token 管理。0.5.3 起并发 `authorize()` 单飞共享同一次换 Token；`force=true` 强制发起新请求并作废进行中的任务（换账号场景） |
| `bindDevice(mac)` / `unbindDevice(mac)` | 云端绑定/解绑（≠ 设备 unbind 指令） |
| `uploadBase()` / `uploadSpo2()` / `uploadTemperature()` / `uploadSteps()` / `uploadOsa()` | 健康数据上报（批量） |
| `getFirmwareDownloadPath(deviceMac, versionNum)` | 查固件升级包地址：Header 带 `devMac`、Body 仅 `versionNum`（纯查询，不做 DFU 烧录） |
| `getModuleSwitch()` / `isModuleEnabled()` | 云端模块开关查询 |

## 4. `RingAuthClient` 与 `RingChannelClient`

| 类 / 方法 | 说明 |
| --- | --- |
| `RingAuthClient.getUserToken(username, ak, as)` | 对外单方法（0.5.0）：明文用户名 + 渠道凭证，密码 SDK 内置，SDK 内 RSA 加密 |
| `RingAuthClient.getChannelToken(encryptedUsername, encryptedPassword, ak, as)` | 渠道 Token |
| `RingChannelClient.login(u, p, ak, as)` / `query(kind, params)`（移动端） | 渠道登录 + 九类健康结果查询；`kind` 用路径词表 `hr-data` / `temp-data` / … |
| `server-sdk.RingChannelClient`（Node 后台） | `getUserToken` / `loginChannel` / `query`；凭证由构造配置注入 |

> **九类查询 `kind` 命名**：Node `server-sdk` 用全称 `heartRate` / `temperature` / `spo2` / `steps` / `sleep` / `stress` / `osa` / `momentum` / `rri`；移动端同名客户端用路径词表 `hr-data` / `temp-data` / `spo2-data` / `step-data` / `sleep-data` / `stress-data` / `osa-data` / `momentum-one-minute-data` / `rri-ten-minute-data`。**两者不可混用**。

## 5. `RingHistorySync`（历史同步）

`run(kinds, options, progress)`：六类历史（体温 / 血氧 / 活动 / 睡眠基础 / RRI / OSA）读 → 解析 → 上传 → **仅 `code=200` 才删除设备历史**，避免上传失败导致数据丢失。

## 6. DFU（有限支持）

SDK 只提供 `getFirmwareDownloadPath()`、`downloadFirmwareFile()`、`fetchFirmwareForDfu()`；**实际烧录、前台服务、进度 UI 由宿主完成**。

## 7. 纯函数工具

`sleepBaseFromContinuousHistory()`（连续历史帧投影为睡眠基础样本，需显式调用）、`skinToBodyTemperature()`、`isMeasurementError()`、`parseFirmwareInfo()`、`firmwareVersionAtLeast()`（固件版本比较）等。
