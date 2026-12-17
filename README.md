# V19 Ring SDK · HarmonyOS NEXT Channel Delivery 0.5.8

> SDK **0.5.8** · Delivery date: 2026-12-17
> For channel App developers, integrators and QA teams.
> 中文版本：[README.zh-CN.md](README.zh-CN.md)

This package contains the HarmonyOS NEXT SDK **bytecode HAR (.abc + .d.ets, no implementation source)**, config templates,
a minimal integration example and **bilingual integration docs**.
Credentials (`accessKey` / `accessSecret`) are injected externally by the host App at
runtime; neither the SDK nor this package contains channel credentials.

---

## 1. Contents

| Path | File | Description |
|---|---|---|
| `har/` | `v19-ring-sdk-0.5.8.har` | SDK binary for channel App integration |
| `har/` | `v19-ring-sdk-0.5.8.har.sha256` | Single-file checksum |
| `config/` | `ring-config.json` | BLE connection config template |
| `config/` | `ring-api-config.json` | Cloud API config template (empty; fill in your own) |
| `examples/harmony/RingExample.ets` | — | Minimal call example |
| `docs/zh-CN/`, `docs/en/` | 01–10 + README | Bilingual docs, 1:1 aligned |
| `MANIFEST.txt` | — | Version, artifact checksums and file list |
| `SHA256SUMS.txt` | — | Checksums for all files |

## 2. Quick start

1. Verify integrity: `sha256sum -c SHA256SUMS.txt`
2. Integrate the binary:
   - Android: put `v19-ring-sdk-0.5.8.har` into `app/libs/` and add `"@v19/ring-sdk": "file:./har/v19-ring-sdk-0.5.8.har"`
   - Harmony: declare `"@v19/ring-sdk": "file:./har/v19-ring-sdk-0.5.8.har"` in the host `oh-package.json5`
3. Put config in place: `config/ring-config.json` (Android: `app/src/main/assets/`).
4. Inject credentials at runtime — **never hard-code** them into the SDK or resources.
5. Follow `examples/harmony/RingExample.ets` and `docs/en/07-platform-integration.md`.

## 3. Documentation index

Bilingual docs in `docs/zh-CN/` and `docs/en/` are 1:1 aligned:

| No. | Document | Topic |
|---|---|---|
| 01 | Overview & delivery formats | What it is, platforms, artifacts |
| 02 | Quick start | Scan → connect → read → upload |
| 03 | Authentication & credential injection | Credential types, token exchange, injection |
| 04 | Facade API reference | `RingSdk` / `RingCloud` methods and constraints |
| 05 | BLE protocol & commands | 0xAA frames, commands, parsing, red/infrared, firmware fallback |
| 06 | Cloud HTTP API | Bind / six uploads / nine queries / common headers |
| 07 | Platform integration | Android / iOS / Harmony / uni-app x |
| 08 | Error codes & troubleshooting | Common errors and handling |
| 09 | FAQ | Connection, permissions, unbind, timeout, firmware gate |
| 10 | Changelog | Integrator-visible changes through 0.5.8 |

## 4. Key changes in 0.5.8

> **0.5.8 bytecode HAR rebuilt**: produced by DevEco hvigor `assembleHar` (`byteCodeHar=true` + `useNormalizedOHMUrl=true`) from this repo's core source of truth; contains only `modules.abc` + `.d.ets` declarations, no implementation source. Bytecode scan hits `WRITE_BUSY` / `cancelPendingWrite` / `get-token-sdk`, confirming the write-busy clear-slot and Token fixes are present. HAR SHA256 `1151d361…`.

1. Firmware URL query: `getFirmwareDownloadPath(deviceMac, versionNum)` now sends `devMac` in the Header and only `versionNum` in the Body.
2. Firmware auto-fallback (Q6): when the last four bytes of `AA 64 00` are all zero, the SDK reads GATT DIS `0x2A26`; `getFirmwareVersion()` returns `RingFirmwareInfo` with a `source` field (`0x64` / `DIS`).
3. RRI validation tightened (Q2): `baseDataRecord` type=5 accepts one integer string per sample only.
4. Token chain reliability (0.5.3): SDK-side timeout, transport retry and single-flight `authorize()`; this applies only to the UTS shared layer and does not affect the native AAR.

## 5. Boundaries

- This package is HarmonyOS NEXT only. The iOS 0.5.3 XCFramework binary package is available (`dist/v19-ring-sdk-ios-0.5.3.zip`); uni-app x requires the UTS plugin (source delivery, provided separately).
- No implementation source in this package. `config/ring-api-config.json` is an empty template; fill in API URLs and `appName`.
- The password used by `getUserToken(...)` is built into the SDK; it is **not** a caller-provided parameter.
