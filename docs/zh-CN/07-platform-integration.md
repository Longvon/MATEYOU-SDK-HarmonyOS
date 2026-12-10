# 07 · 平台集成指南

> 基线：SDK 0.5.2 · [返回索引](README.md) · [English](../en/07-platform-integration.md)

本文按平台说明接入要点。公共能力见 [04 API 参考](04-api-reference.md)，协议见 [05 BLE 协议](05-ble-protocol.md)。

## 1. Android 原生（AAR）

**交付包**：`v19-ring-sdk-android-0.5.2`（AAR 二进制 + `docs/zh-CN/`、`docs/en/` 中英双语文档 + 配置模板 + 最小示例）。

**接入**
```kotlin
// app/build.gradle.kts
dependencies { implementation(files("libs/v19-ring-sdk-0.5.2.aar")) }
```
- minSdk 23；Android 12+ 需 `BLUETOOTH_SCAN` / `BLUETOOTH_CONNECT`，Android 6~11 需定位权限且系统定位开启。
- 权限须在前台 Activity 运行时申请后再扫描。
- 网络与云端调用在工作线程执行。
- `RingCloud(baseUrl, appName, timeZone, accessKey, accessSecret, ...)` —— 凭证 0.4.7 起构造必填，从安全存储读取，禁止硬编码。
- `setConnectionPriority()` 仅 Android 有效。
- 连接优先级 HIGH 时 MTU 协商至 251。

**已知边界**：`AA 64 00` 固件字段真机可能返回全 0，SDK 回退到 GATT DIS 读取固件版本串。

## 2. iOS 原生（Swift Package / XCFramework）

- iOS 13+；`Info.plist` 需蓝牙用途说明，首次初始化 CoreBluetooth 触发系统授权。
- 扫描与使用为前台场景，未启用后台蓝牙能力。
- `requestEnableBluetooth()` 无系统公开开启接口，降级为跳设置页，返回只表示「已跳转」，实际结果以状态回调为准。
- `RingCloud(baseURL:appName:timeZone:accessKey:accessSecret:)` —— 凭证构造必填。
- `setUserToken(_ token:, expiresInMinutes:)`；`expiresInMinutes` 单位分钟。
- XCFramework 二进制由同事在 macOS / Xcode 打包，交付待提供；当前可先用 Swift Package 源码集成（0.5.2 源码已具备固件地址查询能力）。

> **设备标识**：iOS 的 `deviceId` 是系统 UUID，不是 MAC 地址；云端绑定须使用实际 MAC，来源由宿主确认。

## 3. HarmonyOS NEXT（HAR）

**交付包**：`v19-ring-sdk-harmony-0.5.2`（字节码 HAR + 中英双语文档 + 配置模板 + 最小示例）。

- 字节码 HAR（`.abc` + `.d.ets` 声明），无实现源码；0.5.2 HAR 已由 DevEco hvigor `assembleHar` 真重编，机检命中 `devMac` / `firmware-update` / `get-token-sdk`。
- `oh-package.json5` 声明 `file:` 依赖。
- 需在 `module.json5` 声明 `ohos.permission.ACCESS_BLUETOOTH` 与 `INTERNET`，宿主仍须动态申请蓝牙权限后再调用 SDK。
- 需在 DevEco Studio 构建与真机验证；自动化门禁对 HAR 标记 SKIP，未冒充通过。

## 4. uni-app x（UTS 插件）

- 放入 `uni_modules/v19-ring-sdk`，配置 `ring-config.json`。
- Android / iOS 需 HBuilderX 制作并安装**自定义调试基座**（标准基座不含原生插件）。
- 鸿蒙按当前 HBuilderX 版本的鸿蒙入口构建 HAP。
- 权限申请示例：`requestRingPermissions()` 须在前台 Activity 调用。
- 一份 UTS 源码覆盖 Android / iOS / HarmonyOS，跨端行为一致。

## 5. 经典 uni-app（JavaScript SDK）

- 与 UTS 插件共享协议与会话层，以源码交付。
- 适用于 Vue 3 的 App 端；同样需要自定义基座以使用原生蓝牙能力。

## 6. Node.js 后台（`server-sdk`）

```js
const { RingChannelClient, encryptRsa } = require('./server-sdk/index.cjs')
const client = new RingChannelClient({
  accessKey, accessSecret, appName, apiBaseUrl, userPublicKey, channelPublicKey
})
await client.loginChannel()
const r = await client.query('heartRate', { phonenumber, devTimeStart, devTimeEnd, lastVersion: '0' })
```

- Node.js 18+；凭证由构造配置注入，不读环境变量、不落盘、不自动重试。
- 详情见 [06 云端 HTTP 接口](06-cloud-api.md)。

## 7. 平台能力矩阵

| 能力 | Android | iOS | Harmony | uni-app x |
| --- | --- | --- | --- | --- |
| 扫描/连接/重连 | ✅ | ✅ | ✅ | ✅ |
| 绿光流 | ✅ | ✅ | ✅ | ✅ |
| 血糖采集 | ✅ | ✅ | ✅ | ✅ |
| OSA 实时流 | ✅ | ✅ | ✅ | ✅ |
| 红光/红外光（固件 ≥01.08.06） | ✅ | ✅ | ✅ | ✅ |
| 连接优先级设置 | ✅ | 幂等 | 幂等 | 幂等 |
| 系统蓝牙开启请求 | 系统授权框 | 跳设置页 | 依平台 | 依平台 |
| 云端上传/查询 | ✅ | ✅ | ✅ | ✅ |

> 标注「幂等」表示该端无对应能力但调用不会报错。Android 端真机验证环境与已知边界见配套 Android Demo 仓库的 `docs-external/zh-CN/03-device-verification.md`（跨仓库文档，不在此仓库内链接）。
