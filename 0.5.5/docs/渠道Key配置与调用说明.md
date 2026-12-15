# 渠道 Key 配置与调用说明

> 适用版本：**MATEYOU-SDK 0.4.7**（2026-12-04；0.4.4 中的渠道 key 配置口径仍适用，0.4.7 起 Android/iOS 原生 `RingCloud` 构造函数必填 `accessKey`/`accessSecret`）
> 面向对象：渠道商 / OEM 客户的**后台开发**与**App 开发**（两方需配合完成）
> 契约依据：`docs/SDK_API对外接口文档.md`（2026-11-15）、`docs/CLOUD-INTEGRATION.md`
> 代码依据：`server-sdk/index.cjs`、`examples/server/channel.cjs`、`uni_modules/v19-ring-sdk/utssdk/cloud.uts`、`native/{android,ios}` 的 `RingCloud`
>
> **本文只讲「渠道 key 怎么配、怎么调」。** BLE 扫描/连接、命令与协议、完整 API 速查见《SDK对接与使用说明.md》《OEM渠道商接入指南.md》。

---

## 0. 先分清三类凭据（最常见的混淆点）

「渠道 key」不是一个东西，而是三层凭据。配错层级是联调失败的第一大原因。

| 凭据 | 由谁持有 | 由谁签发 | 用在哪个接口 | 能否下发到 App |
| --- | --- | --- | --- | --- |
| **① 渠道密钥** `accessKey` / `accessSecret` | **仅渠道后台** | 龙汾分配 | 每个 HTTP 请求的 Header（换 Token、查数据都带） | ❌ **绝对禁止** |
| **② 渠道账号** `apiUsername` / `apiPassword` + RSA 公钥 | **仅渠道后台** | 龙汾分配 | RSA 加密后换「渠道 Token」，用于查询算法结果 | ❌ 禁止 |
| **③ 用户 Token** `access_token` | **App（内存）** | 渠道后台用 ① 换取 | App SDK 的 `Authorization: Bearer`，用于绑定/上传 | ✅ 唯一可下发 |

另外还有两个**归属键**（不是密钥，但必填）：

- `appName`：OEM 多租户归属键，龙汾为每个渠道分配。**0.4.0 起四端强制校验**，留空直接抛 `INVALID_CLOUD_CONFIG: appName`，数据不会静默落到别的租户。
- `phonenumber` / `username`：用户唯一标识明文。换取用户 Token 时用 `username` 密文，后台查询健康数据时用 `phonenumber`，**两者明文必须一致**，否则查不到归属用户。

**两种 Token 不能混用**：

| Token | 获取接口 | 用途 | 过期处理 |
| --- | --- | --- | --- |
| 用户 Token | `POST /api/auth/get-token-sdk` | App 侧绑定设备 / 上传健康数据 | 过期前由 App 重新向自己后台申请 |
| 渠道 Token | `POST /api/auth/get-channel-token` | 后台查询九类算法结果 | 过期后重新 `loginChannel()`；换 Token 会清空查询缓存 |

---

## 1. 向龙汾申请什么（渠道 key 交付清单）

按官方接口文档首页要求，以下凭证**须向文档提供方申请获取，接入方不得自行生成或使用未经确认的凭证**：

| # | 项 | 说明 |
| --- | --- | --- |
| 1 | `accessKey` | 渠道访问标识，服务端据此确定租户范围 |
| 2 | `accessSecret` | 渠道访问密钥（**不得出现在日志、截图、工单附件**） |
| 3 | `appName` | 应用标识 / OEM 租户键；登录时参与用户查询及自动注册，各接口须保持一致 |
| 4 | `apiUsername` / `apiPassword` | 渠道后台账号密码，仅用于换渠道 Token |
| 5 | `channelPublicKey` | 渠道登录 RSA 公钥（官方 §25 已给出，X.509 SPKI / Base64） |
| 6 | `userPublicKey` | **用户 Token 加密公钥，待服务方提供**（与 `channelPublicKey` 可能不同，勿混用） |
| 7 | `tenantCode` | 可选，租户编码；用户不存在时参与自动注册，按渠道约定传 |
| 8 | 网关地址 | 生产 `https://api.longvon.com`；认证域名可单独指定 |

