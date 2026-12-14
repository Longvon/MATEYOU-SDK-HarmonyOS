# 03 · 授权与凭据注入

> 基线：SDK 0.5.3 · [返回索引](README.md) · [English](../en/03-authentication.md)

**核心原则**：SDK 只有功能代码，授权由宿主外部提供。SDK 不内置任何真实凭证，不持久化、不写日志、不回显。

## 1. 三类凭据（混淆即联调失败）

| 凭据 | 持有方 | 签发方 | 用途 | 能否下发 App |
| --- | --- | --- | --- | --- |
| ① 渠道密钥 `accessKey` / `accessSecret` | **仅渠道后台** | 龙汾分配 | 每个 HTTP 请求的 Header | ❌ 绝对禁止 |
| ② 渠道账号 `apiUsername` / `apiPassword` + RSA 公钥 | **仅渠道后台** | 龙汾分配 | RSA 加密后换渠道 Token | ❌ 禁止 |
| ③ 用户 Token `access_token` | App（内存） | 渠道后台用 ① 换取 | SDK 的 `Authorization: Bearer`，绑定/上传 | ✅ 唯一可下发 |

**归属键**：`appName` 为 OEM 多租户键，四端强制校验，留空抛 `INVALID_CLOUD_CONFIG: appName`。`phonenumber` / `username` 为用户唯一标识明文，换 Token 与查询时两者明文必须一致。

## 2. 两种 Token 不能混用

| Token | 获取接口 | 用途 | 过期处理 |
| --- | --- | --- | --- |
| 用户 Token | `POST /api/auth/get-token-sdk` | App 侧绑定设备、上传健康数据 | 过期前由 App 向自己后台重新申请 |
| 渠道 Token | `POST /api/auth/get-channel-token` | 后台查询九类算法结果 | 重新 `loginChannel()`（会清空缓存） |

`expires_in` 单位是**分钟**（`Date.now() + expiresInMinutes * 60000`），传秒会把有效期放大 60 倍。

## 3. 凭据注入入口（四端）

| 端 | 渠道凭证注入 | 用户 Token 注入 |
| --- | --- | --- |
| uni-app x / 经典 uni-app | `cloud.setChannelCredentials(ak, as)`；或 `RingAuthClient.getUserToken(username, ak, as)` | `cloud.setUserToken(token, expiresInMinutes)` 或 `await cloud.authorize(provider)` |
| Harmony 原生 | `createRingCloud(cfg)` → `cloud.setChannelCredentials(ak, as)` | 同上 |
| Android 原生 | `RingCloud(baseUrl, appName, timeZone, accessKey, accessSecret, ...)` —— **0.4.7 起构造必填** | `setUserToken(token, expiresInMinutes)` |
| iOS 原生 | `RingCloud(baseURL:appName:timeZone:accessKey:accessSecret:)` —— **0.4.7 起构造必填** | `setUserToken(_ token:, expiresInMinutes:)` |
| Node 后台 | `new RingChannelClient({ accessKey, accessSecret, appName, ... })` | `getUserToken()` 返回对象 |

> **服务端硬性要求**：自 2026-12-02 起，所有 `/api/system/` 业务接口在用户 Token 之外强制要求 `accessKey` / `accessSecret` 公共头，缺失返回 `500 "AccessKey is required"`。

## 4. 对外单方法：`getUserToken`

```ts
const { access_token, expires_in } =
  await RingAuthClient.getUserToken(usernamePlaintext, accessKey, accessSecret)
```

- 用户名由客户以**明文**传入，密码为 SDK 内置固定值（不对外提供）。
- SDK 内部按 RSA/PKCS#1 v1.5 加密为 `username` + `password` 两个密文字段后发送请求。
- 旧四参数密文方法改名 `getUserTokenEncrypted()` 兼容保留，新集成请用单方法。
- 后台 `server-sdk` 提供 `getUserTokenByUsername(username)`。

### 4.1 Token 请求的可靠性（0.5.3 新增）

换 Token 是**幂等读操作**（服务端按 `username` 签发，重复换取不会顶掉旧 Token、无限频），因此 SDK 对它做了重试与超时兜底：

| 行为 | 0.5.2 及以前 | 0.5.3 |
| --- | --- | --- |
| 传输层失败重试 | **不重试**，一次弱网抖动即整体失败 | 默认重试 **2 次**（`config.tokenRetries`，0~5） |
| 重试范围 | — | 仅传输异常（宿主抛错 / SDK 超时）与 HTTP 5xx；4xx、业务 `code!=200`、响应体非法**不重试** |
| 退避 | — | 150×2^(n-1) ms ±25% 抖动，封顶 2000ms |
| 超时 | **完全依赖宿主**：宿主忽略第 4 个参数 `timeoutMs` 时请求会永久挂起 | SDK 内置定时器强制收敛，抛 `API_TIMEOUT: <阈值>ms`；宿主已实现超时则两者取先到者 |

