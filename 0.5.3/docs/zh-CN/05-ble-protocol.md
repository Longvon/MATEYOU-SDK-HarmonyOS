# 05 · BLE 协议与命令

> 基线：SDK 0.5.3 · [返回索引](README.md) · [English](../en/05-ble-protocol.md)
> 协议依据 V08 固件协议。SDK 负责帧构造与解析；宿主不直接拼 0xAA 命令。

## 1. 连接方式

SDK 通过 GATT 与戒指通讯：扫描（软件过滤广播 UUID）→ 连接 → 发现服务 → 订阅 CCCD 通知 → `ready`。MTU 在 Android 侧协商至 251，写操作走串行队列（深度 32）与 busy 重试。

| 配置项 | 默认值 | 含义 |
| --- | --- | --- |
| `serviceUuid` | Longvon 服务 UUID | GATT 服务，与广播 UUID 不同 |
| `writeCharacteristicUuid` | Longvon 写 UUID | 指令写入特征 |
| `notifyCharacteristicUuid` | Longvon 通知 UUID | 通知/指示特征 |
| `writeType` | `write` | `write` 或 `writeNoResponse`，必须与设备特征一致 |
| `maxWriteBytes` | 20 | 有效负载上限（3～20），不擅自分割命令 |
| `temperatureCommand` | 81 (0x51) | 体温命令唯一口径为 `AA 51 00`（Q5 已确认）；`0x0F` 仅为兼容旧配置保留 |
| `historyLayout` | `raw` | 历史元数据布局，待实机确认 |
| `historyLengthMode` | `payload` | 历史包长度是否含 6 字节头，待实机确认 |

> `historyLayout` / `historyLengthMode` 是显式待实机确认开关，不自动探测、不静默纠错。

## 2. 0xAA 帧结构

```
AA [CMD] [SEQ] [PAYLOAD...]
```

- 命令无 payload 时通常为 `AA XX 00`（SEQ 默认 0）。
- 响应帧、拒绝帧（`FE`）、删除回显需正确识别，避免误判为业务数据。
- 多包历史按长度切分与重组；Promise 完成只表示命令周期结束，**必须检查 `RingPacket.status`**（`failure` / `notWorn` 不算成功）。

## 3. 主要命令字

| 功能 | 命令（hex） | 工厂方法 |
| --- | --- | --- |
| 电量 | `AA 0D 00` | `RingCommands.getBattery()` |
| 固件版本 | `AA 64 00`（串码） + GATT DIS `0x2A26`（版本，Q6 回退） | `RingCommands.getFirmwareVersion()` |
| OSA 开启 | `AA EE 00` + `AA 85 01` | `startOsaRealtime()` |
| 绿光流 | 依实现 | `startGreenLight(hz)` |
| 红光/红外光开启 | `AA DA 00` | `commands.startRedInfraredLight()` |
| 红光/红外光关闭 | `AA D7 00` | `commands.stopRedInfraredLight()` |

> 完整命令表以 `RingCommands` 源码与 `docs/PROTOCOL-NOTES.md`（内部）为准。工厂类命令受 `allowFactoryCommands` 开关保护，默认关闭。

## 4. 解析规则（关键口径）

- `request()` 返回 `RingPacket[]`，字段含 `kind`、`status`、`values`、`raw`、`samples`。
- 历史帧按长度字段切分，元数据布局由 `historyLayout` / `historyLengthMode` 决定。
- **不猜测未知字节含义**；协议未给出的语义不做拆分。

## 5. 固件版本读取与 DIS 回退（Q6）

- `getFirmwareVersion()` 先发 `AA 64 00`，真机应答为 **15 字节串码 + 4 字节 0**。末尾 4 字节固件字段**不可靠**（曾返回全 0），串码编码未公开、原样透传。
- SDK 0.5.2 起：检测到 4 段固件版本全 0 时，自动直读 GATT DIS 的 `0x2A26`（Firmware Revision String），以 DIS 串作为固件版本。
- 返回值 `RingFirmwareInfo` 含 `version` / `segments` / `serial` / `source`；`source` 取值 `0x64` 或 `DIS`，用于标识版本来源。固件门禁判断以 `version` 为准。
- 经典 JS build 无 DIS 通道时保持 `0x64` 原值并标注，不做臆测回退。

## 6. 红光/红外光测量（SDK-API-2026-027）

**适用固件**：01.08.06 及以上。

| 动作 | 命令 | 门面入口 |
| --- | --- | --- |
| 开启 | `AA DA 00` | `sdk.startRedInfraredLight(firmwareVersion?)` |
| 关闭 | `AA D7 00` | `sdk.stopRedInfraredLight()` |

- **版本门槛**：门面层校验固件 ≥ `01.08.06`（常量 `RED_INFRARED_MIN_FIRMWARE`）。低于门槛或版本串非法抛 `FIRMWARE_TOO_OLD_FOR_RED_INFRARED`，写命令前拒绝，不向旧戒指写入未知协议。
- **返回格式**：不带 AA 头的 4 字节样本裸流，每 4 字节按**小端 u32** 解析为一个样本（`kind='redInfraredLight'`）。末字节是 24 位 ADC 值的高位字节，**不是通道标志**。固件方已确认该功能为**红光/红外双通道**（Q9，2026-12-09），但 4 字节内的通道区分规则尚未给出；SDK 暂按小端 u32 原值透传，**不做通道拆分**，待固件方提供权威字段定义后再以独立变更补充。
- **长度校验**：长度必须是 4 的倍数；空包、非 4 倍数、超过 200 字节一律拒绝（`INVALID_RED_INFRARED_PACKET_LENGTH`）。
- **独占会话**：红光流与绿光流、血糖流、普通 `request()` 共用通知通道，开启期间互相拒绝；直接 `request(AA DA 00)` 被拒（`USE_START_RED_INFRARED_LIGHT`）。
- **停止后重连**：关闭时写出 `AA D7 00` 后结束流，**宿主需断开重连**才能采其它数据，避免裸流样本被误识别为控制响应。

```ts
const version = await sdk.getFirmwareVersion()
sdk.onPacket = packet => {
  if (packet.kind === 'redInfraredLight') console.log(packet.samples) // 小端 u32 序列
}
await sdk.startRedInfraredLight(version.version)  // 传入版本避免重复读取
// ... 采集 ...
await sdk.stopRedInfraredLight()
await sdk.disconnect()                             // 显式断连，重连后再做其它测量
```

## 7. 超时与重连

- 协议无通用事务 ID；**超时后必须重建连接**，不能在失效连接上重试。
- 自动重连仅 `ready` 态被动断连触发（默认 3 次，指数退避 ±25% 抖动）。
- 主动 `disconnect()` 不会触发自动重连。
