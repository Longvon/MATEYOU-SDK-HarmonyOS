# 07 · Platform Integration

> Baseline: SDK 0.5.8 · [Index](README.md) · [中文](../zh-CN/07-platform-integration.md)

This page covers platform-specific integration points. Shared capabilities are in [04 API Reference](04-api-reference.md); the protocol is in [05 BLE Protocol](05-ble-protocol.md).

## 1. Android native (AAR)

**Package**: `v19-ring-sdk-android-0.5.7` (AAR binary + `docs/zh-CN/`, `docs/en/` bilingual docs + config templates + minimal example).

**Integration**
```kotlin
// app/build.gradle.kts
dependencies { implementation(files("libs/v19-ring-sdk-0.5.7.aar")) }
```
- minSdk 23; Android 12+ requires `BLUETOOTH_SCAN` / `BLUETOOTH_CONNECT`, Android 6–11 requires location permission with location services on.
- Permissions must be requested at runtime in a foreground Activity before scanning.
- Network and cloud calls run on worker threads.
- `RingCloud(baseUrl, appName, timeZone, accessKey, accessSecret, ...)` — credentials mandatory in the constructor since 0.4.7; read from secure storage, never hard-code.
- `setConnectionPriority()` is Android-only. HIGH priority negotiates MTU up to 251.

**Known boundary**: the firmware field from `AA 64 00` may return all zeros on real devices; the SDK falls back to reading the version string via GATT DIS.

## 2. iOS native (Swift Package / XCFramework)

- iOS 13+; `Info.plist` needs a Bluetooth usage description; first CoreBluetooth initialisation triggers the system prompt.
- Scanning and usage are foreground-only; background Bluetooth capability is not enabled.
- `requestEnableBluetooth()` has no public system API — it falls back to opening Settings; the return value only means "navigated", actual state comes from callbacks.
- `RingCloud(baseURL:appName:timeZone:accessKey:accessSecret:)` — credentials mandatory in the constructor.
- `setUserToken(_ token:, expiresInMinutes:)`; `expiresInMinutes` is in minutes.
- The `v19-ring-sdk-ios-0.5.6` package ships the XCFramework binary (device arm64 + simulator arm64/x86_64, minimum iOS 15); unzip and drag `V19Ring.xcframework` into Xcode under Frameworks/Libraries/Embedded Content with Embed checked. For older OS (iOS 13/14), self-build from the bundled Swift Package source.
- The 0.5.3 iOS native facade includes 0x64 firmware-version all-zero fallback to DIS (`source` field), firmware URL query, watchdog headroom and reconnect disconnect suppression. The 0.5.3 Token chain fix applies only to the UTS shared layer; the iOS native facade already has its own timeout and is unaffected.

> **Device identity**: on iOS, `deviceId` is a system UUID, not a MAC address; cloud binding needs the real MAC, sourced by the host.

## 3. HarmonyOS NEXT (HAR)

**Package**: `v19-ring-sdk-harmony-0.5.6` (bytecode HAR + bilingual docs + config templates + minimal example).

- Bytecode HAR (`.abc` + `.d.ets` declarations), no implementation source. The 0.5.6 HAR was rebuilt with DevEco hvigor `assembleHar` (HAR SHA256 `10b44a5fa898c62cf295f85f9dfde1292be9fcc49046db78ac2ad14584695900`); bytecode scan hits `WRITE_BUSY` / `cancelWrite` / `get-token-sdk` / `API_TIMEOUT`, confirming the 0.5.6 write-busy clear-slot fix and earlier Token fixes are present.
- Declare a `file:` dependency in `oh-package.json5`.
- Declare `ohos.permission.ACCESS_BLUETOOTH` and `INTERNET` in `module.json5`; the host must still dynamically request Bluetooth permission before calling the SDK.
- Build and device-verify in DevEco Studio; the automated gate marks HAR as SKIP, never as a false pass.

## 4. uni-app x (UTS plugin)

- Place in `uni_modules/v19-ring-sdk`, configure `ring-config.json`.
- Android / iOS require a **custom debug base** built in HBuilderX (the standard base has no native plugins).
- HarmonyOS builds a HAP through the current HBuilderX Harmony entry.
- Permission helper: `requestRingPermissions()` must be called in a foreground Activity.
- One UTS source covers Android / iOS / HarmonyOS with consistent cross-platform behaviour.

## 5. Classic uni-app (JavaScript SDK)

- Shares the protocol and session layer with the UTS plugin; source delivery.
- For Vue 3 App targets; also needs a custom base for native Bluetooth.

## 6. Node.js backend (`server-sdk`)

```js
const { RingChannelClient, encryptRsa } = require('./server-sdk/index.cjs')
const client = new RingChannelClient({
  accessKey, accessSecret, appName, apiBaseUrl, userPublicKey, channelPublicKey
})
await client.loginChannel()
const r = await client.query('heartRate', { phonenumber, devTimeStart, devTimeEnd, lastVersion: '0' })
```

- Node.js 18+; credentials injected via constructor config, no env vars, no disk writes, no automatic retry.
- See [06 Cloud HTTP API](06-cloud-api.md) for details.

## 7. Platform capability matrix

| Capability | Android | iOS | Harmony | uni-app x |
| --- | --- | --- | --- | --- |
| Scan / connect / reconnect | ✅ | ✅ | ✅ | ✅ |
| Green light stream | ✅ | ✅ | ✅ | ✅ |
| Glucose collection | ✅ | ✅ | ✅ | ✅ |
| OSA realtime stream | ✅ | ✅ | ✅ | ✅ |
| Red/infrared light (firmware ≥01.08.06) | ✅ | ✅ | ✅ | ✅ |
| Connection priority | ✅ | No-op | No-op | No-op |
| Enable Bluetooth request | System prompt | Open Settings | Platform-dependent | Platform-dependent |
| Cloud upload / query | ✅ | ✅ | ✅ | ✅ |

> "No-op" means the platform has no such capability but calling it will not error. Android device verification environment and known boundaries are documented in the companion Android Demo repository at `docs-external/en/03-device-verification.md` (cross-repository document, not linked from this repo).