```ts
const config = createLongvonCloudConfig('你的appName')
config.timeoutMs = 15000     // 单次尝试上限，默认 15000
config.tokenRetries = 2      // 换 Token 的传输层重试次数，默认 2
```

> `tokenRetries` 传非 0~5 整数会抛 `INVALID_TOKEN_RETRIES`；用旧版字段子集构造配置对象时按默认值 2 处理。
> 最坏耗时 ≈ `timeoutMs × (tokenRetries + 1)` + 退避，**默认配置下约 46 秒**，请确保宿主自己的兜底计时器阈值大于该值，否则会在 SDK 仍在重试时提前判定失败。

### 4.2 并发 `authorize()` 不再互相顶掉（0.5.3 新增）

```ts
await cloud.authorize(provider)         // 并发调用共享同一次换 Token（单飞）
await cloud.authorize(provider, true)   // force：强制发起新请求，作废进行中的任务
```

- **0.5.2 及以前**：每个并发 `authorize()` 都会先 `clearUserToken()` 递增 `authGeneration`，先发的那次必然抛 `AUTHORIZATION_SUPERSEDED`。宿主若把该错误统一映射为「凭证超时」，现象就是偶发的取 Token 失败。
- **0.5.3**：并发调用共享同一次换 Token，只有 `force=true`、`setUserToken()` 或 `clearUserToken()` 才会作废进行中的任务（旧调用方收到 `AUTHORIZATION_SUPERSEDED`）。
- **换账号必须串行**：先 `clearUserToken()` 再 `authorize()`，或直接 `authorize(provider, true)`。

## 5. RSA 加密规范（本地执行，不是远程接口）

```js
const { encryptRsa } = require('./server-sdk/index.cjs')
const usernameCipher = encryptRsa(userIdPlaintext, config.userPublicKey)
const passwordCipher = encryptRsa(passwordPlaintext, config.userPublicKey)
```

- RSA 1024 bit / X.509 SPKI / PKCS#1 v1.5；UTF-8 明文 ≤117 字节；标准 Base64 密文。
- **不要把明文密码发给任何第三方「加密接口」**。
- 相同明文每次密文不同是正常的，不要比较密文。
- 非 RSA / 非 1024 位公钥抛 `EXPECTED_RSA_1024_SPKI`。

## 6. 完整调用链

```
宿主 App                                    SDK
1. 持有 accessKey/accessSecret（线下提供）  →  ① createRingCloud / RingCloud(..., ak, as)
2. 持有用户唯一标识（明文）                →  ② getUserToken(username, ak, as) → RSA 加密 → Token
3. setUserToken(token, 分钟)               →  ③ 云端客户端就绪
4. 申请蓝牙权限                            →  ④ open() → startScan() → connect()
5. buildCommand('heartRate')               →  ⑤ request(bytes) → RingPacket[]
6. uploadSpo2(records)                     →  ⑥ 上传（SDK 自动附 Token + 渠道凭证头）
7. unbindDevice(mac)                       →  ⑦ 云端解绑
```

## 7. 授权相关错误码

| 错误 | 阶段 | 排查 |
| --- | --- | --- |
| `CHANNEL_CONFIGURATION_REQUIRED` | 初始化 | `accessKey` / `accessSecret` / `appName` 有空值或含换行 |
| `INVALID_API_BASE_URL` | 初始化 | 非 HTTPS / 内嵌账号 / 带查询串或 hash |
| `CHANNEL_LOGIN_REQUIRED` | 渠道登录 | 密文为空 |
| `EXPECTED_RSA_1024_SPKI` | RSA 加密 | 公钥不是 RSA 1024 位 X.509 SPKI |
| `API_TIMEOUT: <ms>ms` | 换 Token / 业务请求 | **0.5.3 新增**：SDK 侧超时兜底触发（已耗尽重试）。真实网络问题或 `timeoutMs` 过小；与宿主传输错误区分，不会永久挂起 |
| `INVALID_TOKEN_RETRIES` | 初始化 | **0.5.3 新增**：`tokenRetries` 不是 0~5 的整数 |
| `AUTHORIZATION_SUPERSEDED` | 换 Token | 换 Token 期间被 `force=true` / `setUserToken()` / `clearUserToken()` 抢占。0.5.3 起普通并发不再触发；换账号请串行 |
