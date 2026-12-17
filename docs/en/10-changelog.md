# 10 · Changelog Summary

> Baseline: SDK 0.5.8 · [Index](README.md) · [中文](../zh-CN/10-changelog.md)
> Only integrator-visible changes are listed here.

## 0.5.8 (2026-12-17)

> Three-platform native binary delivery completion: Android AAR and Harmony bytecode HAR rebuilt from this repo's core source to 0.5.8; iOS XCFramework to be packed by the Mac-side engineer from the handover kit. Functionality matches 0.5.7, no API change.

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| Android native AAR `v19-ring-sdk-android-0.5.8.zip` rebuilt from core source; documents battery query during OSA measurement and WRITE_BUSY clear-slot fallback | Android AAR | Upgrade to the 0.5.8 package |
| Harmony bytecode HAR `v19-ring-sdk-harmony-0.5.8.zip` rebuilt with DevEco `assembleHar` (no implementation source) | Harmony HAR | Upgrade to the 0.5.8 package; update the `file:` dependency version |
| iOS 0.5.8 XCFramework to be packed on Mac by the packaging engineer; source identical to 0.5.7 (OSA fixes already in the 0.5.5 binary) | iOS | Awaiting Mac-side build; the 0.5.6 XCFramework remains usable |
| Documentation baseline unified to 0.5.8 | Docs | No code change |

## 0.5.7 (2026-12-17)

> Android native AAR delivery refresh: rebuild `v19-ring-sdk-0.5.7.aar` from this repo's core source and ship a complete native delivery package. Kotlin implementation is identical to 0.5.6, so the AAR bytes are the same.

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| Source-verified: battery queries work during OSA real-time measurement. `request()` has no mutex on the OSA realtime flag; `0x85` frames use the notify bypass and do not occupy the request queue. Matches iOS 0.5.5 behaviour and avoids the legacy native SDK's 4105 "OSA realtime in progress" rejection | Android AAR | Upgrade to 0.5.7 (or reuse the byte-identical 0.5.6 AAR); battery queries can be called directly during OSA measurement with no host workaround |
| WRITE_BUSY races are covered by `writeTaskWithBusyRetry` (clear-slot + 30ms backoff, up to 3 retries), same as 0.5.6 | Android AAR | No code change |
| Package README / MANIFEST explicitly document "battery query works during OSA measurement" | Docs | No code change |
| iOS / Harmony / uni-app x binaries remain at 0.5.6 (this release only rebuilds the Android native AAR; no functional change) | Other platforms | No action |

## 0.5.6 (2026-12-17)

> A customer reported that Android 0.5.5 failed to upload ring history to the cloud immediately after an OSA measurement ended, with `osa_FAILED: getModeHistory failed; HISTORY_FAILED: NOT_READY_OR_WRITE_BUSY` (data stays on the ring, retried next connection); iOS 0.5.5 had no such issue. The log showed sleep/SpO2/temperature/steps/RRI all `code=200` with only the OSA category failing — root cause is a **write-channel busy race**, not a cloud upload failure nor a regression of the 0.5.5 OSA fixes.

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| On OSA end the SDK sends two best-effort writes `AA 85 02`/`AA ED 00`; the firmware often sends no ACK, so the low-level write slot stays occupied until its watchdog fires. The session layer now calls `cancelWrite()` to clear the slot before backing off on a `WRITE_BUSY` retry, avoiding four retries all landing inside the occupied window and a false disconnect | uni-app x (UTS session) / Android AAR / Harmony HAR | Upgrade to 0.5.6; no App code change needed |
| Android native `RingSdk.kt` adds `writeTaskWithBusyRetry`: clear the slot then retry on write-busy; non-busy errors still disconnect as before; late callbacks are guarded by `active===task` | Android AAR | No code change |
| The iOS native facade already had `cancelWrite()` clear-slot logic (0.5.5 `a0011cc`); Swift source is unchanged this release, so the XCFramework binary is reused from 0.5.5 (which includes the three OSA fixes) | iOS | No code change |
| Added 2 write-busy clear-slot regression tests (104/104 total), release gate 19/19; Harmony bytecode HAR rebuilt with DevEco | Tests/gate | No code change |

## 0.5.5 (2026-12-15)

