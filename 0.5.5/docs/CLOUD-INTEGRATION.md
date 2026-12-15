# 戒指 SDK 云端接入

> 渠道 key 的申请、配置（文件 / 环境变量）、两类 Token 调用、RSA 加密与安全红线，见专项文档：[渠道Key配置与调用说明.md](渠道Key配置与调用说明.md)。

接口契约见《SDK_API对外接口文档》。移动端 SDK 使用用户 Token；合作方后台使用独立的渠道 Token。每个渠道在后台创建独立的 `RingChannelClient`，每个渠道／用户组合在 App 创建独立的云端 SDK 实例。用户切换时调用 `clearUserToken()` 或销毁实例并重新授权。

| 能力 | 入口 | 说明 |
| --- | --- | --- |
| 绑定与六类上传（含 RRI `type=5`） | uni-app x / 经典 uni-app：`createRingCloud`；鸿蒙 HAR：`createRingCloud`；Android：`RingCloud`；iOS：`RingCloud` | 用户 Token 由合作方后台换取 |
| 渠道登录、九类算法结果查询 | `server-sdk/index.cjs`（Node.js 18+ 后台） | 只在后台执行，渠道密钥不下发 App |
| 自动同步戒指历史 | Android 0.3.6 起提供 `RingHistoryUploader`（当前 0.3.11）；其他端仍无 | Android 显式选择六类（含心率 RRI）后串行读取并上传；其他端由业务自行决定采集、去重和上传时机 |

Android 需要 `INTERNET` 权限并使用工作线程调用 `RingCloud`；iOS 只接受 HTTPS；鸿蒙宿主需声明 `ohos.permission.INTERNET`。移动端 SDK 不实现账号登录、用户归属校验、渠道 Token 获取或算法结果查询。

渠道密钥不写入 SDK 源码和发布包，由渠道开发人员维护在 SDK 之外的外部文件中：默认 `config/ring-channel.local.json`（已加入 `.gitignore`，打包脚本只收 `ring-config.json` 和空模板 `ring-api-config.json`），也可用环境变量 `RING_CHANNEL_CONFIG` 指向宿主自己的密钥文件；同名环境变量（`RING_LONGFEN_*`）优先于文件值。该文件允许 `//` 与 `/* */` 注释，读取时会先移除注释再解析。当前字段：

| 字段 | 含义 |
| --- | --- |
| `channel.accessKey` / `channel.accessSecret` | 获取用户 Token 的渠道凭证 |
| `channel.appName` | 应用标识，当前为 `MATEYOU` |
| `channel.apiUsername` / `channel.apiPassword` | 渠道 API 账号，登录前按第 25 节 RSA 规范加密 |
| `channel.channelPublicKey` / `channel.userPublicKey` | RSA 1024 公钥（Base64/SPKI）。渠道登录公钥已按文档填入；用户 Token 的公钥待服务方提供 |
| `channel.apiBaseUrl` / `channel.authBaseUrl` | 已填 `https://api.longvon.com`；文档给出的是 `http://` 地址，实测会 301 到 HTTPS，SDK 只接受 HTTPS。`authBaseUrl` 留空时回退 `apiBaseUrl` |
| `channel.timeZone` / `channel.language` | 时区与提示语言 |
| `testAccount.account` / `testAccount.password` | 联调测试用户账号，仅本地使用 |

龙汾配置读取示例见 `examples/server/channel.cjs`；示例代码不含凭证。后台先校验自己 App 的登录会话并确认渠道与用户归属，再按文档要求加密该用户的唯一标识并换取用户 Token。App 通过合作方自己的授权接口获取用户 Token；`expires_in` 是分钟，获取后尽快交给 SDK。不要把渠道密钥或渠道账号密码下发到 App。渠道登录使用第 25 节规范，用户 RSA 的公钥及参数以渠道交付为准；示例仅适用于用户也使用同一 RSA 规范的环境。

`config/ring-api-config.json` 是非敏感配置模板。地址须为 HTTPS（龙汾填 `https://api.longvon.com`；文档中的 `http://` 会 301 跳转，SDK 不接受明文 HTTP），可保留网关前缀；SDK 拼接文档中的完整接口路径，配置的前缀不应重复包含 `/api`。认证地址由后台配置。App 的业务地址需指向可信网关，避免跨域重定向。

## uni-app x / 经典 uni-app / 鸿蒙

uni-app x 从 `@/uni_modules/v19-ring-sdk` 导入，经典 uni-app 从模块的 `js_sdk/index.js` 导入，鸿蒙原生从 HAR 的 `@v19/ring-sdk` 导入。鸿蒙 HAR 自身不声明权限，宿主 `module.json5` 需声明 `ohos.permission.INTERNET`（以及蓝牙权限）。

```ts
const cfg = new RingCloudConfig()
cfg.apiBaseUrl = settings.apiBaseUrl
cfg.appName = settings.appName
cfg.timeZone = settings.timeZone
const cloud = createRingCloud(cfg)
await cloud.authorize(fetchUserTokenFromPartnerBackend)
await cloud.bindDevice(actualMac)

const device = new RingUploadDevice()
device.mac = actualMac
device.firmwareVersion = firmwareVersion
const row = new RingSpo2Sample()
row.devTime = ringMillis(sampleTimeMs)
row.mySpO2 = '98'
await cloud.uploadSpo2(device, [row])
```

`authorize` 接收返回 `RingCloudToken` 的异步函数，也可用 `setUserToken(token, expiresInMinutes)` 直接设置。真实设备 MAC 应来自经确认的设备资料或广播解析，不能将 iOS 的 BLE 标识当作 MAC。