> ⚠️ 官方接口文档写的是 `http://api.longvon.com`，实测会 301 到 HTTPS。**SDK 只接受 HTTPS**（`origin()` 校验 `https:` 协议，且拒绝内嵌账号 / 查询串 / hash）。配置一律写 `https://`。

---

## 2. 配置：文件 + 环境变量（后台侧）

### 2.1 三个配置文件别放混

| 文件 | 是否含密钥 | 是否进交付包 | 用途 |
| --- | --- | --- | --- |
| `config/ring-channel.local.json` | ✅ **含真实密钥** | ❌ 已加入 `.gitignore`，**打包脚本不收** | 后台本地/服务器读取渠道凭证 |
| `config/ring-api-config.json` | ❌ 空模板 | ✅ 随包提供 | 非敏感配置模板（`apiBaseUrl`/`appName`/`timeZone` 等） |
| `config/ring-config.json` | ❌ 无 | ✅ 随包提供 | **BLE 配置**（UUID、超时、重连等），与渠道 key 无关 |

**红线**：`ring-channel.local.json` 不得进入任何 SDK 交付包、Git 仓库、客户端包体。当前 `.gitignore:14` 已忽略该文件。

### 2.2 `ring-channel.local.json` 完整结构（值为占位）

文件允许 `//` 与 `/* */` 注释，读取时先去注释再解析（`stripJsonComments`，不会误删 `https://` 里的 `//`）。

```jsonc
{
  "channel": {
    "name": "<渠道名称，仅本地备注>",
    "apiBaseUrl": "https://api.longvon.com",
    "authBaseUrl": "",                       // 留空时回退 apiBaseUrl
    "accessKey": "<向龙汾申请>",
    "accessSecret": "<向龙汾申请>",
    "appName": "<龙汾分配的 OEM 租户键>",
    "apiUsername": "<渠道后台账号>",
    "apiPassword": "<渠道后台密码>",
    "channelPublicKey": "<RSA-1024 SPKI Base64，官方 §25 客户端公钥>",
    "userPublicKey": "<用户 Token 加密公钥，待服务方提供>",
    "timeZone": "Asia/Shanghai",
    "language": "zh"
  },
  "testAccount": {
    "account": "<联调测试用户，仅本地>",
    "password": "<联调测试用户，仅本地>"
  }
}
```

> `server-sdk/index.cjs` 构造函数只强制校验 `accessKey` / `accessSecret` / `appName` 三项非空且不含换行；其余字段按调用链各自需要。缺字段不会静默退化成空凭证，`readChannelConfig()` 在文件缺失/JSON 损坏/无 `channel` 段时直接抛错。

### 2.3 环境变量覆盖（容器 / CI 推荐）

| 环境变量 | 覆盖的字段 | 备注 |
| --- | --- | --- |
| `RING_CHANNEL_CONFIG` | — | 指向宿主自己的密钥**文件路径**（优先级高于默认 `config/ring-channel.local.json`） |
| `RING_LONGFEN_ACCESS_KEY` | `channel.accessKey` | 非空字符串才生效 |
| `RING_LONGFEN_ACCESS_SECRET` | `channel.accessSecret` | 同上 |
| `RING_LONGFEN_APP_NAME` | `channel.appName` | 同上 |
| `RING_LONGFEN_API_BASE_URL` | `channel.apiBaseUrl` | 必须是 HTTPS |
| `RING_LONGFEN_AUTH_BASE_URL` | `channel.authBaseUrl` | 必须是 HTTPS |
| `RING_LONGFEN_USER_PUBLIC_KEY` | `channel.userPublicKey` | 换用户 Token 用 |
| `RING_LONGFEN_CHANNEL_USERNAME` | `channel.apiUsername` | 换渠道 Token 用 |
| `RING_LONGFEN_CHANNEL_PASSWORD` | `channel.apiPassword` | 换渠道 Token 用 |
| `RING_LONGFEN_CHANNEL_PUBLIC_KEY` | `channel.channelPublicKey` | 换渠道 Token 用 |

