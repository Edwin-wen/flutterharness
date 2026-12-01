# 直连模式：不经过 Host，直接连模型 API

除了连接本地 DSH Host，App 还能直接对接一个 OpenAI 兼容端点（DeepSeek 或其它网关）。
本文记录这个模式的**能力边界**与实现取舍。

## 一句话

直连模式是**聊天客户端**，不是 agent。它拿到的只有模型的文字输出。

## 与 Harness 模式的差距（实测确认）

| 能力 | Harness Host | 直连 API |
|---|---|---|
| 工具真的执行 | ✅ bash / 文件 / grep / 终端 | ❌ **API 只会"请求"工具调用，没有人执行** |
| Agent 循环（工具→结果→继续） | ✅ | ❌ 单轮问答 |
| 沙箱与权限审批 | ✅ | ❌ 无事可批 |
| 会话日志（续跑 / fork / 回滚 / 压缩） | ✅ 追加式事件日志 | ❌ 只有本地消息数组 |
| 提示词组装 | ✅ 人格 + 工具 schema + AGENTS.md + 技能目录 + 运行时上下文 | ❌ 只有你填的系统提示词 |
| 子 agent / 团队 / 后台任务 / 终端 | ✅ | ❌ |
| 技能 / 插件 / MCP / 预设 / 命令 / 定时 / 目标 | ✅ | ❌ |
| 工作区与文件引用 | ✅ | ❌ 只能发图片 |
| 崩溃后修复中断轮次 | ✅ | ❌ |
| 多 provider 路由 | ✅ | ❌ 一个端点一个模型 |

**保留的能力**（直连也有）：

- 流式输出
- 思考过程（`reasoning_content`，单独通道，折叠展示，不回灌进下一轮）
- 图片输入（`deepseek-flash` 支持；用内联 base64 data URL）
- 推理强度 `reasoning_effort`（`low` / `high` / `max`，按模型声明的可选值）
- 函数调用**协议**（API 支持，但客户端没有执行器，所以不启用）
- 1M 上下文（`deepseek-flash` / `deepseek-v4-pro` 均为 1048576）

## 为什么不做"半个 agent"

API 的工具调用只返回"我想调用 get_time"，真正执行要有人跑。手机上：

- 没有 shell、git、构建环境可给工具用；
- 文件系统只有应用沙盒，读写自己的缓存对用户没有价值；
- 审批没有意义，因为没有任何东西会被执行。

所以直连模式**刻意不注册工具**。假装有，只会让用户以为 agent 在干活。

## 实现要点

### 协议层：`packages/direct_llm`（纯 Dart，可测）

- SSE 增量解析：分片落在 JSON 中间、`:` 注释保活、`data:` 多行、缺 `[DONE]` 也能收尾
- 一个 chunk 可能**同时**带 content 和 `finish_reason`；只返回一个事件会丢掉 finish/usage，
  因此解析结果是一个字段集合而不是单个事件
- 错误分类：401/403 → `DirectAuthError`；402/429/4xx → `DirectApiError`（保留 provider 原文）；
  连不上/TLS → `DirectTransportError`
- 测试用**真实 HTTP 服务器**发 SSE，而不是 mock 传输层——分片边界只有真 socket 才靠谱

### 存储

- URL / key / 模型 / 强度 / 系统提示词 存进与 DSH token **同一套分层安全存储**
  （Keychain/Keystore；鸿蒙降级为 0600 私有文件）
- 聊天记录存普通文件（不是凭据，没必要进 Keychain）

### 模式路由

启动顺序：恢复 DSH 配对 → 失败则读直连配置 → 都失败则显示模式选择页。

**恢复超时被限制在 6 秒**：Host 不可达时 TCP SYN 要等 20 秒，否则每次启动都像卡死。
用户主动配对仍用 15 秒。

## 实测

- `tool/probe/bin/direct_probe.dart` 对真实 `api.deepseek.com`：模型列表、中文流式回答、
  `reasoning_content` 分离（84 字符）、`finish=stop`、`usage` 正常
- App 内（Android 模拟器、真实 key）：配置 → 拉取模型（正确识别 `deepseek-flash` 支持图片、
  强度档位 low/high/max）→ 对话 → 中文提问 → 思考过程折叠 → 流式回答按 Markdown 渲染
- 配置与聊天记录跨重启保留

## 未验证

- 鸿蒙真机上的直连模式（构建通过；鸿蒙的 `uitest` 没有文本注入，没法自动填 key）
- iOS 真机上的直连模式（构建通过）
