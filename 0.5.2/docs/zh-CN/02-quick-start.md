# 02 · 快速开始

> 基线：SDK 0.5.2 · [返回索引](README.md) · [English](../en/02-quick-start.md)

本文用最短路径跑通「扫描 → 连接 → 读取 → 上传」。以 uni-app x 为例，其他端见 [07 平台集成](07-platform-integration.md)。

## 1. 前置条件

1. 从渠道方获得 `appName`、`accessKey`、`accessSecret`（凭证由渠道后台持有，**不要硬编码进 App**）。
2. 完成平台权限声明与运行时申请（Android 12+ 扫描/连接权限，Android 6~11 定位权限；iOS 蓝牙用途说明；鸿蒙 `ohos.permission.ACCESS_BLUETOOTH`）。
3. 将 `uni_modules/v19-ring-sdk` 与 `config/ring-config.json` 复制到工程，HBuilderX 制作自定义基座（含原生插件的标准基座不可用）。

## 2. 最小可用代码

```ts
import { createRingSdk, RingConfig, createRingCloud } from '@/uni_modules/v19-ring-sdk'

const config = new RingConfig()
// 从 config/ring-config.json 逐字段赋值（UUID、超时、writeType 等）
const sdk = createRingSdk(config)

sdk.onDevice = (device) => console.log('发现设备', device.deviceId)
sdk.onPacket = (packet) => console.log('收到包', packet.kind, packet.status, packet.raw)
sdk.onError = (message) => console.error('SDK 错误', message)

await sdk.open()                       // 初始化蓝牙适配器
await sdk.startScan(10000)             // 扫描 10 秒，设备从 onDevice 回调获得
await sdk.connect(deviceId)            // 连接至 ready（CCCD 订阅成功）

const packets = await sdk.request(sdk.commands.getBattery())
console.log(packets[0].values.get('percent'))

await sdk.disconnect()                 // 业务结束
await sdk.dispose()                    // 最终释放，实例不可复用
```

## 3. 加上云端上传

```ts
const cloud = createRingCloud(createLongvonCloudConfig('<appName>'))
cloud.setChannelCredentials(accessKey, accessSecret)   // 运行时注入，禁止硬编码
cloud.setUserToken(access_token, expires_in)           // expires_in 单位【分钟】

await cloud.bindDevice(actualMac)                      // iOS 的 deviceId 是系统 UUID，不是 MAC
await cloud.uploadSpo2(device, [row])
cloud.clearUserToken()                                 // 退出登录/切换用户必须调用
```

用户 Token 由宿主后台换取后下发，换取方式见 [03 授权与凭据注入](03-authentication.md)。

## 4. 三个高频陷阱

| 陷阱 | 正确做法 |
| --- | --- |
| `await request()` 成功就等于测量成功 | 必须检查 `RingPacket.status`（`failure` / `notWorn` 不算成功） |
| `expires_in` 当秒传 | 单位是**分钟**，传秒会把有效期放大 60 倍 |
| 超时后继续用旧连接重试 | 协议无通用事务 ID，超时后必须重建连接 |

## 5. Android 原生最小示例

```kotlin
val config = RingConfig(/* 从配置文件赋值 */)
val sdk = RingSdk(config, this)
sdk.open()
sdk.startScan(10_000)
sdk.onDevice = { device -> /* 选择目标设备 */ }
sdk.connect(deviceId)
val packets = sdk.request(RingCommands.getBattery())
```

> Android 原生 `open()` / 扫描须在权限已授予后进行；网络与云端调用须在工作线程执行，不要阻塞主线程。

## 6. 下一步

- 需要理解每个 API：读 [04 门面 API 参考](04-api-reference.md)
- 需要查命令字节：读 [05 BLE 协议与命令](05-ble-protocol.md)
- 需要完整的云端字段：读 [06 云端 HTTP 接口](06-cloud-api.md)
- 连接失败：先读 [09 FAQ](09-faq.md) 与 [08 错误码](08-error-codes.md)
