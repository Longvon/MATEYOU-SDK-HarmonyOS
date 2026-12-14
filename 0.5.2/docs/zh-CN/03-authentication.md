# 03 · 授权与凭据注入

> 基线：SDK 0.5.2 · [返回索引](README.md) · [English](../en/03-authentication.md)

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
