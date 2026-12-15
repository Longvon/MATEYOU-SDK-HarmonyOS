# SDK 用户认证、设备绑定与健康数据上传 API

更新日期：2026-11-15。

> **接入凭证说明**
>
> 本文档涉及的 `accessKey`、`accessSecret`、渠道 API 账号和渠道 API 密码，均须向本文档提供方申请获取。接入方不得自行生成或使用未经提供方确认的凭证；具体凭证内容及适用环境以文档提供方交付的信息为准。

> **重要提示：单次测量状态码**
>
> 以下状态码用于表示设备单次测量的检测状态。客户端收到单次测量结果后，应结合状态码判断数据是否有效，并向用户展示相应提示。
>
> **字节位置**：这些码出现在测量命令回包的状态字节上——心率 `0x59` / 血氧 `0x5A` / 呼吸率 `0x5C`（SDK 约定）/ 快检 `0xD6` 为第 4 字节（`byte[3]`），体温 `0x51` / `0x0F` 为第 5 字节（`byte[4]`，由 SDK 约定）。
>
> **解析行为**：除 `249`（正常）外的 12 个码，SDK 解析器会将对应包标记为 `status=failure`，在 `values.errorCode` 保留数值码，并在 `errorName` 字段给出下表中的中文名，同时移除被污染的健康数值字段（如 `bpm` / `celsius`），避免异常码被当作有效心率或体温。
>
> **`249`（`0xF9`）= 功能正常、正在测量**。心率、血氧、呼吸率、体温和快检都需要一段时间连续测量，过程中设备会连续回传 `249`。SDK 将这些包统一标记为 `status=measuring`，在 `values.measurementStatus` 保留 `249` 供 App 显示“功能正常、测量中”，同时**过滤掉被污染的读数**（不出现 `bpm=249`、`respirationsPerMinute=249` 等），也不把它算作异常。`measuring` / `noData` 包只通过 `onPacket` 回传进度，不结束 `request`；直到收到去掉异常码之后的真实读数才完成请求并展示数值。
>
> 各端可通过导出的 `measurementStatusName(code)` / `isMeasurementError(code)` / `isMeasurementProgress(code)` / `applyMeasurementStatus(packet, code, valueKeys)` 做判定、取中文名与统一过滤。

| 状态码 | 状态含义 | 是否异常 |
| ---: | --- | :---: |
| `243` | 活动状态未开启检测 | 是 |
| `244` | OSA 功能被开启 | 是 |
| `245` | 硬故障 | 是 |
| `246` | 非活体 | 是 |
| `247` | 戒指被平放 | 是 |
| `248` | 传感器忙 | 是 |
| `249` | 正常 | 否（测量过程中为 measuring 进度，过滤读数） |
| `250` | 功能被关闭 | 是 |
| `251` | 低电量 | 是 |
| `252` | 测量超时 | 是 |
| `253` | 检测到未佩戴 | 是 |
| `254` | 充电中 | 是 |
| `255` | 超范围 | 是 |

> **实时数据获取入口（对应第 9 节 OSA 监测）**
>
> 设备开启 OSA/实时监测（`0x85`）后，客户端需要持续获取实时心率、血氧、体动与灌注指数用于展示。SDK 四端门面统一提供同步 getter `getRealtimeSnapshot()`（`RingRealtimeSnapshot`）：开启 `startRealtime()` 后随时调用即可立即拿到最近一帧，不阻塞等待 BLE、无需在 `onPacket` 中自行维护缓存。字段为 `bpm`、`spo2`、`motion`、`perfusionIndex`、`status`、`sequence`、`receivedAtMs`（SDK 本地接收时刻）、`raw`；未收到实时帧或连接已断开时返回 `null`。设备全 255 停止帧会把 `status` 置为 `stopped` 并保留最后一帧数值。OSA 历史上传（第 9 节）仍按“先读 `0xEB` 历史 → 投影为批次 → `osaDataInsert`”流程处理，实时 getter 只用于监测中的展示，不替代历史上传。

## 健康数据获取的频次、通道、传感器

| 健康数据 | 获取频次 | 通道 | 传感器 |
| --- | --- | --- | --- |
| 心率 | 20 Hz | 单通道 | 绿光 |
| 10 分钟间隔 RRI | 100 Hz | 单通道 | 绿光 |
| 血氧 | 25 Hz | 双通道 | 红光、红外光 |
| 睡眠基础数据 | 20 Hz | 单通道 | 加速度、绿光 |
| PPG | 100 Hz | 单通道 | 绿光 |

## 1. 接口总览

| 功能 | 方法 | 接口路径                                     |
| --- | --- |------------------------------------------|
| 获取用户 Token | POST | `/api/auth/get-token-sdk`                |
| 绑定设备 | POST | `/api/system/sdk/devInfo/bindDevByMac`   |
| 上传睡眠基础数据 | POST | `/api/system/baseDataRecord/batchInsert`            |
| 上传 10 分钟间隔 RRI 数据 | POST | `/api/system/baseDataRecord/batchInsert`            |
| 上传血氧历史数据 | POST | `/api/system/dataSpo2Record/batchInsertNew`         |
| 上传体温历史数据 | POST | `/api/system/dataCtmpRecord/batchInsertNew`         |
| 上传步数历史数据 | POST | `/api/system/dataStepsCalorieRecord/batchInsertNew` |
| 上传 OSA 历史数据 | POST | `/api/system/lookeeRecord/osaDataInsert`            |

