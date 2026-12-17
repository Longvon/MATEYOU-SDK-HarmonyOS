# 01 · SDK 概览与交付形态

> 基线：SDK 0.5.8 · [返回索引](README.md) · [English](../en/01-overview.md)

## 1. 它是什么

MATEYOU-SDK 是面向渠道合作伙伴与 OEM 客户的智能戒指蓝牙接入 SDK，基于 V08 固件协议。它把协议、会话、传输、云端上传收敛到一份核心源码，再生成各平台产物，保证跨端行为一致。

**核心架构约束**：SDK 只有功能代码，授权由宿主外部提供。SDK 不含任何真实凭证，不持久化、不写日志、不回显凭证。

## 2. 四层能力

| 层 | 组成 | 职责 | 不做什么 |
| --- | --- | --- | --- |
| ① 设备连接层 | `RingSdk` 门面、`RingDriver`、`RingBle` | 蓝牙状态/扫描/连接/GATT 订阅/分包写入/断连 | 不做账号登录、不做云端上报 |
| ② 协议会话层 | `RingSession`、`RingHistoryFramer`、`RingCommands` | 命令排队、响应匹配、多包重组、超时与代际隔离 | 不自动重试、不猜测未知字节含义 |
| ③ 云端上传层 | `RingCloudClient`、`createRingCloud` | Token 管理、绑定/解绑、六类数据上报、固件路径、模块开关 | 不走 0xAA 指令 |
| ④ 服务端查询层 | `server-sdk` 的 `RingChannelClient`（Node.js 18+） | 渠道登录、用户 Token、九类算法结果查询 | 不读环境变量、不落盘、不自动重试 |

## 3. 能力清单（摘要）

| 类别 | 能力 |
| --- | --- |
| 连接 | 蓝牙开关查询/请求、扫描、连接、断连、自动重连（默认开启）、解除系统配对、固件版本读取 |
| 测量 | 心率、血氧、体温、HRV、呼吸率、佩戴、三轴加速度、快检、OSA 持续监测 |
| 原始流 | 绿光流（25/50/100 Hz）、血糖原始采集、红光/红外光流（固件 ≥ 01.08.06） |
| 历史 | 六类历史「读 → 解析 → 上传 → 删除」（仅 `code=200` 才删） |
| 云端 | 绑定/解绑、六类数据上报、固件升级包地址查询、模块开关查询 |
| 服务端 | 渠道登录、用户 Token、九类健康数据算法结果查询（分页） |
| 可观测 | 结构化日志 `setLogSink` / `logEvent`，敏感字段自动脱敏 |

## 4. 交付形态

| 交付包 | 平台 | 含源码 | 接入方式 |
| --- | --- | --- | --- |
| `v19-ring-sdk-android-0.5.7` | Android（minSdk 23） | 否 | AAR 二进制 + 中英双语文档；`implementation(files("libs/v19-ring-sdk-0.5.7.aar"))` |
| `v19-ring-sdk-harmony-0.5.6` | HarmonyOS NEXT（API 23 / 6.1） | 否（字节码 `.abc` + `.d.ets`） | 字节码 HAR + 中英双语文档；`oh-package.json5` 声明 `file:` 依赖 |
| `v19-ring-sdk-ios-0.5.6` | iOS 15+（二进制）/ iOS 13+（源码） | 源码 / 二进制 | XCFramework 二进制（真机 arm64 + 模拟器 arm64/x86_64）+ 中英双语文档，拖入 Xcode 即可；旧系统用 Swift Package 源码自编译 |
| uni-app x UTS 插件 | Android / iOS / HarmonyOS | **是** | 放入 `uni_modules`，HBuilderX 自定义基座编译 |
| Node.js `server-sdk` | Node.js 18+ | 是 | 复制到后台工程 |

> **uni-app x 说明**：DCloud 的 UTS 插件以源码形态分发，由宿主 HBuilderX 打包时编译为原生二进制。这是平台机制决定的，无法提供「无源码的 uniappx 插件包」。若客户要求无源码，应改用对应原生 AAR / XCFramework。

## 5. SDK 与宿主职责边界

| SDK 完成 | 宿主 App 完成 |
| --- | --- |
| BLE 状态/扫描/连接/重连、GATT 订阅与分包写入 | 平台权限申请、设备 UI 选择 |
| 0xAA 帧构造与解析、命令工厂、会话队列与代际隔离 | 用户标识与凭证的持有、RSA 加密、Token 的安全存储与注入 |
| 历史多包重组、绿光/血糖/OSA/红光采集编排 | 模块开关表注入、DFU 烧录与进度 UI |
| 云端绑定/上传/查询、日志脱敏 | 算法结果查询（走 Node 后台 `server-sdk`） |

**三条解绑互不等价**：设备 `unbind` 指令 / 云端 `unbindDevice()` / 系统配对 `removePairing()`。标准顺序：云端解绑 → `disconnect()` → 解除系统配对。

## 6. 明确不做

- DFU 下载烧录的实际执行（仅提供升级包地址查询）
- 血糖浓度、睡眠分期等算法结果（走服务端查询）
- 账号注册（走宿主后台）
- 在未知字节含义上臆造协议语义