**优先级**：`RING_CHANNEL_CONFIG` 决定读哪个文件 → 各 `RING_LONGFEN_*`（非空）覆盖文件字段 → 空字符串环境变量视为未设置、回落文件值。`timeZone` / `language` 目前只读文件（`timeZone` 缺省 `Asia/Shanghai`），无环境变量覆盖。

### 2.4 初始化渠道客户端

```js
// Node.js 18+，仅在渠道后台运行
const { loadLongfen } = require('./examples/server/channel.cjs')

const lf = loadLongfen()   // 内部 new RingChannelClient(config)，凭证不落盘
// lf 提供三个方法：
//   lf.issueUserToken(verifiedUserId, userPassword)  → 换用户 Token（给 App）
//   lf.loginChannel()                               → 换渠道 Token（后台自己用）
//   lf.query(kind, params)                          → 查九类算法结果
```

`RingChannelClient` 一个实例对应一个渠道，渠道 Token 只存内存、不跨实例共享。`fetch` 可注入便于测试；`timeoutMs` 默认 15000（合法 1000–300000）。所有请求带 `redirect: 'error'`，防止被重定向到不可信地址后泄露 `accessSecret`。

---

## 3. 调用链路 A：用户 Token → App SDK 绑定/上传

```
App 登录 → 渠道后台校验会话 + 确认用户归属
        → issueUserToken(用户唯一标识明文, 密码明文)   [渠道密钥 + userPublicKey 加密]
        → POST /api/auth/get-token-sdk  →  { access_token, expires_in(分钟) }
        → 通过合作方自己的授权接口下发给 App
        → App: cloud.setUserToken(token, expiresInMinutes)
        → cloud.bindDevice(mac) / uploadXxx(...)
```

### 3.1 后台换取用户 Token

```js
// verifiedUserId 与 userPassword 必须来自宿主自己的登录会话，禁止取自不可信请求字段
const { access_token, expires_in } = await lf.issueUserToken(verifiedUserId, userPassword)
// 返回给 App：{ access_token, expires_in } —— expires_in 单位是【分钟】
```

内部对应 `POST /api/auth/get-token-sdk`（字段口径 SDK-API-2026-021/026，已于 2026-12-09 由服务方书面确认）：

- Header：`Content-Type`、**`accessKey`**、**`accessSecret`**；**不要求 `appName`**
- Body：`{ "username": "<RSA(userPublicKey, 用户唯一标识明文)>", "password": "<RSA(userPublicKey, 密码明文)>" }`；**不传 `tenantCode`/验证码**
- 服务端 `sdkLogin`：用户存在直接登录，不存在尝试自动注册；**无需 `appName`/租户编码/验证码**
- 成功：`{ code:200, data:{ access_token, expires_in: 10080 } }`（10080 分钟 = 7 天）

> ✅ **已确认（2026-12-09）**：旧版官方文档只列 `username` 属旧口径；服务端要求 `username` + `password` **两字段必填、缺一返回 401**。正式 SDK 中 `username` 由调用方明文传入，`password` 由 SDK 内置固定值加密填入、调用方不提供。本节示例的 `userPassword` 为企业后台自行签发的场景，与对外 SDK 单方法口径不同。

### 3.2 App 注入 Token（四端）

**⚠️ 单位陷阱**：`expiresInMinutes` 是**分钟**（代码 `Date.now() + expiresInMinutes * 60000`）。把秒数传进去会导致 Token 有效期被放大 60 倍、过期后仍被判定有效，从而持续发出必然失败的请求。

| 端 | 入口 | 注入方法 |
| --- | --- | --- |
| uni-app x / 经典 uni-app / 鸿蒙 | `createLongvonCloudConfig(appName)` → `createRingCloud(cfg)` | `cloud.setUserToken(token, expiresInMinutes)` 或 `await cloud.authorize(provider)` |
| Android 原生 | `RingCloud(baseUrl, appName, timeZone, accessKey, accessSecret)`（0.4.7 起渠道凭证构造必填） | `setUserToken(token: String, expiresInMinutes: Int)` |
| iOS 原生 | `RingCloud(baseURL:appName:timeZone:accessKey:accessSecret:)`（0.4.7 起渠道凭证构造必填） | `setUserToken(_ token: String, expiresInMinutes: Int) throws` |

