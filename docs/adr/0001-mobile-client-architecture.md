# ADR-0001：手机客户端架构

- 状态：已接受
- 日期：2026-11-29
- 决策者：项目负责人

## 背景

目标是基于 Flutter 开发一套兼容 Android / iOS / HarmonyOS 的 DeepSeek Harness 手机应用。
Harness（下称 DSH）是 Node.js 上由 Cordis 插件树驱动的 agent runtime：模型适配器、工具注册表、
会话日志、agent loop 本身都是可替换插件。

## 决策

**手机 App 是远端 DSH Host 的瘦客户端。**

- Host 以 `dsh --profile web` 运行在开发机 / 服务器上。
- App 内用纯 Dart 实现协议层（认证、一元 RPC、流、事件），UI 用原生 Flutter 重写。
- 不尝试在设备内运行 Host。

## 备选方案与否决理由

### 方案 A：原生 Flutter 客户端（采纳）

Dart 重写 UI，直连 Host 的 `/api`。交互体验最好，能覆盖手机端真正需要的操作：审批、
流式输出、中断、diff 查看、任务追踪。

代价：工作量大，且需跟进 DSH 的预发布协议演进。

### 方案 B：WebView 套壳现有 Web GUI（否决为主路线）

把已有 React 页塞进 `webview_flutter`。工作量极小，几乎零维护。

否决理由：现有 Web GUI 是为大屏桌面设计的，在手机上不是"体验差一点"，而是**核心链路不可用**。
审批弹窗、多列布局、代码块横向滚动在小屏上无法顺畅操作。而"在手机上盯 agent 干活"恰恰
是这个 App 存在的唯一理由。

保留用途：插件市场详情页、OAuth 授权页这类**偶发、非核心**的页面仍可内嵌 WebView，
避免为一次性界面重写一套 Flutter 实现。

### 方案 C：手机端本地运行 Host（否决）

技术上不可行，且不是工程量问题：

- iOS 禁止 `fork`/`exec` 与 JIT，无法承载 Node 运行时。
- HarmonyOS 没有官方 Node 运行时。
- 即使走 ACP（`dsh-acp`）或 SDK 协议，那也需要一个 Host 进程存在，只是换了传输层。

## 后果

### 正面

- 三端共享 100% 业务代码与协议层，只有平台能力需分别适配。
- Host 侧零改动，可继续用官方发行版。

### 负面 / 需承担

1. **网络可达性成为硬前提。** 手机必须能访问到 Host。当前决策限定为局域网 / VPN，
   公网访问需另外设计 TLS 与配对分发。
2. **协议版本耦合。** Host 用 `0.2.2-rc.5`，App 必须匹配。缓解手段见
   [codegen.md](../protocol/codegen.md)：由 Typert 描述符生成 Dart API，升级时重跑生成器。
3. **认证模型受限。** DSH 采用 owner-only Peer 模型，一条 cookie 绑定一条 WebSocket，
   且没有登出接口。这些约束必须显式反映在 App 的状态机里（见
   [transport.md](../protocol/transport.md)）。
4. **审批不可省略。** `approval/request` 与 `user-questions/request` 是 waterfall 事件，
   客户端不应答则该轮次直接挂起。审批 UI 是 MVP 必需项，不是增强功能。

## 应用标识

三端统一使用 `com.edwin.flutterharness`（Android `applicationId`、iOS
`PRODUCT_BUNDLE_IDENTIFIER`、HarmonyOS `bundleName`）。三处必须始终一致：任何一处
不同都会让"同一个 App"在三个商店/设备上变成三个互不相干的应用，签名与升级链也随之断裂。

## 相关决策

- [ADR-0002](0002-flutter-version-strategy.md)：Flutter 版本策略
