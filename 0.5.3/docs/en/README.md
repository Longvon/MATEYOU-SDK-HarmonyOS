# MATEYOU-SDK Integration Documentation (English)

> **SDK 0.5.3** · Android Demo 1.13.65 · Updated 2026-12-14
> Public documentation for channel integrators and OEM customers. Internal engineering documents remain in internal engineering docs (not shipped in this package).
> Language switch: [中文](../zh-CN/README.md)

## Document index

| No. | Document | What it answers |
| --- | --- | --- |
| 01 | [Overview & Delivery Formats](01-overview.md) | What is this SDK, which platforms, what do I receive |
| 02 | [Quick Start](02-quick-start.md) | Scan → connect → read → upload in 5 minutes |
| 03 | [Authentication & Credential Injection](03-authentication.md) | Three credential types, token exchange, credential injection |
| 04 | [Facade API Reference](04-api-reference.md) | Signatures and constraints of every `RingSdk` / `RingCloud` method |
| 05 | [BLE Protocol & Commands](05-ble-protocol.md) | 0xAA frame structure, command bytes, parsing rules, red/infrared light |
| 06 | [Cloud HTTP API](06-cloud-api.md) | Bind / six uploads / nine queries / common headers |
| 07 | [Platform Integration](07-platform-integration.md) | How to integrate Android / iOS / Harmony / uni-app x |
| 08 | [Error Codes & Troubleshooting](08-error-codes.md) | Meaning and handling of common errors |
| 09 | [FAQ](09-faq.md) | Connection, permissions, unbind, timeout, firmware gate |
| 10 | [Changelog Summary](10-changelog.md) | Integrator-visible changes from 0.4.x to 0.5.3 |

## Reading paths

**First integration (recommended)**
01 Overview → 02 Quick Start → 03 Authentication → 07 Platform Integration (your platform)

**Mobile App developer**
03 Authentication → 04 Facade API → 05 BLE Protocol (command bytes) → 09 FAQ (troubleshooting)

**Backend developer (Node.js)**
03 Authentication → 06 Cloud HTTP API → 04 Facade API §5 (`server-sdk`)

**Acceptance testing**
02 Quick Start → 08 Error Codes → 10 Changelog Summary

## Version baseline and source of truth

| Item | Value |
| --- | --- |
| SDK | **0.5.3** |
| Android Demo | **1.13.64 (124)** |
| Minimum firmware for red/infrared light | **01.08.06** |
| Android minSdk | 23 |
| iOS minimum | 13+ |
| Node.js backend | 18+ |

> **Source of truth**: source code (`uni_modules/v19-ring-sdk/utssdk/`, `native/{android,ios,harmony}/`, `server-sdk/`) > contract gate > documentation. When documentation conflicts with code, the code wins.
> Capabilities marked "device verification pending" passed code and protocol-vector checks but have not been tested on hardware; do not treat them as device-proven.