**Android 原生渠道凭证注入（0.4.7 起必填）**：服务端对 `/api/system/` 全部业务接口强制校验 `accessKey`/`accessSecret` 头，构造时传入；密钥必须由宿主运行时从可信来源读取：

```kotlin
// 从你自己的可信后端 / 安全存储获取，禁止硬编码进 APK 资源或代码
val accessKey = mySecureStore.readAccessKey()
val accessSecret = mySecureStore.readAccessSecret()
val cloud = RingCloud(
    "https://api.longvon.com", "<龙汾分配的appName>", "Asia/Shanghai",
    accessKey, accessSecret,            // 0.4.7 起必填，缺失即 INVALID_CHANNEL_CREDENTIALS
    appVersion = "1.0.0", language = "zh"
)
cloud.setUserToken(access_token, expires_in)   // expires_in 单位分钟
cloud.bindDevice(mac)                          // 工作线程调用
```

> 密钥不得出现在日志、截图、工单附件；SDK 内部对 `accessSecret` 做脱敏，永不落盘。Demo 的 `CloudSession.snapshot()` 提供了从渠道配置快照注入的参考实现。

```ts
// uni-app x 示例（其余端签名见上表）
import { createRingCloud, createLongvonCloudConfig } from '@/uni_modules/v19-ring-sdk'

const cloud = createRingCloud(createLongvonCloudConfig('<龙汾分配的appName>'))

// 方式一：直接设置（推荐，后台已换好 Token）
cloud.setUserToken(access_token, expires_in)     // expires_in 原样传，单位分钟

// 方式二：交给 SDK 托管异步取 Token
await cloud.authorize(async () => {
  const r = await myBackendApi.getRingToken()    // 你自己的授权接口
  return { access_token: r.access_token, expires_in: r.expires_in }
})

await cloud.bindDevice(actualMac)               // appName 为空会在这里被拒绝
```

`RingCloudConfig` 字段（`createLongvonCloudConfig` 已填 `appName` 与生产 HTTPS 网关，其余可按需覆盖）：

| 字段 | 默认 | 说明 |
| --- | --- | --- |
| `apiBaseUrl` | `https://api.longvon.com` | 生产网关；本地联调可覆盖，必须 HTTPS |
| `appName` | — | **必填**，OEM 归属键 |
| `language` / `timeZone` | 空 | 公共头 `My-Language` / `TimeZone` |
| `appVersion` / `system` | 空 | 设备头，运营统计用 |
| `timeoutMs` | 15000 | 单次请求超时 |
| `uploadRetries` | 3 | 仅传输层失败（网络异常/HTTP 5xx）重试；业务 `code!=200` 与 4xx 不重试 |

### 3.3 上传与切换用户

```ts
const device = new RingUploadDevice()
device.mac = actualMac                 // AA:BB:CC:DD:EE:FF，SDK 自动转大写
device.firmwareVersion = firmwareVersion   // 建议用 getFirmwareVersion() 实读

const row = new RingSpo2Sample()
row.devTime = ringMillis(sampleTimeMs)     // 13 位毫秒字符串，不要传秒或 number
row.mySpO2 = '98'

await cloud.uploadSpo2(device, [row])
```

| 数据 | 方法 | 记录类型 |
| --- | --- | --- |
| 睡眠基础 / RRI（type=5） | `uploadBase(device, rows, active)` | `RingBaseSample` |
| 血氧 | `uploadSpo2` | `RingSpo2Sample`（`mySpO2` 字符串） |
| 体温 | `uploadTemperature` | `RingTemperatureSample` |
| 步数 | `uploadSteps` | `RingStepsSample` |
| OSA | `uploadOsa` | `RingOsaBatch` + `RingOsaSample`（`myspo2` 整数） |

**用户切换/退出登录必须** `cloud.clearUserToken()`（原生同名方法），或销毁实例重新授权——否则旧用户的 Token 会继续发请求，造成数据串户。

