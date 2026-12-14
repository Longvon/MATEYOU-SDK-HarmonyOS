# 03 · Authentication & Credential Injection

> Baseline: SDK 0.5.2 · [Index](README.md) · [中文](../zh-CN/03-authentication.md)

**Core principle**: the SDK contains functional code only; authorization is provided externally by the host. It ships with no real credentials and never persists, logs or echoes them.

## 1. Three credential types (mixing them up causes integration failure)

| Credential | Holder | Issuer | Purpose | Safe to ship to App |
| --- | --- | --- | --- | --- |
| 1. Channel key `accessKey` / `accessSecret` | **Channel backend only** | Issued by Longfen | Header on every HTTP request | ❌ Never |
| 2. Channel account `apiUsername` / `apiPassword` + RSA public key | **Channel backend only** | Issued by Longfen | RSA-encrypted channel token exchange | ❌ Never |
| 3. User Token `access_token` | App (memory only) | Issued by your backend using #1 | SDK `Authorization: Bearer`, bind / upload | ✅ Only this one |

**Ownership keys**: `appName` is the OEM multi-tenant key, mandatory on all platforms; empty value throws `INVALID_CLOUD_CONFIG: appName`. `phonenumber` / `username` is the plaintext user identity; the plaintext used for token exchange and queries must match.

## 2. Two token types are not interchangeable

| Token | Endpoint | Purpose | Expiry handling |
| --- | --- | --- | --- |
| User Token | `POST /api/auth/get-token-sdk` | App-side device bind and health data upload | App requests a fresh token from its own backend before expiry |
| Channel Token | `POST /api/auth/get-channel-token` | Backend queries for nine algorithm results | Re-run `loginChannel()` (clears cache) |

`expires_in` is in **minutes** (`Date.now() + expiresInMinutes * 60000`); passing seconds multiplies validity by 60.

## 3. Credential injection entry points (all platforms)

| Platform | Channel credential injection | User Token injection |
| --- | --- | --- |
| uni-app x / classic uni-app | `cloud.setChannelCredentials(ak, as)`; or `RingAuthClient.getUserToken(username, ak, as)` | `cloud.setUserToken(token, expiresInMinutes)` or `await cloud.authorize(provider)` |
| Harmony native | `createRingCloud(cfg)` → `cloud.setChannelCredentials(ak, as)` | Same as above |
| Android native | `RingCloud(baseUrl, appName, timeZone, accessKey, accessSecret, ...)` — **mandatory since 0.4.7** | `setUserToken(token, expiresInMinutes)` |
| iOS native | `RingCloud(baseURL:appName:timeZone:accessKey:accessSecret:)` — **mandatory since 0.4.7** | `setUserToken(_ token:, expiresInMinutes:)` |
| Node backend | `new RingChannelClient({ accessKey, accessSecret, appName, ... })` | `getUserToken()` returns the object |

> **Server requirement**: since 2026-12-02, all `/api/system/` endpoints require `accessKey` / `accessSecret` headers in addition to the user Token; missing headers return `500 "AccessKey is required"`.

## 4. Single public method: `getUserToken`

```ts
const { access_token, expires_in } =
  await RingAuthClient.getUserToken(usernamePlaintext, accessKey, accessSecret)
```

- The username is passed in **plaintext** by the customer; the password is a fixed value built into the SDK (not exposed publicly).
- The SDK encrypts both into `username` + `password` ciphertext fields using RSA/PKCS#1 v1.5 before sending.
- The legacy four-argument ciphertext method is kept as `getUserTokenEncrypted()`; new integrations should use the single method.
- Backend `server-sdk` provides `getUserTokenByUsername(username)`.

## 5. RSA specification (local execution, not a remote API)

```js
const { encryptRsa } = require('./server-sdk/index.cjs')
const usernameCipher = encryptRsa(userIdPlaintext, config.userPublicKey)
const passwordCipher = encryptRsa(passwordPlaintext, config.userPublicKey)
```

- RSA 1024 bit / X.509 SPKI / PKCS#1 v1.5; UTF-8 plaintext ≤117 bytes; standard Base64 ciphertext.
- **Never send plaintext passwords to any third-party "encryption service"**.
- Different ciphertext for the same plaintext across runs is expected — do not compare ciphertexts.
- A non-RSA or non-1024-bit key throws `EXPECTED_RSA_1024_SPKI`.

## 6. Full call chain

```
Host App                                    SDK
1. Hold accessKey/accessSecret (offline)   →  ① createRingCloud / RingCloud(..., ak, as)
2. Hold user identity (plaintext)          →  ② getUserToken(username, ak, as) → RSA → Token
3. setUserToken(token, minutes)            →  ③ cloud client ready
4. Request Bluetooth permissions           →  ④ open() → startScan() → connect()
5. buildCommand('heartRate')               →  ⑤ request(bytes) → RingPacket[]
6. uploadSpo2(records)                     →  ⑥ upload (SDK adds Token + channel headers)
7. unbindDevice(mac)                       →  ⑦ cloud unbind
```

## 7. Authentication error codes

| Error | Stage | Troubleshooting |
| --- | --- | --- |
| `CHANNEL_CONFIGURATION_REQUIRED` | Initialisation | `accessKey` / `accessSecret` / `appName` empty or contains newline |
| `INVALID_API_BASE_URL` | Initialisation | Non-HTTPS / embedded credentials / query string or hash |
| `CHANNEL_LOGIN_REQUIRED` | Channel login | Empty ciphertext |
| `EXPECTED_RSA_1024_SPKI` | RSA encryption | Key is not RSA 1024-bit X.509 SPKI |
