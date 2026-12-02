# Flutter Harness Mobile — 设计与协议

面向 Android / iOS / HarmonyOS 三端的 DeepSeek Harness 手机客户端。

## 一句话结论

手机端**不跑 Host**，只做远端 Host（`dsh web`）的**瘦客户端**：用纯 Dart 复用 Host 的
HTTP/WebSocket 协议，UI 用原生 Flutter 重写。鸿蒙走 CPF-Flutter 适配 SDK，Android/iOS 走
官方 Flutter，**两者锁定同一上游版本号以消除 Dart 语言集差异**。

## 文档语言约定

**每个文档都必须有中文版**，这条由 `tool/check_docs.py` 在 CI 里强制（`docs` job）。

| 情况 | 命名 |
|---|---|
| 正文是中文 | 直接用 `<名字>.md` |
| 正文是英文 | 保留 `<名字>.md`，另加 `<名字>.zh.md`，两者顶部互相加切换链接 |

语言按**正文内容**判定，不看文件名——`protocol/transport.md` 是中文的，把它改名成 `.zh.md`
会和 README 的英文版约定冲突。校验脚本会拒绝三种情况：英文文档缺中文版、中英文版本没有互相
链接、中文文档多余地又有一个 `.zh.md`。

`docs/` 下这 10 篇目前都只有中文版。如果需要英文读者也能读，得补 `.en.md` 并同步维护两份——
这是一项独立的翻译工作，尚未做。

## 文档索引

| 文档 | 内容 |
|---|---|
| [adr/0001-mobile-client-architecture.md](adr/0001-mobile-client-architecture.md) | 三条路线的取舍，为什么排除本地 Host 与 WebView 套壳 |
| [adr/0002-flutter-version-strategy.md](adr/0002-flutter-version-strategy.md) | 两套流水线怎么落地而不牺牲代码统一 |
| [protocol/transport.md](protocol/transport.md) | 认证、信任边界、一元 RPC、WebSocket mux |
| [protocol/session-events.md](protocol/session-events.md) | 会话生命周期、`session/follow` 增量、审批与提问回传 |
| [protocol/codegen.md](protocol/codegen.md) | 从 Typert 描述符生成 Dart 强类型 API |
| [environment.md](environment.md) | 本机工具链现状、两套 SDK 的踩坑与处置 |
| [roadmap.md](roadmap.md) | M0–M3 里程碑与出口标准 |
| [direct-mode.md](direct-mode.md) | 直连模型 API 模式：能力边界与取舍 |
| [m1-notes.md](m1-notes.md) | M1 期间从真实 Host 得到的、与设计推断不同的结论 |
| [../app/](../app/) | Flutter 应用：配对、会话列表、对话、审批 |
| [../packages/dsh_client/](../packages/dsh_client/) | 协议层 + 转写模型（纯 Dart） |

## 事实基线

本套文档基于本机安装的 **`@deepseek-ai/dsh` 0.2.2-rc.5**（Desktop 发行版，位于
`/Applications/DeepSeek Harness.app/Contents/Resources/app.asar/dsh/`）。

协议细节均标注了来源文件，便于随版本升级回溯核对：

- 一元 RPC 信封：`@deepseek-ai/dsh-client-connection/src/rpc.ts`
- 信任与认证：`@deepseek-ai/dsh-client-connection/src/api-request-trust.ts`、`src/browser-auth.ts`
- 流与事件 wire 格式：`@deepseek-ai/dsh-api-gateway/src/stream-protocol.ts`
- 会话帧类型：`@deepseek-ai/dsh-api-session-controller/src/types.ts`
- 审批与提问：`@deepseek-ai/dsh-user-approval/src/types.ts`、`@deepseek-ai/dsh-user-questions/src/types.ts`

> ⚠️ DSH 仍处 `0.2.x` 预发布阶段，Remote 契约未冻结。所有协议结论都应在每次 Host
> 升级后重新核对，代码生成器是应对手段而非免责理由。

## 关键决策速览

| 议题 | 决策 |
|---|---|
| Host 部署 | 只连自己的开发机（局域网 / VPN） |
| UI 路线 | 原生 Dart UI，偶发页面可内嵌 WebView |
| 鸿蒙排期 | M0 就打通真机出 HAP |
| Flutter 基线 | 两套流水线，同一上游版本号 |

## 目录规划（尚未创建）

```
docs/            设计与协议（当前只有这些文件）
app/             Flutter 应用，三端同一工程（含 ohos/）
packages/
  dsh_client/    协议层 + 生成代码，纯 Dart，可在无设备环境跑单测
  dsh_ui/        设计系统、Markdown / 代码块 / diff 渲染
tool/
  gen_api/       Typert 描述符 → Dart API 生成器
  replay/        协议 fixture 录制与回放
```

`packages/dsh_client` 刻意做成**独立可测的纯 Dart 包**：它不依赖 Flutter，
因此能在 CI 里无需模拟器就跑完整协议测试。这是 M0-b 能够脱离 UI 验证协议的前提。

