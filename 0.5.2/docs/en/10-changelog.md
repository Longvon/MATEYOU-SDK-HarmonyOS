# 10 · Changelog Summary

> Baseline: SDK 0.5.2 · [Index](README.md) · [中文](../zh-CN/10-changelog.md)
> Only integrator-visible changes are listed here.

## 0.5.2 (2026-12-10)

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| Firmware upgrade URL query contract (vendor supplement): `getFirmwareDownloadPath(deviceMac, versionNum)` now sends `devMac` in the Header and only `versionNum` in the Body (the old signature sent an extra `hardwareVersion` and no `devMac`). iOS now implements this API as well | All | Pass the device MAC and firmware version; `devMac` uniquely identifies a device when several share a version; an empty `firmwareUrl` means no package is available |
| Firmware version read auto-fallback (Q6): `AA 64 00` returns "serial + 4 zero bytes" on device; trailing firmware field is unreliable. When all 4 segments are zero, the SDK reads GATT DIS `0x2A26` directly | All | No code change; `getFirmwareVersion()` result gains a `source` field (`0x64` / `DIS`). Treat the `source='DIS'` value as the firmware version |
| Return type adds `RingFirmwareInfo`: `version` / `segments` / `serial` / `source` | All | Serial still comes from `0x64`; read the version from `version`. Classic JS build without a DIS channel keeps the original value and marks it |

## 0.5.1 (2026-12-10)

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| RRI base-data validation tightened (Q2): `baseDataRecord` type=5 accepts only a **single integer string per sample** (e.g. `800`); comma-separated values are rejected | All | Submit RRI as single integers; comma-separated strings return `INVALID_BASE_SAMPLE` |

## 0.5.0 (2026-12-08)

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| New red/infrared light measurement protocol (SDK-API-2026-027) | All | Firmware ≥ 01.08.06; call `startRedInfraredLight()` / `stopRedInfraredLight()`, reconnect after stop |
| Raw stream parsed as little-endian u32 per 4 bytes, `kind='redInfraredLight'` | All | Read the `samples` array; no channel split or unit conversion |
| Firmware gate: reject before writing below 01.08.06 | All | Upgrade ring firmware; error `FIRMWARE_TOO_OLD_FOR_RED_INFRARED` |
| Android AAR facade exposes new methods | Android | Replace AAR with 0.5.0 |

## 0.4.9 (2026-12-08)

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| Protocol source baseline (0.4.9 is the source baseline for red/infrared; 0.5.0 is the device-verified delivery) | All | None |

## 0.4.8 (2026-12-04)

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| Android native queued-task failure callbacks completed, eliminating permanently pending Promises | Android | Upgrade AAR |
| `wasReady` guard added to passive reconnect; no longer reconnects to the old device after a failed switch | Android | No code change |
| iOS write watchdog gains 2500ms margin; a single failure during auto-reconnect no longer reports `disconnected` | iOS | No code change |

## 0.4.7 (2026-12-04)

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| Native Android / iOS `RingCloud` constructor requires `accessKey` / `accessSecret` (SDK-API-2026-023) | Android / iOS | Read from secure storage and pass to constructor; never hard-code |
| `0xEC` accepts 3/4-byte frames, adds read-only `queryOsaMode()` | All | No code change |
| `CONNECTING` state reported only once | All | UI de-duplication can be simplified |

## 0.4.6 / 0.4.5

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| iOS native facade `softFail()` disconnect fix (timeout/dirty frames become soft failures) | iOS | Upgrade source / XCFramework |
| iOS `0x5C` respiration long-measurement timeout completed | iOS | No code change |

## 0.4.4 / 0.4.3

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| Rejection-frame misclassification fix, write-cancel linkage, Swift deletion whitelist, Harmony HAR gate entry | All | Upgrade corresponding artifacts |
| Bluetooth switch APIs aligned across platforms: `getBluetoothState` / `requestEnableBluetooth` / state listeners (SDK-API-2026-016) | All | Can wire a separate Bluetooth switch UI |

## 0.4.2 / 0.4.1 / 0.4.0

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| Fixed auto-reconnect backoff chain truncated by disconnect cleanup after write failure | All | No code change |
| Structured logging `setLogSink` / `logEvent` with sensitive-field redaction (SDK-API-2026-015) | All | Can wire into host log window |
| Full alignment with legacy Longvon SDK: history read→upload→delete orchestration, two-stage glucose, DFU front-end, OEM multi-tenancy, device-name whitelist | All | OEM scenarios must configure `appName` |

## Breaking changes

| Version | Change | Migration |
| --- | --- | --- |
| 0.4.7 | `RingCloud` constructor gains mandatory credential parameters | Pass `accessKey` / `accessSecret` at construction |
| SDK-API-2026-026 | `getUserToken` becomes a public single method (plaintext username + channel credentials) | Legacy four-argument ciphertext method renamed `getUserTokenEncrypted()`; use the single method for new integrations |
| 0.5.0 | Red/infrared light must go through facade methods, raw `request(AA DA 00)` rejected | Use `startRedInfraredLight()` |
