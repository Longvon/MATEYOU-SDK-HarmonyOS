# 05 · BLE Protocol & Commands

> Baseline: SDK 0.5.2 · [Index](README.md) · [中文](../zh-CN/05-ble-protocol.md)
> Protocol based on V08 firmware. The SDK builds and parses frames; the host must not craft 0xAA commands directly.

## 1. Connection

The SDK communicates over GATT: scan (software filter on advertising UUID) → connect → discover services → subscribe to CCCD notifications → `ready`. MTU is negotiated up to 251 on Android; writes go through a serial queue (depth 32) with busy retry.

| Config | Default | Meaning |
| --- | --- | --- |
| `serviceUuid` | Longvon service UUID | GATT service, different from advertising UUID |
| `writeCharacteristicUuid` | Longvon write UUID | Command write characteristic |
| `notifyCharacteristicUuid` | Longvon notify UUID | Notification / indication characteristic |
| `writeType` | `write` | `write` or `writeNoResponse`, must match device characteristic |
| `maxWriteBytes` | 20 | Payload limit (3–20); commands are not split arbitrarily |
| `temperatureCommand` | 81 (0x51) | The only temperature-command spec is `AA 51 00` (Q5 confirmed); `0x0F` is retained only for legacy config compatibility |
| `historyLayout` | `raw` | History metadata layout, pending device verification |
| `historyLengthMode` | `payload` | Whether history length includes a 6-byte header, pending device verification |

> `historyLayout` / `historyLengthMode` are explicit pending-verification switches — no auto-detection, no silent correction.

## 2. 0xAA frame structure

```
AA [CMD] [SEQ] [PAYLOAD...]
```

- Commands with no payload are typically `AA XX 00` (SEQ defaults to 0).
- Response frames, rejection frames (`FE`) and delete echoes must be recognised correctly to avoid misclassifying them as business data.
- Multi-packet history is split and reassembled by length. Promise resolution only means the command cycle ended — **always check `RingPacket.status`** (`failure` / `notWorn` are not success).

## 3. Primary command bytes

| Function | Command (hex) | Factory method |
| --- | --- | --- |
| Battery | `AA 0D 00` | `RingCommands.getBattery()` |
| Firmware version | `AA 64 00` (serial) + GATT DIS `0x2A26` (version, Q6 fallback) | `RingCommands.getFirmwareVersion()` |
| OSA start | `AA EE 00` + `AA 85 01` | `startOsaRealtime()` |
| Green light stream | Per implementation | `startGreenLight(hz)` |
| Red/infrared light start | `AA DA 00` | `commands.startRedInfraredLight()` |
| Red/infrared light stop | `AA D7 00` | `commands.stopRedInfraredLight()` |

> The full command table follows `RingCommands` source and internal `docs/PROTOCOL-NOTES.md`. Factory commands are gated by `allowFactoryCommands` (off by default).

## 4. Parsing rules (key facts)

- `request()` returns `RingPacket[]` with fields `kind`, `status`, `values`, `raw`, `samples`.
- History frames are split by the length field; metadata layout is determined by `historyLayout` / `historyLengthMode`.
- **Never guess unknown byte semantics**; the SDK does not split fields the firmware has not defined.

## 5. Firmware version read & DIS fallback (Q6)

- `getFirmwareVersion()` first sends `AA 64 00`; on device the response is **15-byte serial + 4 zero bytes**. The trailing 4-byte firmware field is **unreliable** (it has returned all zeros); the serial encoding is unpublished and passed through as-is.
- Since SDK 0.5.2: when all 4 firmware segments are zero, the SDK reads GATT DIS `0x2A26` (Firmware Revision String) directly and uses the DIS string as the firmware version.
- The returned `RingFirmwareInfo` has `version` / `segments` / `serial` / `source`; `source` is either `0x64` or `DIS`, marking the version origin. Use `version` for the firmware gate.
- The classic JS build has no DIS channel and keeps the original `0x64` value with an annotation — no speculative fallback.

## 6. Red/infrared light measurement (SDK-API-2026-027)

**Supported firmware**: 01.08.06 and above.

| Action | Command | Facade entry |
| --- | --- | --- |
| Start | `AA DA 00` | `sdk.startRedInfraredLight(firmwareVersion?)` |
| Stop | `AA D7 00` | `sdk.stopRedInfraredLight()` |

- **Firmware gate**: the facade checks firmware ≥ `01.08.06` (constant `RED_INFRARED_MIN_FIRMWARE`). Below the gate or with an invalid version string, it throws `FIRMWARE_TOO_OLD_FOR_RED_INFRARED` **before writing anything** — no unknown protocol is written to older rings.
- **Data format**: raw 4-byte samples without an AA header; each 4 bytes is parsed as one **little-endian u32** sample (`kind='redInfraredLight'`). The last byte is the high byte of a 24-bit ADC value, **not a channel flag**. The firmware vendor has confirmed a **dual-channel** red/infrared design (Q9, 2026-12-09), but the per-4-byte channel distinction rule is not yet provided; the SDK passes the little-endian u32 value through unchanged and **does not split channels** until the firmware vendor supplies the authoritative field definition.
- **Length validation**: length must be a multiple of 4; empty packets, non-multiples and packets over 200 bytes are rejected (`INVALID_RED_INFRARED_PACKET_LENGTH`).
- **Exclusive session**: red/infrared shares the notification channel with green light, glucose and regular `request()`; starting one rejects the others. Calling `request(AA DA 00)` directly is rejected (`USE_START_RED_INFRARED_LIGHT`).
- **Reconnect after stop**: stopping writes `AA D7 00` then ends the stream; **the host must disconnect and reconnect** before other measurements so raw samples are not mistaken for control responses.

```ts
const version = await sdk.getFirmwareVersion()
sdk.onPacket = packet => {
  if (packet.kind === 'redInfraredLight') console.log(packet.samples) // little-endian u32 sequence
}
await sdk.startRedInfraredLight(version.version)  // pass version to avoid a second read
// ... collect ...
await sdk.stopRedInfraredLight()
await sdk.disconnect()                             // explicit disconnect, then reconnect
```

## 7. Timeout & reconnect

- The protocol has no general transaction ID; **rebuild the connection after a timeout** — never retry on a stale connection.
- Auto-reconnect triggers only on passive disconnect from `ready` (3 attempts by default, exponential backoff with ±25% jitter).
- An explicit `disconnect()` does not trigger auto-reconnect.
