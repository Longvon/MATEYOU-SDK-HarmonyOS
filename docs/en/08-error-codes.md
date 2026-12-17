# 08 · Error Codes & Troubleshooting

> Baseline: SDK 0.5.8 · [Index](README.md) · [中文](../zh-CN/08-error-codes.md)

## 1. Authorization & configuration

| Error code | Stage | Meaning & troubleshooting |
| --- | --- | --- |
| `CHANNEL_CONFIGURATION_REQUIRED` | Initialisation | `accessKey` / `accessSecret` / `appName` empty or contains newline |
| `INVALID_API_BASE_URL` | Initialisation | Non-HTTPS / embedded credentials / query string or hash |
| `INVALID_CLOUD_CONFIG: appName` | Bind | `appName` empty, mandatory on all platforms; data will not silently land in another tenant |
| `CHANNEL_LOGIN_REQUIRED` | Channel login | Empty ciphertext; call `loginChannel()` first |
| `EXPECTED_RSA_1024_SPKI` | RSA encryption | Key is not RSA 1024-bit X.509 SPKI |
| `API_TIMEOUT: <ms>ms` | Token exchange / business request | **New in 0.5.3**: the SDK-side timeout fired (retries exhausted). Real network problem or `timeoutMs` too small; in 0.5.2 and earlier a host without its own timeout would hang forever — there is now a deterministic ceiling |
| `INVALID_TOKEN_RETRIES` | Initialisation | **New in 0.5.3**: `config.tokenRetries` is not an integer in 0–5 |
| `AUTHORIZATION_SUPERSEDED` | Token exchange | An in-flight exchange was invalidated by `force=true` / `setUserToken()` / `clearUserToken()`. **Since 0.5.3 ordinary concurrency no longer triggers this**; if your host maps it to "credential timeout", check for concurrent `authorize()` calls |
| `500 "AccessKey is required"` | Server | `/api/system/` request missing `accessKey`/`accessSecret` headers |

## 2. Connection & protocol

| Error / status | Meaning & troubleshooting |
| --- | --- |
| `failure` | `RingPacket.status`; command failed — does not mean the Promise rejected |
| `notWorn` | Ring not worn; measurement data invalid |
| Request timeout | Protocol has no general transaction ID — **rebuild the connection** before retrying |
| Rejection frame `FE` | Device rejected the command; SDK recognises it correctly, do not treat as business data |
| Pairing failure | Check Bluetooth state, permissions, whether the ring is occupied by another connection |
| Abnormal firmware version | `AA 64 00` returns all zeros — use `getDeviceInfoStrings()` via GATT DIS |

## 3. Red/infrared light specific

| Error code | Meaning & troubleshooting |
| --- | --- |
| `FIRMWARE_TOO_OLD_FOR_RED_INFRARED` | Firmware < 01.08.06 or invalid version string; rejected before writing, upgrade required |
| `INVALID_RED_INFRARED_PACKET_LENGTH` | Raw stream length not a multiple of 4 / empty / over 200 bytes |
| `USE_START_RED_INFRARED_LIGHT` | Direct `request(AA DA 00)` rejected; use `startRedInfraredLight()` |
| `NOT_READY_OR_BUSY` | Stream mutual exclusion or a command in flight (e.g. 15-second battery poll window). Wait for the queue to clear or avoid the poll window and retry |

## 4. Data & upload

| Symptom | Troubleshooting |
| --- | --- |
| Upload succeeded but history not deleted | By design: device history is deleted only when `code=200` |
| Query returns empty | Check `phonenumber` matches the plaintext `username` used for token exchange; time window must be 13-digit ms strings |
| Query rejected by server | Duplicate submission within 1 second — debounce/cache |
| `mayHaveMore=true` | List reached 1000 records (10 for sleep); use `nextVersion` cursor; OSA has no cursor |
| Continuous failures after token expiry | `expires_in` is in minutes — confirm seconds were not passed; request a fresh token before expiry |

## 5. Recommended troubleshooting order

1. **Check logs**: wire up structured logs with `setLogSink` (ms timestamps and levels, sensitive fields auto-redacted).
2. **Confirm versions**: SDK version, firmware version, `appName`, credentials present.
3. **Confirm permissions**: platform permissions granted, Bluetooth on.
4. **Confirm conventions**: `RingPacket.status` success, `expires_in` unit, no mixing of `kind` vocabularies.
5. **Confirm connection**: connection rebuilt after timeout, stream exclusion ended.

## 6. Before filing an issue

Please provide to the SDK delivery team:

- SDK version / Demo version / platform & OS version / ring firmware version
- Reproduction steps and command bytes (hex)
- Redacted log excerpt (**remove phone numbers, tokens, keys**)
- `RingPacket.status` and the complete error code
