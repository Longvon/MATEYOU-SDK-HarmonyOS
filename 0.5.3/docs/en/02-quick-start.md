# 02 · Quick Start

> Baseline: SDK 0.5.3 · [Index](README.md) · [中文](../zh-CN/02-quick-start.md)

This page walks through "scan → connect → read → upload" on the shortest path, using uni-app x as the example. See [07 Platform Integration](07-platform-integration.md) for other platforms.

## 1. Prerequisites

1. Obtain `appName`, `accessKey` and `accessSecret` from your channel contact. Credentials are held by the channel backend — **never hard-code them into the App**.
2. Declare and request platform permissions at runtime (Android 12+ scan/connect, Android 6–11 location; iOS Bluetooth usage description; HarmonyOS `ohos.permission.ACCESS_BLUETOOTH`).
3. Copy `uni_modules/v19-ring-sdk` and `config/ring-config.json` into your project, and build a custom base in HBuilderX (the standard base without native plugins will not work).

## 2. Minimal working code

```ts
import { createRingSdk, RingConfig, createRingCloud } from '@/uni_modules/v19-ring-sdk'

const config = new RingConfig()
// Assign fields from config/ring-config.json (UUIDs, timeouts, writeType, etc.)
const sdk = createRingSdk(config)

sdk.onDevice = (device) => console.log('device found', device.deviceId)
sdk.onPacket = (packet) => console.log('packet', packet.kind, packet.status, packet.raw)
sdk.onError = (message) => console.error('SDK error', message)

await sdk.open()                       // initialise Bluetooth adapter
await sdk.startScan(10000)             // scan for 10s; devices arrive via onDevice
await sdk.connect(deviceId)            // connect until ready (CCCD subscribed)

const packets = await sdk.request(sdk.commands.getBattery())
console.log(packets[0].values.get('percent'))

await sdk.disconnect()                 // end of business flow
await sdk.dispose()                    // final release; instance is not reusable
```

## 3. Adding cloud upload

```ts
const cloud = createRingCloud(createLongvonCloudConfig('<appName>'))
cloud.setChannelCredentials(accessKey, accessSecret)   // inject at runtime, never hard-code
cloud.setUserToken(access_token, expires_in)           // expires_in is in MINUTES

await cloud.bindDevice(actualMac)                      // on iOS, deviceId is a system UUID, not MAC
await cloud.uploadSpo2(device, [row])
cloud.clearUserToken()                                 // required on logout / user switch
```

The user token is issued by your own backend. See [03 Authentication & Credential Injection](03-authentication.md).

## 4. Three common traps

| Trap | Correct behaviour |
| --- | --- |
| `await request()` resolving means measurement succeeded | Always check `RingPacket.status` (`failure` / `notWorn` are not success) |
| Passing `expires_in` as seconds | Unit is **minutes**; passing seconds multiplies validity by 60 |
| Retrying on a stale connection after timeout | No general transaction ID in the protocol — rebuild the connection after timeout |

## 5. Minimal Android native example

```kotlin
val config = RingConfig(/* assign from config file */)
val sdk = RingSdk(config, this)
sdk.open()
sdk.startScan(10_000)
sdk.onDevice = { device -> /* choose target device */ }
sdk.connect(deviceId)
val packets = sdk.request(RingCommands.getBattery())
```

> On Android native, `open()` / scan require granted permissions; cloud calls must run on a worker thread, never on the main thread.

## 6. Next steps

- API details: [04 Facade API Reference](04-api-reference.md)
- Command bytes: [05 BLE Protocol & Commands](05-ble-protocol.md)
- Full cloud fields: [06 Cloud HTTP API](06-cloud-api.md)
- Connection failures: [09 FAQ](09-faq.md) and [08 Error Codes](08-error-codes.md)
