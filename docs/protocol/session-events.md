# 会话与事件协议

来源：`@deepseek-ai/dsh-api-session-controller`（`src/types.ts`、`src/history/`）、
`@deepseek-ai/dsh-user-approval`、`@deepseek-ai/dsh-user-questions`。
适用版本：`@deepseek-ai/dsh` 0.2.2-rc.5。

本文覆盖手机端 MVP 必须实现的会话链路。传输层细节见 [transport.md](transport.md)。

## 1. 会话生命周期

| 端点 | 用途 |
|---|---|
| `session/list` | 列出可见会话（不激活 Agent） |
| `session/create` | 新建会话，或复用空白会话 |
| `session/prompt` | 提交一条输入 |
| `session/follow` | 跟随会话日志（流） |
| `session/control` | Host 全局控制流：投影基线与增量（流） |
| `session/events` | 按游标读取一页历史 |

### 1.1 `session/list`

请求 `{ cursor?: string }`，响应：

> **实测踩坑**：`session/list` 的 `cursor` 是可选的，但参数本身是**必填**的，且参数名是
> `_request`（带下划线）。所以 `args` 必须是 `{"_request": {}}`，传 `{}` 会得到
> `args fields do not match the descriptor: missing "_request"`。

```jsonc
{ "items": [{
  "sessionId": "...",
  "updatedAt": 1730000000000,
  "running": true,
  "blank": false,
  "agentAvailable": true,
  "cwd": "/path",
  "parentSessionId": "...",     // 子 agent 才有
  "origin": "subagent",
  "formatStatus": "current"     // 或 "migration-required"
}]}
```

注意 `agentAvailable` 与 `running` 是两个独立维度：前者表示有活的 Agent 句柄，
后者表示当前正在跑。UI 上"有个 dot 在转"应该看 `running`。

### 1.2 `session/create`

```jsonc
// 请求（全部可选）
{ "cwd": "/path", "agentPreset": "standard", "sessionId": "<复用空白会话>" }
// 响应
{ "sessionId": "...", "agentPreset": "standard" }
```

`workspaceId` 与 `cwd` **互斥**。响应里的 `sessionId` 可能与请求不同（复用判定后可能新建），
**必须以响应为准**。

### 1.3 `session/prompt`

```jsonc
{
  "requestId": "<客户端生成，必须唯一>",
  "sessionId": "...",
  "mode": "queue",              // 或 "steer"
  "content": [
    { "type": "text",  "text": "..." },
    { "type": "image", "mediaType": "image/png", "data": "<base64>", "name": "shot.png" },
    { "type": "file",  "receiptId": "<上传回执>" }
  ],
  "clientTimeZone": "Asia/Shanghai"
}
```

- `requestId` 是**幂等键**：已入队或已记录的 `requestId` 重发不会重复插入。
- `mode: "queue"` 排队；`mode: "steer"` 尝试打断当前轮次。
- 内容既无有效文本也无附件时，Host 在解析 Agent 前就拒绝。
- 图片走 base64（`data`），文件走上传回执（`receiptId`）。

## 2. `session/follow`：会话直播

这是手机端最核心的一条流。

### 2.1 打开

```jsonc
// payload.args —— 注意整体包在 request 下
{
  "request": {
    "address": { "kind": "session", "sessionId": "..." },
    "assistantStream": true,      // 必须为 true 才能拿到流式 token
    "maxMessages": 50,
    "turnWindow": { "minMessages": 20, "minTurns": 5 }
  }
}
```

> **实测踩坑**：这个端点的描述符参数名是 `request`，所以 wire 上是 `args.request`，
> **不是**把 `address`/`assistantStream` 平铺到 `args` 上。平铺会被拒绝：
> `args fields do not match the descriptor: missing "request"; unexpected "address", "assistantStream"`。
> 这是"参数名即 wire 字段名"这条规则的直接后果，`session/prompt`、`session/create` 同理。

子 agent 的地址形态：

```jsonc
{ "kind": "subagent", "parentSessionId": "...", "childSessionId": "...", "mode": "continuable" }
```

### 2.2 首帧：快照

流打开后**第一帧必定是 `snapshot`**：

