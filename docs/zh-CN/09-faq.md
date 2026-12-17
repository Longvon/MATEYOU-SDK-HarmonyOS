# 09 · 常见问题

> 基线：SDK 0.5.8 · [返回索引](README.md) · [English](../en/09-faq.md)

## 连接类

**Q：扫描不到戒指？**
检查系统蓝牙开关、平台权限（Android 12+ 扫描/连接权限、Android 6~11 定位权限且定位服务开启）、`config/ring-config.json` 的广播 UUID 是否正确。华为机型需软件过滤，SDK 已实现。

**Q：连接后马上断开？**
确认 CCCD 订阅是否成功（ready 边界）；检查戒指是否被其他 App 或系统设置占用。自动重连仅 `ready` 态被动断连触发，主动 `disconnect()` 不触发。

**Q：超时后能否直接重试？**
不能。协议无通用事务 ID，超时后必须在失效连接上 `disconnect()` 再重建，否则响应与请求错配。

**Q：iOS 上 `deviceId` 是 MAC 吗？**
不是。iOS 的 `deviceId` 是系统 UUID；云端绑定需要实际 MAC，来源由宿主确认（可由设备返回或线下录入）。

## 权限类

**Q：`getBluetoothState()` 返回 off，能打开吗？**
Android 需前台 Activity 调 `requestEnableBluetooth()`（系统授权框）；iOS 无公开接口，降级跳系统设置页，返回只表示「已跳转」。

**Q：鸿蒙需要哪些权限？**
`module.json5` 声明 `ohos.permission.ACCESS_BLUETOOTH` 与 `INTERNET`，并在运行时动态申请蓝牙权限。

## 授权类

**Q：`accessKey` / `accessSecret` 放哪里？**
只放渠道后台，绝不下发 App。App 侧只持有用户 Token（内存）并注入 SDK。0.4.7 起 Android/iOS 原生 `RingCloud` 构造必填这两个值。

**Q：`expires_in` 是秒还是分钟？**
分钟。代码按 `Date.now() + expiresInMinutes * 60000` 计算。传秒会把有效期放大 60 倍，过期后仍被判有效。

**Q：用户 Token 和渠道 Token 能混用吗？**
不能。用户 Token 用于 App 绑定/上传；渠道 Token 用于后台查询九类算法结果。两者获取接口不同、过期处理不同。

**Q：`getUserToken` 的密码怎么传？**
不需要传。对外单方法 `getUserToken(username, accessKey, accessSecret)` 中用户名明文由客户传入，密码为 SDK 内置固定值，SDK 内部按 RSA/PKCS#1 v1.5 加密。旧四参数密文方法改名 `getUserTokenEncrypted()` 兼容保留。

**Q：取 Token 偶发报「凭证超时 / 建立云端凭证超时」？**
0.5.2 及以前有两个成因：① Token 请求**不重试**，一次弱网抖动即整体失败；② SDK **自身没有超时**，只把 `timeoutMs` 作为第 4 个参数传给宿主 `RingHttpPost`，宿主忽略该参数时请求会永久挂起，直到宿主外层兜底计时器触发——此时报错与真实网络状况无关。**0.5.3 起**：SDK 内置超时兜底（抛 `API_TIMEOUT`）并对传输层失败默认重试 2 次。若升级后仍出现，请确认宿主兜底阈值大于 `timeoutMs × (tokenRetries + 1)` + 退避（默认约 46 秒）。

**Q：可以并发调用 `authorize()` 吗？**
可以。0.5.3 起并发调用共享同一次换 Token（单飞）。0.5.2 及以前每个并发调用都会先 `clearUserToken()`，先发的那次必然抛 `AUTHORIZATION_SUPERSEDED`——宿主若把它统一映射为「凭证超时」，现象就是偶发失败。换账号请串行：先 `clearUserToken()` 再 `authorize()`，或用 `authorize(provider, true)`。

## 数据与协议类

**Q：`request()` 返回成功但测量值无效？**
Promise 完成 ≠ 业务成功。必须检查 `RingPacket.status`，`failure` / `notWorn` 不算成功。

**Q：上传成功但设备历史还在？**
设计如此。仅当云端返回 `code=200` 才删除设备历史，避免上传失败导致数据丢失。

**Q：九类查询的 `kind` 用全称还是路径词？**
Node `server-sdk` 用全称（`heartRate` 等），移动端 `RingChannelClient` 用路径词表（`hr-data` 等），两者不可混用。详见 [06 云端 HTTP 接口](06-cloud-api.md) §4。

**Q：红光/红外光为什么被拒？**
三个原因：① 固件 < 01.08.06（抛 `FIRMWARE_TOO_OLD_FOR_RED_INFRARED`）；② 与其他流互斥或命令队列在途（`NOT_READY_OR_BUSY`）；③ 直接 `request(AA DA 00)`（应用 `startRedInfraredLight()`）。详见 [05 BLE 协议](05-ble-protocol.md) §5。

**Q：红光/红外光的两个通道怎么拆？**
固件未提供通道语义。SDK 只按 4 字节小端 u32 透传样本，末字节是 24 位 ADC 高位字节，**不是通道标志**，不做双通道拆分、不做单位换算。

**Q：停止红光/红外光后为什么要重连？**
关闭写出 `AA D7 00` 后裸流可能仍有残留，重连可避免样本被误识别为控制响应。

## 双端类

**Q：uni-app x 用标准基座能调蓝牙吗？**
不能。含原生插件须 HBuilderX 制作自定义调试基座；鸿蒙按当前版本鸿蒙入口构建 HAP。

**Q：能否提供无源码的 uni-app x 插件？**
不能。DCloud UTS 插件以源码分发、宿主打包时编译为原生二进制，这是平台机制。若要求无源码，改用原生 AAR / XCFramework。
