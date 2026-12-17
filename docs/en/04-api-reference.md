# 04 · Facade API Reference

> Baseline: SDK 0.5.8 · [Index](README.md) · [中文](../zh-CN/04-api-reference.md)
> Source of truth: `uni_modules/v19-ring-sdk/utssdk/`, `native/{android,ios,harmony}/`, `server-sdk/`. Signatures follow the code.

## 1. `RingSdk` facade — connection & lifecycle

| Method | Description | Key constraint |
| --- | --- | --- |
| `open()` | Initialise Bluetooth adapter | Permissions requested by host in advance; does not auto-scan |
| `getBluetoothState()` | Query system Bluetooth `on`/`off`/`unsupported`/`unknown` | Separate from `open()` (SDK-API-2026-016) |
| `requestEnableBluetooth()` | Request enabling Bluetooth | Android needs foreground Activity; iOS falls back to Settings |
| `onBluetoothStateChange()` / `offBluetoothStateChange()` | Subscribe / unsubscribe Bluetooth state | Single listener overwritten; immediate callback on registration |
| `startScan(durationMs=10000)` / `stopScan()` | Scan (`onDevice` callback) / stop | 1000–60000 ms |
| `connect(deviceId)` | Stop scan → discover services → subscribe → ready | Generation check blocks late callbacks |
| `disconnect()` / `cancelReconnect()` | Disconnect / cancel auto-reconnect | Can `connect()` again; instance not destroyed |
| `request(bytes)` | Send command, return `RingPacket[]` | Serial queue ≤32; **Promise resolution ≠ business success — check status** |
| `removePairing(mac)` | Remove system Bluetooth pairing | ≠ cloud unbind; order: cloud unbind → disconnect → removePairing |
| `getFirmwareVersion()` | Read firmware `RingFirmwareInfo` (`version`/`segments`/`serial`/`source`) | Sends `AA 64 00` first; auto-falls back to GATT DIS `0x2A26` when firmware segments are all zero; `source` marks `0x64`/`DIS` — see [05 BLE Protocol](05-ble-protocol.md) §5 |
| `getDeviceInfoStrings()` | Read all GATT DIS version strings (firmware/hardware/software) | Different from the DIS fallback channel inside `getFirmwareVersion()`; do not mix |
| `setConnectionPriority(level)` | BLE connection priority | `HIGH`/`BALANCED`/`LOW_POWER`; Android only, no-op elsewhere |
| `getRealtimeSnapshot()` | Synchronously get latest realtime frame | No command sent; returns null when disconnected |
| `dispose()` | Final release | Instance is not reusable afterwards |

**Callback properties**: `onDevice`, `onPacket`, `onState`, `onError`, `onBluetoothStateChange`.

**Auto-reconnect**: on by default (`autoReconnect=true`, `reconnectMaxAttempts=3`, since 0.3.11); triggered only by passive disconnect from `ready`. Subscribe `onReconnectState` for UI display.

## 2. Measurement & advanced collection

| Method | Description | Key constraint |
| --- | --- | --- |
| `RingCommands.*` | Command factories (heart rate, SpO2, temperature, battery, HRV, respiration, wear state, accelerometer, quick check, history, OSA, green light, glucose, PPG, etc.) | Factory commands gated by `allowFactoryCommands` |
| `collectBloodGlucose(timeoutMs=300000)` / `stopBloodGlucoseCollect()` | Raw glucose collection (180 features) | Raw orchestration only, **no concentration calculation**; rejects other requests during collection; reconnect after stop |
| `startGreenLight(hz)` / `stopGreenLight()` | Green light raw stream | 25/50/100 Hz only; disconnect & reconnect after stop |
| `startOsaRealtime(durationMs)` / `stopOsaRealtime()` | OSA continuous monitoring | `AA EE 00` + `AA 85 01`; auto-stops after 10 hours by default |
| `onOsaRealtimeData` / `onOsaRealtimeEnd` | OSA realtime samples / end callback | ~1s throttle, immediate first frame |
| `startRedInfraredLight(firmwareVersion?)` / `stopRedInfraredLight()` | Red/infrared light stream (new in 0.5.0) | Firmware ≥ 01.08.06; exclusive session; reconnect after stop — see [05 BLE Protocol](05-ble-protocol.md) §6 |
| `readHistoryDetail` / `RingHistoryFramer` | Local history read & multi-packet reassembly | `historyLayout` / `historyLengthMode` are pending device verification |
| `setModuleSwitch` / `getModuleSwitch` | Device / cloud module switches | Cloud switches injected by App from backend |

## 3. `RingCloudClient` — cloud upload & device management

| Method | Description |
| --- | --- |
| `setChannelCredentials(ak, as)` / `hasChannelCredentials()` | Channel credential injection / check (UTS/JS/Harmony) |
| `setUserToken()` / `clearUserToken()` / `authorize(provider, force?)` | User Token management. Since 0.5.3 concurrent `authorize()` calls share one Token exchange (single-flight); `force=true` starts a new request and invalidates the in-flight one (account switching) |
| `bindDevice(mac)` / `unbindDevice(mac)` | Cloud bind / unbind (≠ device unbind command) |
| `uploadBase()` / `uploadSpo2()` / `uploadTemperature()` / `uploadSteps()` / `uploadOsa()` | Health data uploads (batch) |
| `getFirmwareDownloadPath(deviceMac, versionNum)` | Query firmware package URL: `devMac` in Header, `versionNum` only in Body (query only, no DFU flashing) |
| `getModuleSwitch()` / `isModuleEnabled()` | Cloud module switch query |

## 4. `RingAuthClient` & `RingChannelClient`

| Class / method | Description |
| --- | --- |
| `RingAuthClient.getUserToken(username, ak, as)` | Public single method (0.5.0): plaintext username + channel credentials, password built in, RSA encryption inside SDK |
| `RingAuthClient.getChannelToken(encryptedUsername, encryptedPassword, ak, as)` | Channel token |
| `RingChannelClient.login(u, p, ak, as)` / `query(kind, params)` (mobile) | Channel login + nine health result queries; `kind` uses path vocabulary `hr-data` / `temp-data` / … |
| `server-sdk.RingChannelClient` (Node backend) | `getUserToken` / `loginChannel` / `query`; credentials injected via constructor config |

> **Nine query `kind` names**: Node `server-sdk` uses full names `heartRate` / `temperature` / `spo2` / `steps` / `sleep` / `stress` / `osa` / `momentum` / `rri`; the same-named mobile client uses path vocabulary `hr-data` / `temp-data` / `spo2-data` / `step-data` / `sleep-data` / `stress-data` / `osa-data` / `momentum-one-minute-data` / `rri-ten-minute-data`. **Do not mix the two.**

## 5. `RingHistorySync`

`run(kinds, options, progress)`: six history types (temperature / SpO2 / activity / sleep base / RRI / OSA) read → parse → upload → **delete device history only when `code=200`**, preventing data loss on upload failure.

## 6. DFU (limited support)

The SDK provides only `getFirmwareDownloadPath()`, `downloadFirmwareFile()` and `fetchFirmwareForDfu()`; **actual flashing, foreground service and progress UI are the host's responsibility**.

## 7. Pure utility functions

`sleepBaseFromContinuousHistory()` (projects continuous history frames into sleep-base samples, explicit call required), `skinToBodyTemperature()`, `isMeasurementError()`, `parseFirmwareInfo()`, `firmwareVersionAtLeast()` (firmware version comparison), etc.