```jsonc
{
  "type": "snapshot",
  "header": { "version": 1, "id": "...", "createdAt": ..., "cwd": "...", "isSeeded": false, "agentPreset": "standard" },
  "cursor": 1234,                       // 本次快照覆盖到的日志末端 seq
  "records": [ { "type": "event", "event": {...} }, ... ],
  "hasMore": true,
  "projections": { ... },
  "assistantStream": { "revision": 7, "activeAttempt": { "attemptId", "startedAfterSeq", "turn", "step", "nextIndex", "stream": [...] } }
}
```

**`cursor` 是关键**：它是快照已覆盖的耐久事件序号。断线重连时可以用它判断是否有缺口。

### 2.3 后续帧

快照之后是三种帧的混合：

```jsonc
// 耐久事件
{ "type": "event", "event": { "type": "assistant/message", "seq": 1235, "time": ..., "data": {...}, "surfaceOp": "append" } }

// 流式增量（仅当 assistantStream: true）
{ "type": "assistant-stream", "frame": {
  "type": "chunk", "attemptId": "...", "revision": 7, "index": 12, "time": ..., "chunk": {...}
}}
```

`assistant-stream` 帧的 `type` 有三态：`start` / `chunk` / `end`。

### 2.4 两条独立的序号

- **`seq`**：耐久事件号，单调递增，可缺口检测、可断点续读。
- **`revision` + `index`**：进程本地的流式帧号。`revision` 在 Agent 重启后会重新从 1 开始。

> **这是最容易写错的地方**：`revision` 归零不代表数据丢了，而是进程内计数器换了代。
> 遇到 `revision` 回退，正确做法是丢弃旧的 live chunk 集合、以新的 `start` 帧重建，
> 而不是判定为错误并重连。

### 2.5 `index` 必须连续

流式帧的 `index` 是**稠密递增**的。一旦发现跳号（期望 `n`，实际 `n+2`），
说明漏帧，必须**重开 follow 流**重新拿快照基线。

### 2.6 终态结算

`end` 帧的 `outcome` 决定如何处理暂存的 live chunk：

```jsonc
{ "kind": "committed", "eventType": "assistant/message", "seq": 1240 }  // 落盘成功
{ "kind": "abandoned" }                                                 // 放弃，立即清理
```

- `committed`：对应的耐久事件（`seq` 匹配）随后会到达，届时应以耐久事件替换 live chunk。
- `abandoned`：直接丢弃暂存内容。

## 3. 历史分页

### 3.1 `session/events`

```jsonc
// 请求
{ "address": {...}, "throughSeq": 1234, "beforeSeq": 1200, "maxMessages": 30, "turnWindow": {...} }
// 响应 SessionEventsPage
{ "records": [...], "hasMore": true, "cursor": 1234 }
```

- `cursor` 是本次读取的**包含性切点**：传入的 `throughSeq`，未传则是本次读到的日志末端。
  它**不是**下一页游标 —— 这一点极易误解。
- 向前翻页靠 `beforeSeq`：把它设为**当前页最早记录的 `seq`**，再请求一次即可。
- `hasMore` 表示更早的方向还有内容。

### 3.2 `session/control`：全局投影

打开后首个帧是完整基线，此后只发变更：

```jsonc
{ "type": "baseline", "value": { "projections": { "<sessionId>": {...} } } }
{ "type": "projection", "sessionId": "...", "seq": 123, "changes": [{ "key": "userQuestions", "val": {...} }] }
```

> 重连时**每代都重发完整基线**，客户端应整体替换而非增量合并 —— 否则会残留上一代的脏投影。

## 4. 审批（`approval/request`）

### 4.1 为什么必须实现

`approval/request` 是 **waterfall 事件**。Host 侧工具执行前若需人类授权，会停在这里等应答。
客户端不应答 → 该轮次**永久挂起**（直到 Host 侧超时或会话被取消）。

### 4.2 请求载荷

```jsonc
{
  "event": "approval/request",
  "eventId": "e1",
  "agentId": "...",
  "request": {
    "toolName": "bash",
    "callId": "...",
    "reason": "Run: rm -rf build/",
    "displayReason": { "en": "...", "zh": "..." }
  }
}
```

