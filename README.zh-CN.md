# V19 Ring SDK · 鸿蒙原生渠道交付包 0.5.8

> SDK **0.5.8** · 交付日期：2026-12-17
> 适用对象：渠道 App 的 HarmonyOS NEXT 开发、集成与测试团队。
> English: [README.md](README.md)

本包提供 鸿蒙原生 SDK 的 **字节码 HAR（.abc + .d.ets，无实现源码）**、配置模板、最小代码示例与**中英双语对接文档**。
授权凭证（`accessKey` / `accessSecret`）由宿主 App 在运行时外部注入，SDK 与本包内**不含任何渠道凭证**。

---

## 一、包内容

| 目录 | 文件 | 说明 |
|---|---|---|
| `har/` | `v19-ring-sdk-0.5.8.har` | SDK 二进制，集成到渠道 App |
| `har/` | `v19-ring-sdk-0.5.8.har.sha256` | 单文件校验值 |
| `config/` | `ring-config.json` | BLE 连接参数配置模板 |
| `config/` | `ring-api-config.json` | 云端 API 配置模板（空值，需填写自己的地址） |
| `examples/harmony/RingExample.ets` | — | 最小调用示例 |
| `docs/zh-CN/`、`docs/en/` | 01–10 + README | 中英双语对接文档，一一对应 |
| `MANIFEST.txt` | — | 版本、产物校验值与文件清单 |
| `SHA256SUMS.txt` | — | 全部文件校验值 |

## 二、快速开始

1. 校验完整性：`sha256sum -c SHA256SUMS.txt`
2. 集成二进制：
   - Android：把 `v19-ring-sdk-0.5.8.har` 放入 `app/libs/`，在 `build.gradle.kts` 添加 `"@v19/ring-sdk": "file:./har/v19-ring-sdk-0.5.8.har"`
   - Harmony：在宿主 `oh-package.json5` 声明依赖 `"@v19/ring-sdk": "file:./har/v19-ring-sdk-0.5.8.har"`
3. 放入配置：把 `config/ring-config.json` 放到 App 配置目录（Android 为 `app/src/main/assets/`）。
4. 注入凭证：运行时提供 `accessKey` / `accessSecret`，**禁止硬编码到 SDK 或资源文件**。
5. 参照 `examples/harmony/RingExample.ets` 与 `docs/zh-CN/07-platform-integration.md` 接入。

## 三、文档导读

中英双语位于 `docs/zh-CN/` 与 `docs/en/`，编号一一对应：

| 编号 | 文档 | 主题 |
|---|---|---|
| 01 | SDK 概览与交付形态 | 是什么、支持哪些端、交付物长什么样 |
| 02 | 快速开始 | 几分钟跑通扫描→连接→读取→上传 |
| 03 | 授权与凭据注入 | 凭据分类、Token 换取、注入方式 |
| 04 | 门面 API 参考 | `RingSdk` / `RingCloud` 每个方法与约束 |
| 05 | BLE 协议与命令 | 0xAA 帧、命令字、解析、红光/红外、固件回退（Q6） |
| 06 | 云端 HTTP 接口 | 绑定 / 六类上报 / 九类查询 / 公共头 |
| 07 | 平台集成指南 | Android / iOS / Harmony / uni-app x |
| 08 | 错误码与排查 | 常见错误码与处理 |
| 09 | 常见问题 | 连接、权限、解绑、超时、固件门槛 |
| 10 | 版本变更摘要 | 0.4.x → 0.5.8 对外可见变更 |

## 四、0.5.8 关键变更（对接必读）

> **0.5.8 字节码 HAR 真重编**：由 DevEco hvigor `assembleHar`（`byteCodeHar=true` + `useNormalizedOHMUrl=true`）从本仓库核心真相源真重编，仅含 `modules.abc` + `.d.ets` 声明、无实现源码；字节码扫描命中 `WRITE_BUSY` / `cancelPendingWrite` / `get-token-sdk`，确认写忙清槽修复与 Token 修复均在包内。HAR SHA256 `1151d361…`。

1. **固件升级地址查询**：`getFirmwareDownloadPath(deviceMac, versionNum)` 改为 Header 带 `devMac`、Body 仅 `versionNum`。
2. **固件版本自动回退（Q6）**：`AA 64 00` 末 4 字节全 0 时 SDK 自动直读 GATT DIS `0x2A26`；`getFirmwareVersion()` 返回 `RingFirmwareInfo` 含 `source`（`0x64` / `DIS`）。
3. **RRI 校验收紧（Q2）**：`baseDataRecord` type=5 仅接受每样本单值整数字符串。
4. **Token 链路可靠性（0.5.3）**：SDK 侧超时兜底、传输层重试与并发 `authorize()` 单飞；该项仅作用于 UTS 共享层，原生 AAR 不受影响。

## 五、边界与注意

- 本包仅含 鸿蒙原生 端产物；iOS 0.5.3 XCFramework 二进制交付包已提供（`dist/v19-ring-sdk-ios-0.5.3.zip`）；uni-app x 需 UTS 插件（源码交付，另行提供）。
- SDK 不含实现源码（鸿蒙原生端）；`config/ring-api-config.json` 为空模板，渠道需自行填写 API 地址与 `appName`。
- `getUserToken(...)` 的密码由 SDK 内置，**不是**调用方传入参数。