**接口域名**：[http://api.longvon.com](http://api.longvon.com)。本文接口路径均为对外调用路径，请将域名与对应路径拼接后调用，例如 `http://api.longvon.com/api/auth/get-token-sdk`。

建议调用顺序：获取 Token → 绑定设备 → 上传各类健康数据。

## 2. 公共约定

### 2.1 请求格式与请求头

所有接口请求体均为 JSON 对象，使用 `Content-Type: application/json`。

| Header | 适用范围              | 说明 |
| --- |-------------------| --- |
| `Authorization` | 除获取 Token 外       | `Bearer <access_token>` |
| `accessKey` | 获取 Token，必填       | 渠道访问标识，由服务方分配 |
| `accessSecret` | 获取 Token，必填       | 渠道访问密钥，由服务方分配 |
| `appName` | 数据上传建议提供 | 应用标识 |
| `devMac` | 五类数据上传，必填         | 设备 MAC；基础、血氧、体温、步数接口从此处查找设备；OSA 的后续数据处理也读取此值 |
| `appVersion` | 数据上传，建议提供         | App 版本 |
| `system` | 数据上传，建议提供         | 客户端系统，如 `Android`、`iOS` |
| `fwRevStr` | 数据上传，建议提供         | 固件版本，服务端转换为 `firmwareVersion` |
| `TimeZone` | 绑定及数据上传，建议提供      | Java 支持的时区 ID，如 `Asia/Shanghai`；数据日期处理未提供时使用服务端默认时区 |
| `My-Language` | 可选                | 提示语言，如 `zh`、`en`；网关未提供时默认 `en` |
| `isActive` | 睡眠基础数据，必选         | `1`：前台/主动上传；`0`：否。默认 `1`，影响合向量数据的睡眠计算触发 |

绑定接口中的 MAC 放在请求体 `devMac` 中。OSA 包中的 MAC 字段是 `deviceMac`，需与请求头 `devMac` 一致。

### 2.2 时间与字段类型

- `devTime`、`startTime`、`endTime` 使用 **13 位毫秒时间戳字符串**，例如 `"1794614400000"`。
- 表格“必填”表示正常处理所需字段；当前接口多数未使用参数校验注解，缺失字段可能在业务处理时返回通用错误。
- 上传 `dataList` 时建议提供非空数组，按采集时间升序排列；基础数据每批保持同一种 `type`。
- 数值字符串字段按字符串发送；数值字段按 JSON number 发送。字段大小写应与示例一致。
- 单批上传条数、请求大小和超时限制以文档提供方交付的环境配置为准。

### 2.3 通用响应

成功示例（绑定和上传接口一般不返回 `data`）：

```json
{
  "code": 200,
  "msg": "操作成功"
}
```

失败示例：

```json
{
  "code": 500,
  "msg": "具体错误提示"
}
```

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `code` | integer | 业务状态码，`200` 成功，`500` 常见业务失败；鉴权失败为 `401` |
| `msg` | string | 提示信息，可能随语言变化 |
| `data` | object | 可选；获取 Token 时返回令牌对象 |

应同时处理 HTTP 状态码与响应体业务码。上传成功响应不包含写入条数、数据明细或报告结果。

绑定、基础数据、血氧、体温和步数接口配置了 `@RepeatSubmit(interval = 1000)`，短时间重复提交可能返回“请求过于频繁”；该配置是重复提交检查，不代表所有请求均有统一 QPS 限制。OSA 接口未配置此注解。

## 3. 获取用户 Token

**POST `/api/auth/get-token-sdk`**

请求头：`Content-Type`、`accessKey`、`accessSecret`。本接口不要求传入 `appName`，无需已有 Token。

| Body 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `username` | string | 是 | 用户唯一标识的 RSA 加密字符串；需使用与服务端私钥配对的公钥，公钥及加密约定由服务方提供 |
| `password` | string | 渠道方要求（见下方实现说明） | 用户唯一标识对应密码的 RSA 加密字符串，加密规范同 `username` |

```json
{
  "username": "<RSA加密后的用户唯一标识>",
  "password": "<RSA加密后的密码>"
}
```

该接口调用 `sdkLogin`：用户存在时直接登录，不存在时尝试自动注册。不传 `appName`、验证码、租户编码。

> **SDK 实现说明（SDK-API-2026-026，对外单方法）**：MATEYOU-SDK 现对外只暴露一个用户 Token 方法，签名统一为 `getUserToken(username, accessKey, accessSecret)`：
>
> - **用户名**：由客户以明文传入（即用户唯一标识），SDK 内部按本文档第 25 节公钥与规范做 RSA/PKCS#1 v1.5 加密后作为 `username` 字段；
> - **密码**：由 SDK 内置固定值（不对外暴露、不由客户传参），同样加密后作为 `password` 字段；
> - **请求头**：`accessKey` / `accessSecret` 由调用者传参，必填；本接口不携带 `appName`、无需已有 Token。
>
> 四端门面均提供该单方法：uni-app x / 经典 uni-app / 鸿蒙（`RingAuthClient.getUserToken`）与 Android / iOS 原生（`RingUserToken.requestUserToken`）。旧四参数密文方法 `getUserTokenEncrypted()` 仅为兼容保留。**固定密码属于渠道级内置配置，不得写入 Demo/示例的可见源码以外的分发物，也不得在日志中打印**。若服务端要求其它字段名、加密方式或不再接受固定密码，请以服务方最终确认结果为准；该口径已登记接口变更提单。

成功响应：

```json
{
  "code": 200,
  "msg": "操作成功",
  "data": {
    "access_token": "<JWT令牌>",
    "expires_in": 10080
  }
}
```

| 响应字段 | 类型 | 说明 |
| --- | --- | --- |
| `data.access_token` | string | 后续请求放入 `Authorization: Bearer <access_token>` |
| `data.expires_in` | integer | 单位为**分钟**，`10080` 分钟即 7 天；不是秒数 |

常见错误：缺少 `accessKey` / `accessSecret`、`暂无渠道信息！`、`该渠道已关闭！`、`获取token失败`。RSA 解密或登录处理异常会返回“获取token失败”。

## 4. 绑定设备

**POST `/api/system/sdk/devInfo/bindDevByMac`**

请求头：`Content-Type`、`Authorization`，建议提供 `TimeZone`。

| Body 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `devMac` | string | 是 | 已录入系统的设备 MAC 地址 |

```json
{
  "devMac": "AA:BB:CC:DD:EE:FF"
}
```

设备绑定到 Token 对应的当前用户，用户 ID 无需传入。绑定成功后该设备成为默认设备，原默认设备被取消默认状态。返回通用成功响应，`msg` 为设备绑定成功提示，不返回设备对象。

常见失败：设备不存在、已被其他用户绑定、当前用户已绑定同一产品的设备、更新绑定信息失败。不要依赖重复绑定一定成功。

## 5. 上传睡眠基础数据

**POST `/api/system/baseDataRecord/batchInsert`**

此接口上传算法所需的原始基础数据，并非上传已计算好的睡眠分期或睡眠时长。

| Body 字段 | 类型 | 必填 | 说明                                         |
| --- | --- | --- |--------------------------------------------|
| `dataList` | array | 是 | 同类型基础数据列表                                  |
| `dataList[].devTime` | string | 是 | 采集时间，13 位毫秒时间戳                             |
| `dataList[].type` | string | 是 | **固定值 `4`**，表示睡眠基础数据；不可传入其他类型值 |
| `dataList[].dataValue` | string | 是 | 整数形式的基础数据值，格式须符合设备协议                       |

```json
{
  "dataList": [
    { "devTime": "1794614400000", "type": "4", "dataValue": "1560370671" },
    { "devTime": "1794614460000", "type": "4", "dataValue": "1560370700" }
  ]
}
```

示例仅展示结构，`dataValue` 应替换为 SDK 实际采集值。服务端会解析该整数：高 8 位提取静息心率，低 24 位提取体动量，客户端不必另传 `restingHr`、`momentum`。

合向量（`type="4"`）数据在主动上传条件下触发异步睡眠计算；RRI（`type="5"`）数据触发心率和压力计算。成功响应表示本次处理成功，异步计算结果可能尚未完成。

服务端按当前用户、时间范围及类型检查已有基础数据；完全重复可能直接返回成功，部分重复会过滤已有最大时间之前的数据。因此应按时间顺序上传，避免将乱序补传视为完整幂等保证。

响应：通用成功/失败响应。设备查找失败或处理异常可能返回设备相关通用错误。

## 5.1. 上传 10 分钟间隔 RRI 数据

**POST `/api/system/baseDataRecord/batchInsert`**

此接口与“上传睡眠基础数据”使用相同的请求地址、请求头和请求体结构，用于上传 10 分钟间隔 RRI 原始数据。

> **重点：`dataList[].type` 必须为固定值 `5`。**
>
> 本接口所有 `dataList` 元素的 `type` 均必须传字符串 `"5"`，表示 RRI 数据；不得传入 `4` 或其他类型值。每批数据应保持同一类型。

| Body 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `dataList` | array | 是 | RRI 数据列表 |
| `dataList[].devTime` | string | 是 | 采集时间，13 位毫秒时间戳 |
| `dataList[].type` | string | 是 | **固定值 `5`（RRI）** |
| `dataList[].dataValue` | string | 是 | RRI 原始数据值，格式须符合设备协议 |

```json
{
  "dataList": [
    { "devTime": "1794614400000", "type": "5", "dataValue": "800,810,805" },
    { "devTime": "1794615000000", "type": "5", "dataValue": "812,808,806" }
  ]
}
```

成功响应为通用成功/失败响应。RRI 数据上传后，服务端异步触发心率和压力计算，计算结果可能不会在上传响应中立即可见。

## 6. 上传血氧历史数据

**POST `/api/system/dataSpo2Record/batchInsertNew`**

| Body 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `dataList` | array | 是 | 血氧记录列表 |
| `dataList[].devTime` | string | 是 | 采集时间，13 位毫秒时间戳 |
| `dataList[].mySpO2` | string | 是 | 血氧值，如 `"98"`，通常以百分比数值表示；特殊值遵循设备协议 |
|

```json
{
  "dataList": [
    { "devTime": "1794614400000", "mySpO2": "98" },
    { "devTime": "1794614460000", "mySpO2": "97" }
  ]
}
```

服务端会按本批次 `devTime` 去重并排序，随后写入并进行日统计处理。此去重不代表跨请求幂等。

响应：通用成功/失败响应；设备不存在时返回设备未绑定相关提示，其他异常可能返回通用空值提示。

## 7. 上传体温历史数据

**POST `/api/system/dataCtmpRecord/batchInsertNew`**

> **体温数据规则：设备仅在佩戴者处于静息状态（例如：睡眠状态）时采集有效体温；处于活动状态时使用 `255` 作为异常占位值。客户端必须将 `255` 识别为无效体温，不得用于展示、统计或健康判断。**

| Body 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `dataList` | array | 是 | 体温记录列表 |
| `dataList[].devTime` | string | 是 | 采集时间，13 位毫秒时间戳 |
| `dataList[].ctmp` | string | 是 | 可解析为浮点数的温度值，如 `"36.5"`；按设备协议上传 |

```json
{
  "dataList": [
    { "devTime": "1794614400000", "ctmp": "36.5" },
    { "devTime": "1794614460000", "ctmp": "36.6" }
  ]
}
```

服务端按本批次 `devTime` 去重。对 `42.0 < ctmp < 249.0` 的值，服务端会执行除以 6、保留一位小数的转换。接入前应与文档提供方确认 SDK 上报的是温度值还是设备编码值，避免重复换算。该转换不能作为有效温度范围的定义。

响应：通用成功/失败响应。无需传入顶层 `dayList`。

## 8. 上传步数历史数据

**POST `/api/system/dataStepsCalorieRecord/batchInsertNew`**

| Body 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `dataList` | array | 是 | 步数与卡路里记录列表 |
| `dataList[].devTime` | string | 是 | 采集时间，13 位毫秒时间戳 |
| `dataList[].walk` | string | 是 | 总步数，整数形式字符串 |
| `dataList[].kilometre` | number | 建议 | 公里数，单位 km |
| `dataList[].calorie` | number | 建议 | 卡路里数值；具体能量单位及累计周期需与 SDK 协议确认 |

```json
{
  "dataList": [
    { "devTime": "1794614400000", "walk": "1200", "kilometre": 0.8, "calorie": 45.6 },
    { "devTime": "1794614460000", "walk": "1250", "kilometre": 0.83, "calorie": 47.5 }
  ]
}
```

按 SDK 的总步数口径上传，累计周期以设备协议为准。响应为通用成功/失败响应。

## 9. 上传 OSA 历史数据

**POST `/api/system/lookeeRecord/osaDataInsert`**

OSA 数据分为包与明细两层：顶层 `dataList` 是包列表，每个包通过 `detailList` 携带历史采样点。

### 9.1 包字段

| Body 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `dataList` | array | 是 | 非空包列表，空数组返回“上传数据不能为空” |
| `dataList[].deviceMac` | string | 是 | 包所属设备 MAC，需已录入系统，并与 Header `devMac` 一致 |
| `dataList[].deviceName` | string | 建议 | 设备名称 |
| `dataList[].startTime` | string | 是 | 包开始时间，13 位毫秒时间戳 |
| `dataList[].endTime` | string | 是 | 包结束时间，13 位毫秒时间戳 |
| `dataList[].detailList` | array | 是 | 非空采样明细列表 |

### 9.2 明细字段

| 字段（位于 `detailList[]`） | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `devTime` | string | 是 | 采样时间，13 位毫秒时间戳 |
| `hr` | integer | 是 | 心率 |
| `myspo2` | integer | 是 | 血氧值；注意此处是全小写 `myspo2`，与血氧历史接口 `mySpO2` 不同 |
| `sport` | integer | 建议 | 体动量 |
| `reserve` | integer | 建议 | 实体标注为呼吸率/预留值，具体编码与单位以设备协议为准 |
| `deviceMac` | string | 建议 | 设备 MAC，保持与所属包一致 |
| `number` | integer | 否 | 包数 |

```json
{
  "dataList": [
    {
      "deviceMac": "AA:BB:CC:DD:EE:FF",
      "deviceName": "Smart Ring",
      "startTime": "1794614400000",
      "endTime": "1794614404000",
      "detailList": [
        { "devTime": "1794614400000", "hr": 65, "myspo2": 98, "sport": 0, "reserve": 15, "deviceMac": "AA:BB:CC:DD:EE:FF" },
        { "devTime": "1794614404000", "hr": 66, "myspo2": 97, "sport": 0, "reserve": 15, "deviceMac": "AA:BB:CC:DD:EE:FF" }
      ]
    }
  ]
}
```

上述两点仅展示 JSON 结构，实际应上传符合 SDK 采样周期及算法要求的完整有效监测数据。

服务端从 Token 获取用户信息，对包内明细按 `devTime` 去重并计算统计指标。`p3`、`p4`、`min`、`odi`、`ahi`、`o2Score` 等统计字段由服务端处理，接入方无需在最小请求中提供。历史包可能与已有包合并；当前逻辑将列表末尾包参与已有末包的拼接判断，多包顺序需按 SDK 原有协议保持。

返回通用成功响应，不直接返回 OSA 指标或报告地址；报告及后续心率、压力计算不保证在响应时全部完成。异常返回数据上传失败相关提示。

## 10. 请求示例

以下为 cURL 示例。`BASE_URL` 表示已确认路由前缀后的访问地址；认证与业务路由前缀不同的环境应分别设置对应地址。

```bash
# 获取 Token
curl -X POST "http://api.longvon.com/api/auth/get-token-sdk" \
  -H "Content-Type: application/json" \
  -H "accessKey: <渠道accessKey>" \
  -H "accessSecret: <渠道accessSecret>" \
  -d '{"username":"<RSA加密后的用户唯一标识>","password":"<RSA加密后的密码>"}'

# 绑定设备
curl -X POST "http://api.longvon.com/api/system/sdk/devInfo/bindDevByMac" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer <access_token>" \
  -H "TimeZone: Asia/Shanghai" \
  -d '{"devMac":"AA:BB:CC:DD:EE:FF"}'

# 上传血氧历史数据
curl -X POST "http://api.longvon.com/api/system/dataSpo2Record/batchInsertNew" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer <access_token>" \
  -H "devMac: AA:BB:CC:DD:EE:FF" \
  -H "appName: <应用标识>" \
  -H "appVersion: 1.0.0" \
  -H "system: Android" \
  -H "fwRevStr: 1.0.0" \
  -H "TimeZone: Asia/Shanghai" \
  -d '{"dataList":[{"devTime":"1794614400000","mySpO2":"98"}]}'
```

## 11. 接入注意事项

- `appVersion`、`system`、`devMac`、`fwRevStr` 等公共数据从请求 Header 读取；无需传入顶层 `commandKey`、`headInfo`、`mainNum`、`secondaryNum`。
- 用户、设备 ID、机构、租户和服务端入库时间等归属字段由服务端补充，客户端不应传入这些字段改变数据归属。
- 部分接口会返回通用业务错误。联调排查时应向文档提供方提供请求时间、接口路径和业务响应，不要提交账号密码、`accessSecret` 或完整 Token。
- 接口域名、网关路径、RSA 公钥、设备数据协议和部署限制以文档提供方最终交付的信息为准。

---

# 服务端健康数据结果接口

> **本分隔线以下接口用于渠道服务端获取算法计算、清洗后的健康数据结果。**
>
> 这组接口面向渠道服务端，不用于 SDK 原始数据上传。渠道服务端应先获取渠道 Token，再使用该 Token 调用健康数据查询接口。

## 12. 服务端接口总览

| 功能 | 方法 | 接口路径                                            | 单次上限 |
| --- | --- |-------------------------------------------------| --- |
| 获取渠道 Token | POST | `/api/auth/get-channel-token`                   | - |
| 获取心率数据 | POST | `/api/system/v1/channel/health-data/hr-data`               | 1000 条 |
| 获取体温数据 | POST | `/api/system/v1/channel/health-data/temp-data`             | 1000 条 |
| 获取血氧数据 | POST | `/api/system/v1/channel/health-data/spo2-data`             | 1000 条 |
| 获取步数数据 | POST | `/api/system/v1/channel/health-data/step-data`             | 1000 条 |
| 获取睡眠数据 | POST | `/api/system/v1/channel/health-data/sleep-data`            | 10 条 |
| 获取压力数据 | POST | `/api/system/v1/channel/health-data/stress-data`           | 1000 条 |
| 获取 OSA 数据 | POST | `/api/system/v1/channel/health-data/osa-data`              | 指定用户、指定日期的全部匹配记录 |
| 获取一分钟体动量数据 | POST | `/api/system/v1/channel/health-data/momentum-one-minute-data` | 1000 条 |
| 获取十分钟 RRI 数据 | POST | `/api/system/v1/channel/health-data/rri-ten-minute-data` | 查询区间最多 24 小时 |

服务端健康数据接口使用统一域名 [http://api.longvon.com](http://api.longvon.com)，表中路径为完整对外路径的 URI 部分。

## 13. 服务端公共约定

### 13.1 调用顺序

1. 使用 RSA 公钥分别加密渠道账号和密码。
2. 调用 `/api/auth/get-channel-token` 获取 `access_token`。
3. 调用健康数据接口时同时传入渠道 Token、`accessKey` 和 `accessSecret`。
4. 使用响应数据中的 `stamp` 作为下一次增量同步的 `lastVersion`。

### 13.2 健康数据接口公共请求头

| Header | 必填 | 说明 |
| --- | --- | --- |
| `Content-Type` | 是 | 固定为 `application/json` |
| `Authorization` | 是 | `Bearer <渠道 access_token>` |
| `accessKey` | 是 | 渠道访问标识；服务端据此确定租户范围 |
| `accessSecret` | 是 | 渠道访问密钥 |
| `TimeZone` | OSA 建议提供 | Java 时区 ID，如 `Asia/Shanghai`；OSA 结果计算会读取该 Header |
| `My-Language` | 否 | 提示语言，如 `zh`、`en` |

渠道 Token 对应的后台账号还必须具备相应接口权限。权限不足时，即使 Token 和渠道密钥正确，也无法访问对应健康数据。

### 13.3 通用查询参数

心率、体温、血氧、步数、压力、一分钟体动量和十分钟 RRI 接口使用以下通用请求体。所有时间字段均为 13 位毫秒时间戳字符串。

| Body 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `phonenumber` | string | 是 | 用户唯一标识。实际值应与用户获取 SDK Token 时使用的 `username` 明文一致 |
| `devTimeStart` | string | 是 | 设备采集时间范围起点 |
| `devTimeEnd` | string | 是 | 设备采集时间范围终点，包含边界 |
| `lastVersion` | string | 否 | 增量游标，仅查询服务器入库时间 `stamp > lastVersion` 的记录 |

```json
{
  "phonenumber": "customer-user-001",
  "devTimeStart": "1794614400000",
  "devTimeEnd": "1794700799999",
  "lastVersion": "0"
}
```

渠道数据范围由服务端根据 `accessKey/accessSecret` 自动确定，客户端无需传入 `tenantId`。

结果按 `devTime` 升序返回。1000 条接口没有页码和总数；当返回 1000 条时，应取本批数据最大的 `stamp` 作为下一次请求的 `lastVersion`，继续请求直至 `data` 数组长度小于 1000。若多条记录可能具有相同 `stamp`，仅使用严格大于游标存在漏数风险，接入方应在联调时验证时间戳唯一性或与服务方约定复合游标策略。

通用成功响应：

```json
{
  "code": 200,
  "msg": "操作成功",
  "data": []
}
```

常见失败包括：Token 缺失或过期、账号没有接口权限、`accessKey` 或 `accessSecret` 为空、无对应渠道、渠道已关闭，以及 1 秒内重复提交。

## 14. 获取渠道 Token

**POST `/api/auth/get-channel-token`**

请求头：

| Header | 必填 | 说明 |
| --- | --- | --- |
| `Content-Type` | 是 | `application/json` |
| `accessKey` | 是 | 渠道访问标识 |
| `accessSecret` | 是 | 渠道访问密钥 |
| `My-Language` | 否 | 登录错误提示语言 |

请求体：

| 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `username` | string | 是 | 使用第 25 节公钥加密后的渠道后台账号 |
| `password` | string | 是 | 使用第 25 节公钥加密后的渠道后台密码 |
| `code` | string | 否 | 验证码；传入非空值时服务端会校验 |
| `uuid` | string | `code` 非空时是 | 验证码标识 |

```json
{
  "username": "<RSA加密并Base64编码后的渠道账号>",
  "password": "<RSA加密并Base64编码后的渠道密码>"
}
```

账号明文长度要求为 2 至 20 个字符，密码明文长度要求为 5 至 20 个字符。服务端先解密，再执行账号状态、密码和权限校验。

成功响应：

```json
{
  "code": 200,
  "msg": "操作成功",
  "data": {
    "access_token": "<JWT令牌>",
    "expires_in": 10080
  }
}
```

`expires_in` 单位为分钟，`10080` 分钟即 7 天。

## 15. 获取心率数据

**POST `/api/system/v1/channel/health-data/hr-data`**

请求体使用第 13.3 节通用查询参数。渠道 API 账号须已获得该接口的访问权限。

> **体温数据规则：设备仅在佩戴者处于静息状态（例如：睡眠状态）时采集有效体温；处于活动状态时使用 `255` 作为异常占位值。客户端必须将 `255` 识别为无效体温，不得用于展示、统计或健康判断。**

每条 `data` 记录包含：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `hr` | string | 算法计算后的心率值 |
| `devTime` | string | 设备采集时间戳 |
| `macAddress` | string | 设备 MAC |
| `phonenumber` | string | 用户唯一标识 |
| `stamp` | string | 服务器入库时间戳，可用于增量同步 |
| `devTimezone` | string | 数据采集时区，如 `Asia/Shanghai` |

## 16. 获取体温数据

**POST `/api/system/v1/channel/health-data/temp-data`**

请求体使用第 13.3 节通用查询参数。渠道 API 账号须已获得该接口的访问权限。

| 响应字段 | 类型 | 说明 |
| --- | --- | --- |
| `ctmp` | string | 服务端换算后保留一位小数的体温值 |
| `devTime` | string | 设备采集时间戳 |
| `macAddress` | string | 设备 MAC |
| `phonenumber` | string | 用户唯一标识 |
| `stamp` | string | 服务器入库时间戳 |
| `devTimezone` | string | 数据采集时区，如 `Asia/Shanghai` |

查询会过滤原始体温值不在 `0.0` 至 `200.0` 范围内的记录，并按 `(原始值 - 25) × 0.192 + 35` 换算结果。

## 17. 获取血氧数据

**POST `/api/system/v1/channel/health-data/spo2-data`**

请求体使用第 13.3 节通用查询参数。渠道 API 账号须已获得该接口的访问权限。

| 响应字段 | 类型 | 说明 |
| --- | --- | --- |
| `mySpo2` | string | 血氧值 |
| `devTime` | string | 设备采集时间戳 |
| `macAddress` | string | 设备 MAC |
| `phonenumber` | string | 用户唯一标识 |
| `stamp` | string | 服务器入库时间戳 |
| `devTimezone` | string | 数据采集时区，如 `Asia/Shanghai` |

当前查询仅返回血氧值为 80 至 99 的记录。

## 18. 获取步数数据

**POST `/api/system/v1/channel/health-data/step-data`**

请求体使用第 13.3 节通用查询参数。渠道 API 账号须已获得该接口的访问权限。

| 响应字段 | 类型 | 说明 |
| --- | --- | --- |
| `walk` | string | 步数 |
| `kilometre` | number | 公里数 |
| `calorie` | number | 卡路里数值，具体单位按设备协议 |
| `devTime` | string | 设备采集时间戳 |
| `macAddress` | string | 设备 MAC |
| `phonenumber` | string | 用户唯一标识 |
| `stamp` | string | 服务器入库时间戳 |
| `devTimezone` | string | 数据采集时区，如 `Asia/Shanghai` |

## 19. 获取睡眠数据

**POST `/api/system/v1/channel/health-data/sleep-data`**

渠道 API 账号须已获得该接口的访问权限。

请求体：

| 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `devTime` | string | 是 | 睡眠归属日期的 13 位毫秒时间戳，服务端按该值精确匹配 |
| `phonenumber` | string | 是 | 用户唯一标识 |
| `lastVersion` | string | 否 | 仅返回 `stamp > lastVersion` 的记录 |

```json
{
  "devTime": "1794614400000",
  "phonenumber": "customer-user-001",
  "lastVersion": "0"
}
```

单次最多返回 10 条，按 `stamp` 升序。主要返回字段如下：

| 字段 | 说明 |
| --- | --- |
| `macAddress`、`phonenumber` | 设备 MAC、用户唯一标识 |
| `devTime`、`stamp` | 睡眠归属日期时间戳、服务器生成时间戳 |
| `goToBedTime`、`fallAsleep`、`wake`、`outOfBedTime` | 上床、入睡、醒来、离床时间戳 |
| `total`、`deepSleep`、`lightSleep`、`soberTime`、`eyeMoveTime` | 总睡眠、深睡、浅睡、清醒、快速眼动时长；单位以当前算法协议为准 |
| `sober` | 醒来次数 |
| `sleepScore`、`sleepScoreReport`、`sleepReport` | 睡眠评分、评分报告、AI 睡眠报告 |
| `solTime`、`wasoTime`、`inBedTime` | 入睡潜伏、入睡后觉醒、在床时长 |
| `restingHr`、`sleepEfficiency` | 静息心率、睡眠效率 |
| `dataType`、`status` | 数据类型和确认状态 |
| `sleepAvgCtmp` | 睡眠期间平均体温 |
| `sleepRecordList` | 睡眠分期绘图明细；每项包含 `sleepState`、`devTime` 和 `devTimezone` |

响应包含设备 MAC、睡眠分期明细和睡眠期间平均体温。联调时应同时覆盖正常睡眠、无分期明细和无体温统计场景。

## 20. 获取压力数据

**POST `/api/system/v1/channel/health-data/stress-data`**

请求体使用第 13.3 节通用查询参数。渠道 API 账号须已获得该接口的访问权限。

| 响应字段 | 类型 | 说明 |
| --- | --- | --- |
| `stress` | string | 压力值 |
| `stressStatus` | string | 压力状态 |
| `rmssd` | string | RMSSD |
| `lf` | string | 低频 |
| `hf` | string | 高频 |
| `lfHfRate` | string | 低频高频比 |
| `sdnn` | string | SDNN |
| `devTime` | string | 设备采集时间戳 |
| `macAddress` | string | 设备 MAC |
| `phonenumber` | string | 用户唯一标识 |
| `stamp` | string | 服务器入库时间戳 |
| `devTimezone` | string | 数据采集时区，如 `Asia/Shanghai` |

## 21. 获取 OSA 数据

**POST `/api/system/v1/channel/health-data/osa-data`**

渠道 API 账号须已获得该接口的访问权限。

请求体：

| 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `phonenumber` | string | 是 | 用户唯一标识 |
| `devTime` | string | 是 | 查询日期起点的 13 位毫秒时间戳；查询区间为 `[devTime, devTime + 24小时 - 1秒]`，按 OSA 结束时间匹配 |

```json
{
  "phonenumber": "customer-user-001",
  "devTime": "1794614400000"
}
```

主要返回字段：

| 字段 | 说明 |
| --- | --- |
| `startTime`、`endTime`、`totalTime` | 监测开始、结束时间戳和总时长 |
| `deviceMac`、`deviceImage` | 设备 MAC 和设备图片地址 |
| `minSpo2`、`maxSpo2`、`avgSpo2` | 血氧最小、最大和平均值 |
| `minHr`、`maxHr`、`avgHr` | 心率最小、最大和平均值 |
| `minRri`、`maxRri`、`avgRri` | 呼吸率最小、最大和平均值 |
| `ahi`、`ahiLevel` | AHI 指标及等级 |
| `odi`、`odiScore`、`odiLevel` | ODI 指标、评分及等级 |
| `o2Score`、`aiReport` | 血氧评分和 AI 报告 |
| `p3`、`p4`、`drop3Nums`、`drop4Nums` | 血氧跌落统计 |
| `spo2Percent95/94/90`、`spo2Time95/94/90` | 不同血氧区间的占比和时长 |
| `hrPercent101/100/60`、`hrTime101/100/60` | 不同心率区间的占比和时长 |
| `rriPercent21/20/12`、`rriTime21/20/12` | 不同呼吸率区间的占比和时长 |
| `detailList` | 明细数组，每项包含 `hr`、`spo2`、`sport`、`rri`、`devTime`、`fallFlag` |

OSA 接口会在读取结果时再次计算部分区间占比、等级和呼吸率，响应时间可能明显长于普通列表查询。当前接口没有 `lastVersion` 分页逻辑。

## 22. 获取一分钟体动量数据

**POST `/api/system/v1/channel/health-data/momentum-one-minute-data`**

请求体使用第 13.3 节通用查询参数。渠道 API 账号须已获得该接口的访问权限。服务端固定查询基础数据类型 `type=4`，客户端无需传入 `type`。

| 响应字段 | 类型 | 说明 |
| --- | --- | --- |
| `momentum` | string | 一分钟频次体动量 |
| `devTime` | string | 设备采集时间戳 |
| `macAddress` | string | 设备 MAC |
| `phonenumber` | string | 用户唯一标识 |
| `stamp` | string | 服务器入库时间戳 |
| `devTimezone` | string | 数据采集时区，如 `Asia/Shanghai` |

## 23. 获取十分钟 RRI 数据

**POST `/api/system/v1/channel/health-data/rri-ten-minute-data`**

请求体使用第 13.3 节通用查询参数。渠道 API 账号须已获得该接口的访问权限。服务端固定查询 RRI 数据，客户端无需传入数据类型。

时间戳必须是非负整数，且 `devTimeStart <= devTimeEnd`。请求范围超过 24 小时时，服务端会自动将起始时间调整为 `devTimeEnd - 24小时`，仅返回结束时间之前最近 24 小时的数据。

| 响应字段 | 类型 | 说明 |
| --- | --- | --- |
| `rris` | string | 同一用户、同一 `devTime` 聚合后的 RRI 字符串，多个值以逗号分隔 |
| `devTime` | string | 设备采集时间戳 |
| `macAddress` | string | 设备 MAC |
| `phonenumber` | string | 用户唯一标识 |
| `stamp` | string | 服务器入库时间戳 |
| `devTimezone` | string | 数据采集时区，如 `Asia/Shanghai` |

## 24. 健康数据查询示例

```bash
curl -X POST "http://api.longvon.com/api/system/v1/channel/health-data/hr-data" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer <渠道access_token>" \
  -H "accessKey: <渠道accessKey>" \
  -H "accessSecret: <渠道accessSecret>" \
  -d '{
    "phonenumber":"customer-user-001",
    "devTimeStart":"1794614400000",
    "devTimeEnd":"1794700799999",
    "lastVersion":"0"
  }'
```

## 25. 客户端 RSA 加密规范

此处不是一个远程 HTTP 加密接口。客户应在自己的服务端本地执行 RSA 加密，再将密文作为 `/api/auth/get-channel-token` 的 `username` 和 `password`。不建议把渠道明文密码提交给额外的远程“加密接口”。

渠道 Token 接口使用以下加密规范：

| 项目 | 值 |
| --- | --- |
| 算法 | RSA |
| 填充 | PKCS#1 v1.5，即 Java `RSA/ECB/PKCS1Padding` |
| 密钥长度 | 1024 bit |
| 公钥格式 | X.509 SubjectPublicKeyInfo（DER 内容的 Base64 字符串） |
| 明文编码 | UTF-8 |
| 密文编码 | 标准 Base64，不使用 URL-safe Base64 |
| 单次明文上限 | 117 字节 |

客户端公钥：

```text
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQD0HqdfmDi1F/uFe9KnHI9faQaOOes48GOO8TlcnGVV9kvmK35647N76sz9rc60qnJghhi3eXHxvvtEnr/sEmrXzItGRlnbaxT9My7XW+j+d17TMKXuN5YuSY6OBhMgv0x4PUi8c8uy1hPKICosuWl1RStkl0G7M5NokM95FAC4RQIDAQAB
```

### 25.1 Java 加密方法

```java
import java.nio.charset.StandardCharsets;
import java.security.KeyFactory;
import java.security.PublicKey;
import java.security.spec.X509EncodedKeySpec;
import java.util.Base64;
import javax.crypto.Cipher;

public final class ChannelRsaEncryptor {
    private static final String PUBLIC_KEY =
            "MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQD0HqdfmDi1F/uFe9KnHI9faQaO"
          + "Oes48GOO8TlcnGVV9kvmK35647N76sz9rc60qnJghhi3eXHxvvtEnr/sEmrXzItG"
          + "RlnbaxT9My7XW+j+d17TMKXuN5YuSY6OBhMgv0x4PUi8c8uy1hPKICosuWl1RSt"
          + "kl0G7M5NokM95FAC4RQIDAQAB";

    private ChannelRsaEncryptor() {}

    public static String encrypt(String plaintext) throws Exception {
        byte[] keyBytes = Base64.getDecoder().decode(PUBLIC_KEY);
        PublicKey publicKey = KeyFactory.getInstance("RSA")
                .generatePublic(new X509EncodedKeySpec(keyBytes));
        Cipher cipher = Cipher.getInstance("RSA/ECB/PKCS1Padding");
        cipher.init(Cipher.ENCRYPT_MODE, publicKey);
        byte[] ciphertext = cipher.doFinal(plaintext.getBytes(StandardCharsets.UTF_8));
        return Base64.getEncoder().encodeToString(ciphertext);
    }
}
```

调用示例：

```java
String encryptedUsername = ChannelRsaEncryptor.encrypt("channelAccount");
String encryptedPassword = ChannelRsaEncryptor.encrypt("channelPassword");
```

每次 PKCS#1 v1.5 加密都会使用随机填充，因此相同明文得到不同密文是正常现象。不要比较密文是否相同，应以渠道 Token 接口能否成功解密和登录为准。

### 25.2 Node.js 加密方法

```javascript
const crypto = require("node:crypto");

const publicKeyBase64 =
  "MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQD0HqdfmDi1F/uFe9KnHI9faQaO" +
  "Oes48GOO8TlcnGVV9kvmK35647N76sz9rc60qnJghhi3eXHxvvtEnr/sEmrXzItG" +
  "RlnbaxT9My7XW+j+d17TMKXuN5YuSY6OBhMgv0x4PUi8c8uy1hPKICosuWl1RSt" +
  "kl0G7M5NokM95FAC4RQIDAQAB";

function encrypt(plaintext) {
  const publicKey = crypto.createPublicKey({
    key: Buffer.from(publicKeyBase64, "base64"),
    format: "der",
    type: "spki",
  });

  return crypto.publicEncrypt(
    { key: publicKey, padding: crypto.constants.RSA_PKCS1_PADDING },
    Buffer.from(plaintext, "utf8"),
  ).toString("base64");
}

const encryptedUsername = encrypt("channelAccount");
const encryptedPassword = encrypt("channelPassword");
```

### 25.3 完整渠道 Token 调用示例

```bash
curl -X POST "http://api.longvon.com/api/auth/get-channel-token" \
  -H "Content-Type: application/json" \
  -H "accessKey: <渠道accessKey>" \
  -H "accessSecret: <渠道accessSecret>" \
  -d '{
    "username":"<使用上述公钥加密后的渠道账号>",
    "password":"<使用上述公钥加密后的渠道密码>"
  }'
```