注意 `agent` 字段在传输中被投影为 `agentId`，`signal` 被剥离。

### 4.3 应答

```jsonc
{ "kind": "result", "value": "allowed-once" }   // 或 "rejected" / "cancelled" / "unavailable"
```

四种取值都是字符串字面量，**没有** "always allow"。

> 注意区分：`user-questions` 的 `intent.kind === 'approval'` 里可以带一个 `always` 选项标签，
> 那属于 **user-questions 通道**，不是本节的 `approval/request`。两条通道的回答词表不同，
> 不要混用。

### 4.4 超时与撤销

- Host 可随时发 `{type:'cancel', eventId}` 撤销请求。收到后**必须**关闭对应弹窗，
  不能再提交应答（提交会因 `eventId` 已失效而报错）。
- 若客户端在后台或被杀死而未应答，Host 侧会以 `unavailable` 兜底：
  **失败闭合**，即拒绝执行。

## 5. 提问（`user-questions/request`）

与审批同构，但载荷和答案结构不同。

### 5.1 请求

```jsonc
{
  "request": {
    "questions": [{
      "id": "q1",
      "question": "选哪个方案？",
      "detail": "可选补充说明",
      "header": "方案选择",
      "options": [{ "label": "A", "description": "..." }, { "label": "B" }],
      "multiSelect": false,
      "intent": { "kind": "plan-review", "approve": "A" }
    }],
    "wait": { "callId": "...", "timed": true }
  }
}
```

### 5.2 答案

```jsonc
{ "kind": "result", "value": { "answers": [
  { "id": "q1", "selected": ["A"], "custom": "补充文本（可选）" }
]}}
```

### 5.3 `intent` 是呈现提示，不是协议分支

`intent.kind` 目前有 `plan-review` 与 `approval` 两种。它**只影响 UI 怎么画**，
答案编码完全一致。UI 不认识的 `kind` 应当退回通用选项列表渲染 —— 这样 Host 新增
intent 时客户端不会崩。

### 5.4 超时语义

`wait.timed === true` 表示这是**前台等待**，需要客户端认领。超时后答案仍可能作为
新的一轮 `user-question-reply` 送进来。因此 UI 在超时后应把卡片置为"已超时，仍可回答"，
而不是直接丢弃。

## 6. 断线恢复的正确姿势

```
连接断开
  → 作废所有 live chunk 暂存（revision 归零）
  → 重新 /connect 换 cookie
  → 重开 session/follow（携带已知最大 seq 作为参照）
  → 收到 snapshot，用 snapshot.cursor 与本地最大 seq 比对
      若 snapshot.cursor < 本地最大 seq：本地有 Host 未知的事件 → 丢弃本地并全量重建
      若 snapshot.cursor > 本地最大 seq：中间有缺口 → 用 session/events 补齐
      相等：无缺口，继续
  → 重建 userQuestions 等投影（control 流每代重发基线）
```

> 简化策略（推荐 v1）：**任何断线都直接以 snapshot 全量重建，不做增量补齐。**
> 会话量级不大，重建代价远低于把增量逻辑写对。等 M2 再优化。

## 7. 会话事件类型（MVP 需渲染的集合）

`event.type` 是开放字符串集合，客户端必须**容忍未知类型**（渲染成通用兜底卡片）。

MVP 优先支持：

| 事件 | 渲染 |
|---|---|
| `user/message` | 用户气泡（文本 / 图片 / 文件引用） |
| `assistant/message` | Agent 回复，含内嵌的紧凑流 |
| `assistant/attempt` | 失败的尝试（重试、取消、流错误） |
| `tool/call` | 工具调用卡片（名称 + 参数） |
| `tool/result` | 工具结果（Markdown / 代码 / 错误） |
| `turn/start` / `turn/end` | 轮次边界（用于分组与耗时） |
| `step/start` / `step/end` | 步骤边界 |
| `approval/asked` / `approval/decided` | 审批审计（历史回放时显示"曾请求并批准"） |
| `system/message` | 系统提示词变更（默认折叠隐藏） |

其余未知类型统一渲染为：`<事件名> · seq <n>` 的可展开 JSON 卡片。
