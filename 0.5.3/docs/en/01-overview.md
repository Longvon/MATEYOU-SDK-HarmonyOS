# 01 · Overview & Delivery Formats

> Baseline: SDK 0.5.3 · [Index](README.md) · [中文](../zh-CN/01-overview.md)

## 1. What is it

MATEYOU-SDK is a Bluetooth ring access SDK for channel partners and OEM customers, based on the V08 firmware protocol. It consolidates protocol, session, transport and cloud upload into one core source tree, then generates per-platform artifacts, keeping cross-platform behaviour consistent.

**Core architecture constraint**: the SDK contains functional code only; authorization is provided externally by the host App. The SDK ships with **no real credentials**, and never persists, logs or echoes them.

## 2. Four capability layers

| Layer | Components | Responsibility | Out of scope |
| --- | --- | --- | --- |
| 1. Device connection | `RingSdk` facade, `RingDriver`, `RingBle` | Bluetooth state / scan / connect / GATT subscribe / chunked write / disconnect | No account login, no cloud upload |
| 2. Protocol session | `RingSession`, `RingHistoryFramer`, `RingCommands` | Command queue, response matching, multi-packet reassembly, timeout & generation isolation | No automatic retry, no guessing unknown bytes |
| 3. Cloud upload | `RingCloudClient`, `createRingCloud` | Token management, bind/unbind, six data uploads, firmware path, module switches | Does not use 0xAA commands |
| 4. Server query | `RingChannelClient` in `server-sdk` (Node.js 18+) | Channel login, user token, nine algorithm-result queries | No env vars, no disk writes, no automatic retry |

## 3. Capability summary

| Category | Capabilities |
| --- | --- |
| Connection | Bluetooth state query/request, scan, connect, disconnect, auto-reconnect (default on), remove system pairing, firmware version read |
| Measurement | Heart rate, SpO2, temperature, HRV, respiration rate, wear state, 3-axis accelerometer, quick check, OSA continuous monitoring |
| Raw streams | Green light (25/50/100 Hz), blood glucose raw collection, red/infrared light (firmware ≥ 01.08.06) |
| History | Six history types "read → parse → upload → delete" (delete only when `code=200`) |
| Cloud | Bind/unbind, six data uploads, firmware package URL query, module switch query |
| Server | Channel login, user token, nine health-data algorithm queries (paginated) |
| Observability | Structured logging `setLogSink` / `logEvent`, automatic redaction of sensitive fields |

## 4. Delivery formats

| Package | Platform | Source included | Integration |
| --- | --- | --- | --- |
| `v19-ring-sdk-android-0.5.3` | Android (minSdk 23) | No | AAR binary + bilingual docs (zh-CN / en); `implementation(files("libs/v19-ring-sdk-0.5.3.aar"))` |
| `v19-ring-sdk-harmony-0.5.3` | HarmonyOS NEXT (API 23 / 6.1) | No (bytecode `.abc` + `.d.ets`) | Bytecode HAR + bilingual docs; `file:` dependency in `oh-package.json5` |
| `v19-ring-sdk-ios-0.5.3` | iOS 15+ (binary) / iOS 13+ (source) | Source / binary | XCFramework binary (device arm64 + simulator arm64/x86_64) + bilingual docs; drop into Xcode. Use Swift Package source for older OS |
| uni-app x UTS plugin | Android / iOS / HarmonyOS | **Yes** | Place in `uni_modules`, build custom base with HBuilderX |
| Node.js `server-sdk` | Node.js 18+ | Yes | Copy into backend project |

> **uni-app x note**: DCloud UTS plugins are distributed as source and compiled to native binaries by the host HBuilderX at build time. A "source-free uni-app x plugin" is therefore impossible. If source-free delivery is required, use the native AAR / XCFramework instead.

## 5. SDK vs host responsibilities

| SDK handles | Host App handles |
| --- | --- |
| BLE state / scan / connect / reconnect, GATT subscribe & chunked write | Platform permission requests, device selection UI |
| 0xAA frame build & parse, command factory, session queue & generation isolation | Holding user identity and credentials, RSA encryption, secure token storage & injection |
| History multi-packet reassembly, green light / glucose / OSA / red-infrared orchestration | Module switch table injection, DFU flashing & progress UI |
| Cloud bind / upload / query, log redaction | Algorithm result queries (via Node backend `server-sdk`) |

**Three unbind operations are not equivalent**: device `unbind` command / cloud `unbindDevice()` / system pairing `removePairing()`. Recommended order: cloud unbind → `disconnect()` → remove system pairing.

## 6. Explicitly out of scope

- Actual DFU download and flashing (only firmware package URL query is provided)
- Algorithm results such as blood glucose concentration or sleep staging (use server-side queries)
- Account registration (use host backend)
- Inventing protocol semantics for unknown bytes