> SDK 不实现账号登录、用户归属校验、渠道 Token 获取或算法结果查询；这些全在渠道后台。SDK 也不自动重试写操作、不自动删除戒指历史，避免重复写入与丢数据。

---

## 4. 调用链路 B：渠道 Token → 后台查询算法结果

```
渠道后台：loginChannel()  [apiUsername/apiPassword 用 channelPublicKey 分别 RSA 加密]
        → POST /api/auth/get-channel-token → access_token（内存保存）
        → query(kind, params)  [Header 同时带 Authorization + accessKey + accessSecret]
        → { records, nextVersion, mayHaveMore }
        → 按自己的用户授权过滤后，只把该用户可读结果返回给 App
```

### 4.1 渠道登录

```js
await lf.loginChannel()   // 账号、密码分别 RSA 加密；失败抛 CHANNEL_LOGIN_REQUIRED 等
```

- 接口：`POST /api/auth/get-channel-token`
- Header：`Content-Type`、``accessKey``、``accessSecret``、`My-Language`（可选）
- Body：`{ "username": "<RSA(channelPublicKey, apiUsername)>", "password": "<RSA(channelPublicKey, apiPassword)>" }`
- 验证码仅在传入 `captcha = { code, uuid }` 时携带
- **渠道后台账号还必须具备对应接口权限**；权限不足时即使 Token 与密钥正确也查不到数据
- 注意服务端有「1 秒内重复提交」限制，登录请做防抖/缓存，不要每次查询都重新登录

### 4.2 查询九类结果

```js
const r = await lf.query('stress', {
  phonenumber: verifiedUserId,        // 必须与换用户 Token 时的 username 明文一致
  devTimeStart: '1794614400000',      // 13 位毫秒字符串
  devTimeEnd:   '1794700799999',
  lastVersion:  '0'                   // 增量游标，首次传 '0'
})
// r = { records, nextVersion, mayHaveMore }
// 先持久化本批数据，再保存游标
```

| `kind` | 接口路径 | 时间参数 |
| --- | --- | --- |
| `heartRate` / `temperature` / `spo2` / `steps` / `stress` / `momentum` / `rri` | `hr-data` / `temp-data` / `spo2-data` / `step-data` / `stress-data` / `momentum-one-minute-data` / `rri-ten-minute-data` | `phonenumber` + `devTimeStart` + `devTimeEnd` |
| `sleep` | `sleep-data` | `phonenumber` + `devTime`（单批上限 10 条） |
| `osa` | `osa-data` | `phonenumber` + `devTime`，**无游标** |

Header 约定（官方 §13.2）：`Content-Type`、**`Authorization: Bearer <渠道Token>`**、**`accessKey`**、**`accessSecret`**、`TimeZone`（OSA 结果计算会读取）、`My-Language`（可选）。渠道数据范围由服务端按 `accessKey/accessSecret` 自动确定，**无需传 `tenantId`**。

分页注意：
- 列表类满 1000 条（sleep 满 10 条）时 `mayHaveMore=true`，取本批最大 `stamp` 作为下次 `lastVersion` 继续拉，直到不足满批。SDK 用 `BigInt` 比较游标，满批却未前进会抛 `CURSOR_DID_NOT_ADVANCE` 防止死循环。
- `rri` 查询区间超过 24 小时，服务端只返回结束时间前最近 24 小时。
- **游标是服务端入库时间 `stamp`**，若多条记录 `stamp` 相同，严格大于游标可能漏数——联调时须向服务方确认分页契约，不要把它当无损同步保证。
- 可选查询结果缓存：`new RingChannelClient(config, fetch, { queryCacheTtlMs, queryCacheMaxEntries })`，默认关闭（ttl=0）；登录换 Token 会自动清空缓存。

---

## 5. RSA 加密规范（对齐官方 §25，服务端本地执行）

**不是远程加密接口**——不要为加密去调任何第三方 HTTP 服务，尤其不要把渠道明文密码发给外部「加密接口」。

