# 06 · 云端 HTTP 接口

> 基线：SDK 0.5.8 · [返回索引](README.md) · [English](../en/06-cloud-api.md)
> 本文描述 SDK 云端客户端与 Node 后台 `server-sdk` 所封装的 HTTP 接口。**集成方通常调用 SDK 方法，不直接发 HTTP 请求**；本文供字段核对与排障使用。

## 1. 公共约定

| 项 | 值 |
| --- | --- |
| 传输 | HTTPS（禁止忽略证书错误） |
| 请求头（授权） | `Authorization: Bearer <Token>`（用户 Token 或渠道 Token） |
| 请求头（渠道） | `accessKey`、`accessSecret`（`/api/system/` 全部强制） |
| 请求头（其他） | `TimeZone`、`My-Language`（可选，`zh` / 其余 `en`） |
| 时间字段 | 毫秒字符串（13 位），如 `1794614400000` |
| 响应 | `{ code, data, msg }`，`code=200` 为成功 |

> **语言规则**：中文为 `zh`，其余一律 `en`，不要按国家细分。

## 2. 用户侧接口（App 经 SDK 调用）

| # | 接口 | 路径 | SDK 方法 |
| --- | --- | --- | --- |
| 1 | 获取用户 Token | `POST /api/auth/get-token-sdk` | `RingAuthClient.getUserToken()` |
| 2 | 绑定设备 | — | `cloud.bindDevice(mac)` |
| 3 | 上传睡眠基础数据 | — | `cloud.uploadBase()` |
| 4 | 上传 RRI 数据 | — | 10 分钟间隔 RRI 上报 |
| 5 | 上传血氧历史 | — | `cloud.uploadSpo2()` |
| 6 | 上传体温历史 | — | `cloud.uploadTemperature()` |
| 7 | 上传步数历史 | — | `cloud.uploadSteps()` |
| 8 | 上传 OSA 历史 | — | `cloud.uploadOsa()` |

**获取用户 Token**：
- Header：`Content-Type`、`accessKey`、`accessSecret`（不要求 `appName`）
- Body：`{ "username": "<RSA(用户标识)>", "password": "<RSA(密码)>" }`
- 不传 `tenantCode` / 验证码；用户不存在时按 `username` 自动注册
- 成功：`{ code:200, data:{ access_token, expires_in: 10080 } }`（`expires_in` 单位分钟）

> **两字段必填（服务端 2026-12-09 确认）**：`username` + `password` 缺一返回 401；旧接口文档只列 `username` 属旧口径。对外单方法 `getUserToken(username, ak, as)` 已统一此口径——用户名明文由调用方传入，密码由 SDK 内置固定值加密填入、调用方不提供（SDK-API-2026-021/026）。

## 3. 服务端接口（Node 后台经 `server-sdk` 调用）

| # | 接口 | `server-sdk` 方法 |
| --- | --- | --- |
| 1 | 获取渠道 Token | `loginChannel()` |
| 2 | 获取心率数据 | `query('heartRate', ...)` |
| 3 | 获取体温数据 | `query('temperature', ...)` |
| 4 | 获取血氧数据 | `query('spo2', ...)` |
| 5 | 获取步数数据 | `query('steps', ...)` |
| 6 | 获取睡眠数据 | `query('sleep', ...)` |
| 7 | 获取压力数据 | `query('stress', ...)` |
| 8 | 获取 OSA 数据 | `query('osa', ...)` |
| 9 | 获取一分钟体动量数据 | `query('momentum', ...)` |
| 10 | 获取十分钟 RRI 数据 | `query('rri', ...)` |

**渠道 Token**：
- Header：`Content-Type`、`accessKey`、`accessSecret`、`My-Language`（可选）
- Body：`{ "username": "<RSA(账号)>", "password": "<RSA(密码)>" }`（用 `channelPublicKey` 加密）

**查询公共参数**：
- Header：`Authorization: Bearer <渠道Token>` + `accessKey` + `accessSecret` + `TimeZone`
- Body：`phonenumber`（与换 Token 时的 `username` 明文一致）、`devTimeStart`、`devTimeEnd`（13 位毫秒字符串）、`lastVersion`（游标）

```js
const r = await lf.query('stress', {
  phonenumber: verifiedUserId,
  devTimeStart: '1794614400000',
  devTimeEnd:   '1794700799999',
  lastVersion:  '0'
})
// → { records, nextVersion, mayHaveMore }
// 先持久化本批数据，再保存游标
```

- 列表满 1000 条（sleep 满 10）时 `mayHaveMore=true`；OSA 无游标。
- 服务端有「1 秒内重复提交」限制，登录请做防抖/缓存。

## 4. 九类查询 `kind` 命名对照

| 含义 | Node `server-sdk`（全称） | 移动端 `RingChannelClient`（路径词表） |
| --- | --- | --- |
| 心率 | `heartRate` | `hr-data` |
| 体温 | `temperature` | `temp-data` |
| 血氧 | `spo2` | `spo2-data` |
| 步数 | `steps` | `step-data` |
| 睡眠 | `sleep` | `sleep-data` |
| 压力 | `stress` | `stress-data` |
| OSA | `osa` | `osa-data` |
| 体动量 | `momentum` | `momentum-one-minute-data` |
| RRI | `rri` | `rri-ten-minute-data` |

**两者不可混用。** Node 全称见 `server-sdk/index.cjs` 顶部常量；移动端路径词表见 `utssdk/cloud.uts`。

## 5. RSA 加密规范

- RSA 1024 bit / X.509 SPKI / PKCS#1 v1.5；UTF-8 明文 ≤117 字节；标准 Base64 密文。
- 本地执行，不是远程接口；不要把明文密码发给任何第三方「加密接口」。
- 相同明文每次密文不同是正常的。
- Node 示例：`const { encryptRsa } = require('./server-sdk/index.cjs')`。

## 6. 安全红线

1. 全站 HTTPS，禁止忽略证书错误。
2. `accessKey` / `accessSecret` 只留在渠道后台，绝不下发 App。
3. Token 用系统安全存储（iOS Keychain / Android Keystore），不明文落盘。
4. 日志与埋点不得含手机号、Token、密钥等明文敏感字段（SDK 已自动脱敏，宿主侧同样需遵守）。
5. 用户退出/切换时调用 `clearUserToken()`。
