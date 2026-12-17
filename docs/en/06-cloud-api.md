# 06 · Cloud HTTP API

> Baseline: SDK 0.5.8 · [Index](README.md) · [中文](../zh-CN/06-cloud-api.md)
> This page describes the HTTP APIs wrapped by the SDK cloud client and the Node `server-sdk`. **Integrators normally call SDK methods rather than raw HTTP**; this page is for field verification and troubleshooting.

## 1. Common conventions

| Item | Value |
| --- | --- |
| Transport | HTTPS (never ignore certificate errors) |
| Auth header | `Authorization: Bearer <Token>` (user token or channel token) |
| Channel headers | `accessKey`, `accessSecret` (mandatory for all `/api/system/`) |
| Other headers | `TimeZone`, `My-Language` (optional, `zh` / `en` otherwise) |
| Time fields | 13-digit millisecond strings, e.g. `1794614400000` |
| Response | `{ code, data, msg }`, `code=200` means success |

> **Language rule**: Chinese is `zh`, everything else is `en` — do not subdivide by country.

## 2. User-side endpoints (called by App via SDK)

| # | Endpoint | Path | SDK method |
| --- | --- | --- | --- |
| 1 | Get user token | `POST /api/auth/get-token-sdk` | `RingAuthClient.getUserToken()` |
| 2 | Bind device | — | `cloud.bindDevice(mac)` |
| 3 | Upload sleep-base data | — | `cloud.uploadBase()` |
| 4 | Upload RRI data | — | 10-minute interval RRI upload |
| 5 | Upload SpO2 history | — | `cloud.uploadSpo2()` |
| 6 | Upload temperature history | — | `cloud.uploadTemperature()` |
| 7 | Upload steps history | — | `cloud.uploadSteps()` |
| 8 | Upload OSA history | — | `cloud.uploadOsa()` |

**Get user token**:
- Headers: `Content-Type`, `accessKey`, `accessSecret` (`appName` not required)
- Body: `{ "username": "<RSA(user identity)>", "password": "<RSA(password)>" }`
- No `tenantCode` / captcha; unknown users are auto-registered by `username`
- Success: `{ code:200, data:{ access_token, expires_in: 10080 } }` (`expires_in` in **minutes**)

> **Both fields required (confirmed by the server team, 2026-12-09)**: `username` + `password` — omitting either returns 401. Older API documents listing only `username` are outdated. The public single method `getUserToken(username, ak, as)` unifies this: the username is passed in plaintext by the caller, while the password is a fixed value built into the SDK and encrypted internally — callers do not supply it (SDK-API-2026-021/026).

## 3. Server endpoints (called by Node backend via `server-sdk`)

| # | Endpoint | `server-sdk` method |
| --- | --- | --- |
| 1 | Get channel token | `loginChannel()` |
| 2 | Query heart rate | `query('heartRate', ...)` |
| 3 | Query temperature | `query('temperature', ...)` |
| 4 | Query SpO2 | `query('spo2', ...)` |
| 5 | Query steps | `query('steps', ...)` |
| 6 | Query sleep | `query('sleep', ...)` |
| 7 | Query stress | `query('stress', ...)` |
| 8 | Query OSA | `query('osa', ...)` |
| 9 | Query 1-minute momentum | `query('momentum', ...)` |
| 10 | Query 10-minute RRI | `query('rri', ...)` |

**Channel token**:
- Headers: `Content-Type`, `accessKey`, `accessSecret`, `My-Language` (optional)
- Body: `{ "username": "<RSA(account)>", "password": "<RSA(password)>" }` (encrypted with `channelPublicKey`)

**Query parameters**:
- Headers: `Authorization: Bearer <channelToken>` + `accessKey` + `accessSecret` + `TimeZone`
- Body: `phonenumber` (plaintext must match the `username` used for token exchange), `devTimeStart`, `devTimeEnd` (13-digit ms strings), `lastVersion` (cursor)

```js
const r = await lf.query('stress', {
  phonenumber: verifiedUserId,
  devTimeStart: '1794614400000',
  devTimeEnd:   '1794700799999',
  lastVersion:  '0'
})
// → { records, nextVersion, mayHaveMore }
// Persist this batch before saving the cursor
```

- When a list reaches 1000 records (10 for sleep), `mayHaveMore=true`; OSA has no cursor.
- The server rejects duplicate submissions within 1 second — debounce/cache login.

## 4. Nine query `kind` names

| Meaning | Node `server-sdk` (full names) | Mobile `RingChannelClient` (path vocabulary) |
| --- | --- | --- |
| Heart rate | `heartRate` | `hr-data` |
| Temperature | `temperature` | `temp-data` |
| SpO2 | `spo2` | `spo2-data` |
| Steps | `steps` | `step-data` |
| Sleep | `sleep` | `sleep-data` |
| Stress | `stress` | `stress-data` |
| OSA | `osa` | `osa-data` |
| Momentum | `momentum` | `momentum-one-minute-data` |
| RRI | `rri` | `rri-ten-minute-data` |

**Do not mix the two.** Node full names are defined at the top of `server-sdk/index.cjs`; the mobile path vocabulary is in `utssdk/cloud.uts`.

## 5. RSA specification

- RSA 1024 bit / X.509 SPKI / PKCS#1 v1.5; UTF-8 plaintext ≤117 bytes; standard Base64 ciphertext.
- Executed locally — not a remote API; never send plaintext passwords to any third-party "encryption service".
- Different ciphertext for the same plaintext across runs is expected.
- Node example: `const { encryptRsa } = require('./server-sdk/index.cjs')`.

## 6. Security red lines

1. HTTPS everywhere; never ignore certificate errors.
2. `accessKey` / `accessSecret` stay in the channel backend — never shipped to the App.
3. Store tokens in system-secure storage (iOS Keychain / Android Keystore); never in plaintext on disk.
4. Logs and analytics must not contain plaintext phone numbers, tokens or keys (the SDK redacts automatically; hosts must comply too).
5. Call `clearUserToken()` on logout or user switch.
