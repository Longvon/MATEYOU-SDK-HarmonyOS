# MATEYOU-SDK 0.5.5 · HarmonyOS 字节码 HAR（二进制交付）

- 产物：`har/v19-ring-sdk-0.5.5.har`（字节码 HAR，仅含 modules.abc + .d.ets 声明，无实现源码）
- 构建：DevEco Studio，`byteCodeHar=true` + `useNormalizedOHMUrl=true`，release 模式
- 接入：宿主工程 `oh-package.json5` 声明依赖 `file:./har/v19-ring-sdk-0.5.5.har`
- 权限：宿主声明 `ohos.permission.ACCESS_BLUETOOTH`、`ohos.permission.INTERNET`
- 凭证：`accessKey`/`accessSecret` 由宿主运行时外部注入，SDK 不含任何授权信息

校验：`sha256sum -c har/v19-ring-sdk-0.5.5.har.sha256`