| 项目 | 值 |
| --- | --- |
| 算法 / 长度 | RSA **1024 bit** |
| 填充 | PKCS#1 v1.5（Java `RSA/ECB/PKCS1Padding`） |
| 公钥格式 | X.509 SubjectPublicKeyInfo（DER 的 Base64 字符串），**传入的是公钥不是私钥** |
| 明文编码 | UTF-8，单次 ≤ **117 字节** |
| 密文编码 | 标准 Base64（**不用 URL-safe**） |

SDK 已提供实现，勿重复造轮子：

```js
const { encryptRsa } = require('./server-sdk/index.cjs')
const cipher = encryptRsa(plaintext, publicKeyBase64)
```

`encryptRsa` 会校验非 RSA / 非 1024 位公钥并抛 `EXPECTED_RSA_1024_SPKI`，明文为空或超 117 字节抛 `INVALID_RSA_PLAINTEXT_LENGTH`。PKCS#1 v1.5 每次随机填充，**相同明文得到不同密文是正常的**，不要比较密文，以接口能否成功解密为准。

> 公钥与加密参数以渠道交付为准。示例的 `encryptRsa` 仅适用于用户侧也使用同一 RSA 规范的环境；若服务方另行提供 `userPublicKey`，按上述规范替换即可。Java 实现见官方 §25.1，Node 实现见 §25.2。

---

## 6. 错误码速查

| 错误 | 阶段 | 排查 |
| --- | --- | --- |
| `CHANNEL_CONFIGURATION_REQUIRED` | 初始化 | `accessKey`/`accessSecret`/`appName` 有空值或含换行 |
| `CHANNEL_CONFIG_INVALID` | 读配置 | 外部文件缺 `channel` 段；或 `RING_CHANNEL_CONFIG` 指向的文件不存在 |
| `INVALID_API_BASE_URL` | 初始化 | 地址不是 HTTPS / 内嵌了账号 / 带查询串或 hash |
| `CHANNEL_LOGIN_REQUIRED` / `CAPTCHA_UUID_REQUIRED` | 渠道登录 | 密文为空；传了验证码 code 却缺 uuid |
| `USERNAME_REQUIRED` | 换用户 Token | 加密后的 username 为空 |
| `INVALID_TOKEN_RESPONSE` | 换 Token | 响应无 `access_token`，或 `expires_in` 非正整数 |
| `CHANNEL_TOKEN_REQUIRED_OR_EXPIRED` | 查询 | 未 `loginChannel()` 或 Token 已过期 → 重新登录 |
| `UNKNOWN_HEALTH_QUERY` | 查询 | `kind` 不在九类之内 |
| `PHONENUMBER_REQUIRED` / `INVALID_DEV_TIME` | 查询 | 用户标识为空；时间不是 13 位毫秒**字符串** |
| `INVALID_TIME_RANGE` / `INVALID_VERSION` | 查询 | 起止时间倒置；游标非纯数字字符串 |
| `CURSOR_DID_NOT_ADVANCE` | 查询 | 满批但 `stamp` 未前进 → 与服务方核对分页契约 |
| `INVALID_USER_TOKEN` | App 注入 | Token 含空白字符，或 `expiresInMinutes` 非正整数 |
| `INVALID_CLOUD_CONFIG: appName` | App 绑定/上传 | `RingCloudConfig.appName` 为空，用 `createLongvonCloudConfig(appName)` |
| `AUTHORIZATION_SUPERSEDED` | App 授权 | 授权过程中用户切换/重新授权，旧异步结果被丢弃（预期行为） |
| `Ring API <path>: HTTP <status>, business code <code>` | 任一 | `RingApiError` 带 `httpStatus` 与 `businessCode`；区分鉴权失效、重复提交、业务失败 |

**提交工单时**：提供请求时间、接口路径、业务响应与错误串；**不要附 `accessSecret`、完整 Token、账号密码**（官方 §1 亦明确此要求）。SDK 的日志脱敏会屏蔽 `token|password|accessSecret|secret|authorization` 值，但渠道侧自己的日志需自行落实。

---

## 7. 安全红线（上架前逐项确认）

