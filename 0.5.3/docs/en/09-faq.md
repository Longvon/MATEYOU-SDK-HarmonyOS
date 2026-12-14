# 09 · FAQ

> Baseline: SDK 0.5.3 · [Index](README.md) · [中文](../zh-CN/09-faq.md)

## Connection

**Q: The ring is not discovered during scan.**
Check Bluetooth state, platform permissions (Android 12+ scan/connect, Android 6–11 location permission with services on) and the advertising UUID in `config/ring-config.json`. Huawei devices need software filtering, which the SDK implements.

**Q: It disconnects immediately after connecting.**
Confirm CCCD subscription succeeded (the ready boundary); check whether the ring is occupied by another App or system settings. Auto-reconnect triggers only on passive disconnect from `ready`; an explicit `disconnect()` does not.

**Q: Can I retry directly after a timeout?**
No. The protocol has no general transaction ID — call `disconnect()` and rebuild the connection, otherwise responses and requests get mismatched.

**Q: Is `deviceId` the MAC address on iOS?**
No. On iOS it is a system UUID. Cloud binding needs the real MAC, sourced by the host (returned by the device or entered offline).

## Permissions

**Q: `getBluetoothState()` returns off — can I turn it on?**
On Android, call `requestEnableBluetooth()` in a foreground Activity (system prompt). iOS has no public API and falls back to opening Settings; the return value only means "navigated".

**Q: What permissions does HarmonyOS need?**
Declare `ohos.permission.ACCESS_BLUETOOTH` and `INTERNET` in `module.json5`, and request Bluetooth permission dynamically at runtime.

## Authorization

**Q: Where do `accessKey` / `accessSecret` go?**
In the channel backend only — never shipped to the App. The App holds only the user Token (in memory) and injects it into the SDK. Since 0.4.7, native Android/iOS `RingCloud` constructors require these values.

**Q: Is `expires_in` in seconds or minutes?**
Minutes. The code computes `Date.now() + expiresInMinutes * 60000`. Passing seconds multiplies validity by 60, so an expired token is still treated as valid.

**Q: Can user Token and channel Token be mixed?**
No. The user Token is for App bind/upload; the channel Token is for backend queries of nine algorithm results. Different endpoints, different expiry handling.

**Q: How do I pass the password to `getUserToken`?**
You don't. In the public single method `getUserToken(username, accessKey, accessSecret)`, the username is plaintext supplied by the customer, the password is a fixed value built into the SDK, and the SDK encrypts both with RSA/PKCS#1 v1.5. The legacy four-argument ciphertext method is kept as `getUserTokenEncrypted()`.

**Q: Token exchange intermittently reports "credential timeout"?**
Two causes in 0.5.2 and earlier: (1) Token requests were **not retried**, so one weak-network blip failed the whole call; (2) the SDK had **no timeout of its own** — it only passed `timeoutMs` as the 4th argument to the host `RingHttpPost`, so a host that ignores it would hang forever until the host's own fallback timer fired, producing an error unrelated to actual network conditions. **Since 0.5.3** the SDK enforces its own timeout (throwing `API_TIMEOUT`) and retries transport failures twice by default. If it still happens after upgrading, make sure your fallback timer is longer than `timeoutMs × (tokenRetries + 1)` + backoff (about 46 seconds with defaults).

**Q: Can I call `authorize()` concurrently?**
Yes. Since 0.5.3 concurrent calls share one Token exchange (single-flight). In 0.5.2 and earlier every concurrent call first invoked `clearUserToken()`, so the earlier one always threw `AUTHORIZATION_SUPERSEDED` — if the host maps that to "credential timeout", the symptom is intermittent failure. Serialise account switching: `clearUserToken()` then `authorize()`, or `authorize(provider, true)`.

## Data & protocol

**Q: `request()` resolved but the measurement value is invalid.**
Promise resolution ≠ business success. Always check `RingPacket.status`; `failure` / `notWorn` are not success.

**Q: Upload succeeded but device history is still there.**
By design. Device history is deleted only when the cloud returns `code=200`, preventing data loss on upload failure.

**Q: Should the nine query `kind` be full names or path names?**
Node `server-sdk` uses full names (`heartRate`, etc.); the mobile `RingChannelClient` uses path vocabulary (`hr-data`, etc.). Do not mix — see [06 Cloud HTTP API](06-cloud-api.md) §4.

**Q: Why is red/infrared light rejected?**
Three causes: ① firmware < 01.08.06 (`FIRMWARE_TOO_OLD_FOR_RED_INFRARED`); ② mutual exclusion with another stream or a command in flight (`NOT_READY_OR_BUSY`); ③ direct `request(AA DA 00)` (use `startRedInfraredLight()` instead). See [05 BLE Protocol](05-ble-protocol.md) §5.

**Q: How do I split the two channels of red/infrared light?**
The firmware does not define channel semantics. The SDK passes through samples as little-endian u32 values; the last byte is the high byte of a 24-bit ADC value, **not a channel flag**. No dual-channel split or unit conversion is performed.

**Q: Why reconnect after stopping red/infrared light?**
Raw samples may remain after `AA D7 00` is written; reconnecting prevents them from being misread as control responses.

## Cross-platform

**Q: Can I use the standard base for uni-app x Bluetooth?**
No. Native plugins require a custom debug base built in HBuilderX; HarmonyOS builds a HAP through the current Harmony entry.

**Q: Can you provide a source-free uni-app x plugin?**
No. DCloud UTS plugins are distributed as source and compiled to native binaries by the host at build time — a platform constraint. For source-free delivery, use the native AAR / XCFramework.
