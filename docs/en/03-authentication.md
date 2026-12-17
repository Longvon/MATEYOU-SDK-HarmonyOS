# 03 · Authentication & Credential Injection

> Baseline: SDK 0.5.8 · [Index](README.md) · [中文](../zh-CN/03-authentication.md)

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

### 4.1 Token request reliability (new in 0.5.3)

Exchanging a Token is an **idempotent read** (the server issues by `username`; repeated exchanges neither invalidate older Tokens nor hit rate limits), so the SDK now retries it and enforces its own timeout:

| Behaviour | 0.5.2 and earlier | 0.5.3 |
| --- | --- | --- |
| Retry on transport failure | **No retry** — a single weak-network blip fails the whole call | Retries **2 times** by default (`config.tokenRetries`, 0–5) |
| Retry scope | — | Transport errors only (host throw / SDK timeout) and HTTP 5xx; 4xx, business `code!=200` and malformed bodies are **not** retried |
| Backoff | — | 150×2^(n-1) ms ±25% jitter, capped at 2000 ms |
| Timeout | **Fully delegated to the host**: if the host ignores the 4th `timeoutMs` argument the request hangs forever | SDK enforces its own timer and throws `API_TIMEOUT: <threshold>ms`; if the host also implements a timeout, whichever fires first wins |

```ts
const config = createLongvonCloudConfig('your-appName')
config.timeoutMs = 15000     // per-attempt ceiling, default 15000
config.tokenRetries = 2      // transport retries for Token exchange, default 2
```

> A `tokenRetries` value that is not an integer in 0–5 throws `INVALID_TOKEN_RETRIES`; a config object built from the older field subset falls back to the default of 2.
> Worst case ≈ `timeoutMs × (tokenRetries + 1)` + backoff — **about 46 seconds with defaults**. Make sure your own fallback timer is longer than that, otherwise you will declare failure while the SDK is still retrying.

### 4.2 Concurrent `authorize()` no longer cancels itself (new in 0.5.3)

```ts
await cloud.authorize(provider)         // concurrent calls share one Token exchange (single-flight)
await cloud.authorize(provider, true)   // force: start a new request and invalidate the in-flight one
```

- **0.5.2 and earlier**: every concurrent `authorize()` first called `clearUserToken()`, bumping `authGeneration`, so the earlier call always threw `AUTHORIZATION_SUPERSEDED`. If the host maps that error to "credential timeout", the symptom is intermittent Token failures.
- **0.5.3**: concurrent calls share one Token exchange; only `force=true`, `setUserToken()` or `clearUserToken()` invalidate an in-flight task (the earlier caller then receives `AUTHORIZATION_SUPERSEDED`).
- **Switching accounts must be serialised**: call `clearUserToken()` then `authorize()`, or use `authorize(provider, true)`.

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
| `API_TIMEOUT: <ms>ms` | Token exchange / business request | **New in 0.5.3**: SDK-side timeout fired (retries exhausted). Real network problem or `timeoutMs` too small; distinguishable from host transport errors and never hangs forever |
| `INVALID_TOKEN_RETRIES` | Initialisation | **New in 0.5.3**: `tokenRetries` is not an integer in 0–5 |
| `AUTHORIZATION_SUPERSEDED` | Token exchange | An in-flight exchange was invalidated by `force=true` / `setUserToken()` / `clearUserToken()`. Since 0.5.3 ordinary concurrency no longer triggers it; serialise account switching |