| 数据 | 接口 | 数据类型 |
| --- | --- | --- |
| 睡眠基础数据、RRI | `uploadBase(device, rows, active)` | RingBaseSample |
| 血氧 | `uploadSpo2(device, rows)` | RingSpo2Sample（`mySpO2` 字符串） |
| 体温 | `uploadTemperature(device, rows)` | RingTemperatureSample |
| 步数 | `uploadSteps(device, rows)` | RingStepsSample |
| OSA | `uploadOsa(device, batches)` | RingOsaBatch + RingOsaSample（`myspo2` 整数） |

Android 原生：`RingCloud(baseUrl, appName, timeZone, accessKey, accessSecret)`（0.4.7 起渠道凭证构造必填），在工作线程调用 `bindDevice`、`upload(RingUpload, mac, JSONArray)`。iOS 原生：`RingCloud(baseURL:appName:timeZone:accessKey:accessSecret:)`（源码 0.4.7 起渠道凭证构造必填），从主线程设置令牌并调用 `bindDevice`、`upload`，采用完成回调。两端凭证均须由宿主运行时从可信来源读取，严禁硬编码。两端都由宿主从后台取回用户 Token，再调用 `setUserToken`。原生上传记录字段遵循 API 文档；不会代填用户、租户或算法统计字段。`appName` 是 OEM 渠道归属键，0.4.0 起四端一致：Android/iOS 原生与 UTS/JS/鸿蒙在绑定及带设备上传前校验，留空抛 `INVALID_CLOUD_CONFIG: appName`，不静默使用默认租户。

基础数据按相同 `type` 分批上传。上传返回的是业务处理结果，算法可能尚未完成。SDK 不自动重试或删戒指历史，避免重复写入和丢数据。体温保留已确认的上报口径，避免与服务器重复换算。不要把不同采集时刻的步数、距离、卡路里合并为同一记录。

## BLE 睡眠原始数据

Web 参考代码将 `0x61/0x35` 的连续样本按小端 uint32 读取。确认设备使用相同时间布局后可显式调用 `sleepBaseFromContinuousHistory(packets)`，把完整的 `byte-length` 分包转换成 `type=4` 的记录；需要共同起始时间、间隔以及连续完整的分包。该转换未经过本轮设备实测，只在满足校验时返回数据。其他历史类型仍需按确认过的设备采样口径构造上传记录。

### Android 历史数据同步（0.3.6 起，0.3.10 新增 RRI）

Android AAR 新增 `RingHistoryUploader`：传入已注入 Token 的 `RingCloud`、已连接的 `RingSdk`、设备 MAC 与固件版本，调用 `sync(kinds, progress, done)` 即按官方接口读取并上传历史。类型与转换口径见 `SDK功能清单.md` §7.1；0.3.10 起 `HistoryUploadKind.HEART_RATE` 读取 `0x8A` RRI 并按 `baseDataRecord type=5` 每样本单值上报。该编排只在 Android 提供；UTS/iOS/Harmony 已同步 `getRriHistory()` 命令与 `0x8A` 解析，但仍由业务自行组装上传。

同步不会自动删除设备历史，也不会在失败后自动重试；布局不符、运动三类长度不一致会明确报错。0.3.9 起单批超过 500 条会自动顺序分批，任一批失败立即停止；历史帧长度取 `b[5]`。体温遵循官方接口文档不做客户端换算，255 作为无效占位值过滤。云端 `msg` 会进入错误文本；若绑定接口返回“账号已绑定一个同样类型的设备”，同步继续按 `devMac` 上传，由数据接口给出最终归属结果。真机 01.08.05 验证：RRI 23 包，首轮 1479 条、1.10.12 正式包复验 1543 条 `type=5` 单值记录，服务端均 `code=200`；官方文档 §5.1 的逗号分隔示例在该服务端返回 `code=500`，不可照抄。

## 查询算法结果

后台使用 Node.js 18+ 的 `server-sdk/index.cjs` 调用 `loginChannel` 和 `query(kind, params)`。支持 `heartRate`、`temperature`、`spo2`、`steps`、`sleep`、`stress`、`osa`、`momentum`、`rri`。通用列表查询必须提供 `phonenumber`、`devTimeStart`、`devTimeEnd`（13 位毫秒字符串）；`sleep`／`osa` 改为必填 `phonenumber` 加 `devTime`。`rri` 查询区间超过 24 小时时服务端只返回结束时间前最近 24 小时。业务后台应按自己的用户授权限制访问范围，只向 App 返回该用户可读结果。SDK 返回 `records`、`nextVersion`、`mayHaveMore`；先持久化本批数据，再保存游标。OSA 按用户和日期查，无游标。若满批内发现相同游标或服务端查询不是按游标顺序分页，严格大于游标可能漏数；实际部署需向服务方确认分页契约，不应把该游标视为无损同步保证。

验证状态：模拟网关测试覆盖会话隔离、迟到授权、绑定、六类上传、HTTP／业务错误和八类查询；使用外部凭证文件对 `https://api.longvon.com` 执行了渠道登录与九类查询（其中 `rri`／`sleep` 在该账号窗口无数据，`osa` 少量）。真机 01.08.05 已用真实用户 Token 完成设备绑定与六类历史上传：五类 1915 条 + RRI 首轮 1479 条 / 正式包复验 1543 条均 `code=200`；删除类接口仍主要为模拟验证。当前 Windows 主机未构建 Xcode／DevEco 二进制产物，HBuilderX 自定义基座未验证；Android AAR 与 Demo APK 已构建并真机验证。