1. **渠道密钥绝不下发 App**：`accessKey`/`accessSecret`/渠道账号密码/RSA 公钥只在后台；App 只拿用户 Token。
2. **密钥不进源码与交付包**：`ring-channel.local.json` 已被 `.gitignore` 忽略，打包脚本只收 `ring-config.json` 与空模板 `ring-api-config.json`。交付前用 `git check-ignore -v config/ring-channel.local.json` 复核。
3. **全站 HTTPS + 证书校验**：SDK 强制 `https:` 且 `redirect:'error'`；小程序 `request` 合法域名须预先配置；iOS ATS 正确；禁止忽略证书错误。
4. **后台先校验自己的登录会话**，确认用户与渠道归属后再换 Token；`phonenumber` 不得取自不可信请求字段，避免越权查他人健康数据。
5. **健康数据属敏感个人信息**（《个人信息保护法》§28）：传输加密、访问范围按用户授权限制、隐私政策声明并取得单独同意（§29）；日志与埋点不落明文敏感字段。
6. **Token 生命周期**：用户切换调用 `clearUserToken()`；不要把 `expires_in` 当秒；不要长期缓存渠道 Token 跨实例共享。
7. **权限与合规声明**：渠道后台账号须具备对应接口权限；App 侧隐私清单与实际采集一致；若健康功能宣称「评估/诊断」，需另行评估医疗器械资质，SDK 与渠道接口均不提供该背书。

---

## 8. 联调验收清单（渠道 + App 双方）

| # | 检查项 | 期望 |
| --- | --- | --- |
| 1 | 配置文件与环境变量优先级 | `RING_CHANNEL_CONFIG` 生效、非空 `RING_LONGFEN_*` 覆盖文件值、空串回落文件 |
| 2 | 渠道登录 | `loginChannel()` 成功，1 秒内重复提交不触发 |
| 3 | 用户 Token | `issueUserToken()` 返回 `access_token` 与正整数 `expires_in`（分钟） |
| 4 | App 注入 | `setUserToken(token, expires_in)` 原样传分钟；`bindDevice` 返回 `code=200` |
| 5 | 六类上传 | 绑定 + 六类（含 RRI `type=5` 每样本单值）各成功一次；`devTime` 13 位、MAC 大写 |
| 6 | 九类查询 | 每类至少一次成功；`sleep`/`osa` 用 `devTime`，其余用区间；游标递增正确 |
| 7 | 用户切换 | `clearUserToken()` 后旧 Token 不再发请求 |
| 8 | 失败路径 | 缺 `appName`、Token 过期、时间格式错、非 HTTPS 各自抛出对应错误码，无静默成功 |
| 9 | 安全 | 交付包/仓库/日志中不含 `accessSecret` 与完整 Token |

**验证状态说明**（如实标注）：`server-sdk` 与 `examples/server/channel.cjs` 的逻辑由模拟网关测试覆盖（会话隔离、迟到授权、绑定、六类上传、HTTP/业务错误、八类查询）；使用外部凭证文件对 `https://api.longvon.com` 执行过渠道登录与九类查询（`rri`/`sleep` 在该账号窗口无数据、`osa` 少量）。真机 01.08.05 已用真实用户 Token 完成绑定与六类历史上传（五类 1915 条、RRI 1543 条 `type=5` 单值，均 `code=200`）。**真机端侧云调用、各渠道自有网关、正式凭证联调仍需渠道方执行**；本文为配置与调用规范，不代替真机验收。

---

## 9. 影响端范围

| 范围 | 说明 |
| --- | --- |
| **渠道后台（Node.js 18+）** | 本文 §1–§2、§4–§6 的全部配置与调用；唯一持有渠道密钥的地方 |
| **App 全端**（uni-app x / 经典 uni-app / 鸿蒙 / Android / iOS 原生） | §3 的用户 Token 注入、绑定与上传；`setUserToken` 在 0.4.4 四端统一为 `expiresInMinutes` |
| **SDK 交付包** | 不含渠道密钥；`ring-api-config.json` 为空模板，需渠道按 §2.2 自行创建本地密钥文件 |
| **不在本文范围** | BLE 连接/协议、固件 DFU、算法实现、真机联调执行 |

> 变更接口字段或发现渠道契约不一致时，请输出「接口变更提单」交后端/服务方评审，不私自改动契约。