> Three fixes for the customer's overnight OSA feedback on devices `3D610031` / `3D3100F4` (yesterday's data uploaded again in the morning, 8-second gaps between adjacent batches causing fragmentation, shifted hypoxia timestamps). 0.5.4 previously concluded that the duplicate-upload defect did not exist in this SDK; that conclusion has been corrected after reviewing the full-night customer data.

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| OSA post-upload delete command changed from `AA 62 EE` (actually "enter OSA mode") to the dedicated frame `AA EA 00`; added `options.osaLegacyDeleteCommand` (default `false`) for rollback | uni-app x / Android AAR orchestration | Upgrade to 0.5.5; confirm the delete ACK on a real device before deciding whether to keep the rollback switch |
| OSA segmentation aligned with the official App: drop all-255 filler points first (collapse consecutive ones into a single marker), split on `hr==255`, keep only segments with `count>3`; Android AAR `osaBatches` updated accordingly | OSA history upload on all platforms | No code change; 8-second gaps are left to the server-side merge rule |
| Sport samples with reserve=238 / 9 are split into `sportDetailList`; new `uploadSport()` posts to `POST /api/ruoyi-system/sportRecord/insert`; new `options.uploadSportDetail` (default `true`) | uni-app x OSA history upload | No code change; if HTTP 404 occurs, confirm with backend whether the production gateway requires an `/dev-api/` prefix |
| Regression suite expanded to 15 cases (delete command / sport split / segmentation contracts), real-data replay 16/16, release gate 19/19 | Tests/gate | No code change |

## 0.5.4 (2026-12-15)

> Two OSA issues were reported by a customer (duplicate upload / post-upload deletion, and "in progress" error on the first connection status query). The status-query exclusion issue was confirmed to live in a different legacy native SDK; the conclusion about duplicate upload/deletion was corrected in 0.5.5 after reviewing the full-night customer data. This release froze the then-current verification results and regression tests into the gate — no functional or API changes.

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| OSA history upload de-dup + all-255 segmentation + short-segment filtering + future-time filtering + re-entrancy guard confirmed present via source-level self-tests (see 0.5.5 for the delete-command fix) | No code change | No code change; upgrade to 0.5.4 to align baseline with the legacy SDK if desired |
| OSA status query is an explicit read-only host call; no "auto-query on connect" and no global work-exclusion queue; rejection throws instead of falsely reporting "closed" | No code change | No code change |
| Added 10 OSA regression tests to the gate (cross-frame de-dup, segmentation, time validity, reserve dual-scheme, read-only query semantics, re-entrancy guard, etc.) | Tests/gate | No code change; release gate 19/19 passing |

## 0.5.3 (2026-12-14)

| Change | Affected platforms | Integrator action |
| --- | --- | --- |
| Token requests (`get-token-sdk` / `get-channel-token`) now **retry on transport failure**, 2 times by default, configurable via `config.tokenRetries` (0–5); only transport errors and HTTP 5xx are retried — 4xx, business `code!=200` and malformed bodies are not | uni-app x (all three platforms) + classic uni-app | Upgrade the `uni_modules` plugin to 0.5.3; no code change. In 0.5.2 and earlier Token requests were never retried, so one weak-network blip failed the whole call |
| New **SDK-side timeout**: a host that does not implement the 4th `timeoutMs` argument of `RingHttpPost` no longer hangs forever — the SDK throws `API_TIMEOUT: <threshold>ms`; if the host does implement a timeout, whichever fires first wins | uni-app x (all three platforms) + classic uni-app | Make sure your own fallback timer is **longer than** `timeoutMs × (tokenRetries + 1)` + backoff (about 46 seconds with defaults), otherwise you declare failure while the SDK is still retrying |
| Concurrent `authorize()` is now **single-flight**: calls share one Token exchange instead of making the earlier one throw `AUTHORIZATION_SUPERSEDED` | uni-app x (all three platforms) + classic uni-app | Serialise account switching (`clearUserToken()` then `authorize()`), or use the new `authorize(provider, true)` |
| `authorize()` gains an optional second argument `force` (default `false`); `RingCloudConfig` gains `tokenRetries` (default 2) | uni-app x (all three platforms) + classic uni-app | Fully backward compatible; a `tokenRetries` value that is not an integer in 0–5 throws `INVALID_TOKEN_RETRIES` |
| Business endpoints (bind / upload / query / firmware) also get the SDK-side timeout | uni-app x (all three platforms) + classic uni-app | No code change; retry count still governed by `uploadRetries` (default 3) |

> **Native standalone delivery boundary**: Token requests in the Android AAR and the iOS native facade have no code changes in this release; both already had a 15-second timeout and neither has the `authorize` pre-emption mechanism. The 0.5.3 release provides `v19-ring-sdk-android-0.5.3` AAR and `v19-ring-sdk-ios-0.5.3` XCFramework binary packages; the **Harmony 0.5.3 bytecode HAR has now been rebuilt and delivered** (`v19-ring-sdk-harmony-0.5.3`, including the Token fix, no implementation source), alongside the rebuilt uni-app x 0.5.3 per-platform plugin packages.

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
