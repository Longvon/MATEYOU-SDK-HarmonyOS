# 08 · 错误码与排查

> 基线：SDK 0.5.3 · [返回索引](README.md) · [English](../en/08-error-codes.md)

## 1. 授权与配置类

| 错误码 | 阶段 | 含义与排查 |
| --- | --- | --- |
| `CHANNEL_CONFIGURATION_REQUIRED` | 初始化 | `accessKey` / `accessSecret` / `appName` 有空值或含换行 |
| `INVALID_API_BASE_URL` | 初始化 | 非 HTTPS / 内嵌账号 / 带查询串或 hash |
| `INVALID_CLOUD_CONFIG: appName` | 绑定 | `appName` 为空，四端强制校验，数据不会静默落到其他租户 |
| `CHANNEL_LOGIN_REQUIRED` | 渠道登录 | 密文为空，需先调 `loginChannel()` |
| `EXPECTED_RSA_1024_SPKI` | RSA 加密 | 公钥不是 RSA 1024 位 X.509 SPKI |
| `API_TIMEOUT: <ms>ms` | 换 Token / 业务请求 | **0.5.3 新增**：SDK 侧超时兜底触发（已耗尽 `tokenRetries` / `uploadRetries`）。真实网络问题或 `timeoutMs` 过小；0.5.2 及以前宿主未实现超时时会永久挂起，现必有确定上限 |
| `INVALID_TOKEN_RETRIES` | 初始化 | **0.5.3 新增**：`config.tokenRetries` 不是 0~5 的整数 |
| `AUTHORIZATION_SUPERSEDED` | 换 Token | 换 Token 期间被 `force=true` / `setUserToken()` / `clearUserToken()` 抢占。**0.5.3 起普通并发不再触发**；若宿主把该错误映射为「凭证超时」，请检查是否并发调用了 `authorize()` |
| `500 "AccessKey is required"` | 服务端 | `/api/system/` 请求缺 `accessKey`/`accessSecret` 公共头 |

## 2. 连接与协议类

| 错误 / 状态 | 含义与排查 |
| --- | --- |
| `failure` | `RingPacket.status`，命令失败，不代表 Promise 失败 |
| `notWorn` | 设备未佩戴，测量数据无效 |
| 请求超时 | 协议无通用事务 ID，**必须重建连接**再重试，不要在旧连接上重试 |
| 拒绝帧 `FE` | 设备拒绝命令，SDK 已正确识别，勿当业务数据处理 |
| 配对失败 | 检查系统蓝牙开关、权限、设备是否已被其他连接占用 |
| 固件版本异常 | `AA 64 00` 返回全 0 时用 `getDeviceInfoStrings()` 走 GATT DIS |

## 3. 红光/红外光专用

| 错误码 | 含义与排查 |
| --- | --- |
| `FIRMWARE_TOO_OLD_FOR_RED_INFRARED` | 固件 < 01.08.06 或版本串非法；写命令前拒绝，需升级固件 |
| `INVALID_RED_INFRARED_PACKET_LENGTH` | 裸流长度非 4 倍数 / 空包 / >200 字节 |
| `USE_START_RED_INFRARED_LIGHT` | 直接 `request(AA DA 00)` 被拒，须走 `startRedInfraredLight()` |
| `NOT_READY_OR_BUSY` | 流互斥或命令队列在途（如 15 秒电量轮询窗口）。等待队列清空后重试，或避开轮询时刻点击 |

## 4. 数据与上传类

| 现象 | 排查 |
| --- | --- |
| 上传成功但历史未删除 | 设计如此：仅 `code=200` 才删除设备历史 |
| 查询结果为空 | 检查 `phonenumber` 与换 Token 时 `username` 明文是否一致；时间窗是否为 13 位毫秒字符串 |
| 查询被服务端拒绝 | 1 秒内重复提交限制，做防抖/缓存 |
| `mayHaveMore=true` | 列表满 1000 条（sleep 满 10），用 `nextVersion` 作游标翻页；OSA 无游标 |
| Token 过期后持续失败 | `expires_in` 单位是分钟，确认未误传秒；过期前向自己后台重新申请 |

## 5. 排查顺序建议

1. **先看日志**：用 `setLogSink` 接入结构化日志（带毫秒时间戳与级别，敏感字段自动脱敏）。
2. **确认版本**：SDK 版本、固件版本、`appName`、凭证是否在位。
3. **确认权限**：平台权限是否授予、系统蓝牙是否开启。
4. **确认口径**：`RingPacket.status` 是否成功、`expires_in` 单位、`kind` 词表是否混用。
5. **确认连接状态**：超时后是否已重建连接，流互斥是否已结束。

## 6. 提单前准备

向 SDK 交付方反馈问题时，请提供：

- SDK 版本 / Demo 版本 / 平台与系统版本 / 戒指固件版本
- 复现步骤与命令字节（hex）
- 脱敏后的日志片段（**去除手机号、Token、密钥**）
- `RingPacket.status` 与完整错误码
