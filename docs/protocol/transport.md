# 传输层协议

来源：`@deepseek-ai/dsh-client-connection`、`@deepseek-ai/dsh-api-gateway`。
适用版本：`@deepseek-ai/dsh` 0.2.2-rc.5。

## 1. 端点总览

| 路径 | 方法 | 用途 |
|---|---|---|
| `/connect` | GET | 用启动 token 换取 cookie，重定向到 mux |
| `/api/<ns>/<method>` | POST | 一元 Remote 调用 |
| `/api/remote.mux` | WebSocket | 所有逻辑流（含会话跟随、事件流） |
| `/api/remote.mux` | （握手） | 升级需通过 `admit()` 认证 |

`/api` 之下还有若干**精确 Fetch 路由**（文件上传、会话日志下载等），它们绕过 Gateway
的访问检查，只对 owner Peer 开放。

## 2. 认证流程

### 2.1 换取凭证

```
GET /connect?token=<launch-token>&interactions=answer
  → 302, Location: ./api/remote.mux
  → Set-Cookie: <authority-bound-name>=<signed-payload>; Path=/; HttpOnly; SameSite=Strict[; Secure]
```

要点（来源 `src/browser-auth.ts` 的 `authorizeConnect`）：

- `interactions` **必须恰好出现一次**，取值只能是 `answer` 或 `none`；缺失默认 `none`，
  重复或非法值返回 **400**。
- `token` 必须恰好出现一次且匹配本进程的启动 token，否则 **401**。
- 会先过 Host/Origin 信任检查，不通过返回 **403**。
- Cookie 名与签名内容都绑定 **authority（host + port + scheme）**，换端口即失效。

### 2.2 Cookie 语义

| 属性 | 值 |
|---|---|
| 名称 | 确定性生成，绑定 authority |
| 署名 | HMAC，密钥为 `client-connection/browser-session` 凭证记录 |
| 有效期 | 默认 **30 天**（`cookieMaxAgeDays`） |
| 安全属性 | `HttpOnly`、`SameSite=Strict`、`Path=/`；HTTPS 监听器下带 `Secure` |
| 登出 | **不支持**。只能删除凭证记录并重启 Host 来吊销 |

## 3. 信任边界（必须先过，与认证是两回事）

来源 `src/api-request-trust.ts`。每个 `/api` 请求都要过这道栅栏：

- Host 必须满足其一：回环地址 / 精确等于监听器的 bind IP（端口任意）/ 匹配 `trustedHosts` 条目。
- 若带 `Origin` 头，其 authority 必须与 Host 一致。
- `sec-fetch-site: cross-site` 直接拒绝。

> **对手机端的影响（重要）**：手机通过局域网 IP 访问时，Host 侧必须显式配置
> `--trusted-host <ip[:port]>`（或写进 profile 的 `connection.trustedHosts`）。否则
> 连接会以 403 失败，且错误信息只有 `forbidden`，很容易误判成认证问题。

`trustedHosts` 条目必须是**裸 authority**（`host` 或 `host:port`），大小写规范化后原样回写。
带路径、带 userinfo、零填充端口、非规范 IP 写法都会**在插件加载阶段**直接失败。

### 3.1 IPv6 的 authority 必须带方括号

IPv6 字面量里本来就有冒号，`::1:3090` 这种写法无法判断哪部分是端口，所以 authority 统一用
方括号形式。这不是可选风格——**cookie 签的就是这一种**。实测解出 `/connect` 下发的 cookie
载荷：

```
{"version":2,"authority":"[::1]:3090","id":"…","issuedAt":…,"expiresAt":…}
```

因此客户端发 `Host` 头、比对 audience、拼 mux URL 时都必须用 `[addr]:port`。发成
`::1:3090` 会同时挂掉信任栅栏和 audience 比对，而且这个字符串**连 URL 都解析不了**
（Dart 直接抛 `FormatException: Invalid port`）——所以错误会表现为配对阶段就崩，而不是 403。

三种输入的口径**故意不一样**，实测确认：

| 位置 | IPv6 写法 | 裸写会怎样 |
|---|---|---|
| `--host` 绑定地址 | `--host ::1`（裸字面量） | 正常 |
| `--trusted-host` | `--trusted-host [fda8::2]:3090` | 启动即失败：`is not a bare host[:port] authority` |
| 打印出的 URL / cookie authority | `http://[::1]:3090/` | — |

## 4. 一元 RPC

### 4.1 请求

```
POST /api/<namespace>/<method>
Content-Type: application/json

{
  "type": "client-request",
  "rpcId": "<uuid>",
  "method": "<namespace>/<method>",
  "payload": { "args": { ... } }
}
```

- `rpcId` 由客户端生成，服务端原样回显，客户端必须校验一致。
- `payload` **必须恰好包含一个 `args` 字段**，且 `args` 是普通对象（plain object）。
- `args` 的键集合必须与描述符**完全一致** —— 多字段、少字段都会在进入业务代码前失败，
  错误码 `gateway/arguments-invalid`。

### 4.2 响应

```
{
  "type": "server-response",
  "rpcId": "<回显>",
  "result": { "ok": true, "value": <业务结果> }
}
```

失败时：

```
"result": { "ok": false, "error": { "code": "...", "message": "...", "details": { ... } } }
```

### 4.3 二进制结果

当结果含 `Uint8Array` 时，响应降级为 `multipart/form-data`：

- `metadata` 部分：JSON 信封，但二进制位置填 `null`，并附 `attachments` 表
  （`path` / `codec: "bytes"` / `part`）。
- 其余部分：按 `part` 名索引的原始字节。

Dart 侧需要自行组装 `MimeMultipart` 解析。**建议 v1 先只支持 JSON 路径**，
二进制走单独文件下载路由，避免一上来就实现 multipart。

## 5. WebSocket mux

### 5.1 连接

`/api/remote.mux` 的升级请求同样要过 `admit()`：即需要上面那颗 cookie。
**一条 cookie 对应一条 socket** —— socket 关闭后，用同一 cookie 的后续 HTTP 请求会被拒绝。

> **实测踩坑**：Dart 的 `WebSocketChannel.connect()` **不发送任何 header**，用它连 mux 会被
> Host 以升级失败拒绝，而错误信息只有 "could not open"。必须用 `IOWebSocketChannel.connect`
> 并显式带上 `cookie` 与 `host` 头。这个坑在桌面 CLI 上不会暴露（因为它跑在 loopback，
> 但正确做法同样需要 header）。

### 5.2 客户端 → 服务端

```jsonc
{ "type": "open",   "streamId": "...", "endpoint": "<ns>/<method>", "payload": { "args": {...} } }
{ "type": "item",   "streamId": "...", "value": <上行项> }
{ "type": "end",    "streamId": "..." }
{ "type": "cancel", "streamId": "..." }
```

### 5.3 服务端 → 客户端

```jsonc
{ "type": "item",  "streamId": "...", "value": <下行项> }
{ "type": "end",   "streamId": "..." }
{ "type": "error", "streamId": "...", "error": { "code", "message", "details" } }
```

- `streamId` 由客户端生成，非空字符串。
- 所有帧都是**纯文本 JSON**，校验极严格（多余字段直接判非法）。
- 心跳：`websocketHeartbeatIntervalMs` 同时是 Ping 周期与活动超时；**连续两个周期无活动
  即断开**。移动网络下这个值需要调高，或由客户端主动保活。
- 压缩默认 `permessage-deflate`，仅对长度 ≥1024 的 JSON 文本生效。

### 5.4 断线重连

Connection 有内建退避策略（抖动 50%–100%，档位 500ms → 1s → 2s → 4s → 8s → 10s，
封顶后持续重试）。但对 App 而言更关键的是：

> **底层 socket 断开意味着整条连接代际失效，必须重新走 `/connect` 换 cookie，而不是只重开 socket。**

握手有 3 秒慢 Host 警告与 15 秒就绪超时；就绪以 `$events` 流发来的 `ready` 帧为准。

## 6. 转发事件（`$events`）

这是客户端**参与人机交互**的唯一通道，也是审批功能的基础。

### 6.1 打开

在 mux 上 `open` 一个特殊 stream：

```json
{ "type": "open", "streamId": "s1", "endpoint": "$events", "payload": { "args": {} } }
```

### 6.2 下行帧

| 帧 | 含义 |
|---|---|
| `{type:'ready', clientId, host:{home}}` | 首个帧，证明 Host 侧已就绪，携带 `clientId` |
| `{type:'emit', event, args}` | 单向通知，按 allowlist 转发 |
| `{type:'waterfall', event, eventId, agentId, request}` | **需要客户端应答**的交互请求 |
| `{type:'cancel', eventId}` | Host 撤销了先前的 waterfall 请求 |

### 6.3 上行应答

```
POST /api/$events/result
{ "args": { "clientId": "...", "eventId": "...", "outcome": { ... } } }
```

`outcome` 三种形态：

```jsonc
{ "kind": "next" }                                  // 不认领，交回 Host 后续监听器
{ "kind": "result", "value": <业务答案> }            // 认领并给出结果
{ "kind": "rejected", "error": { "name", "message", "code"?, "details"? } }
```

> ⚠️ `$events` 与 `$events/result` **要求 `interactions=answer`**。以 `none` 连接的 peer
> 无法挂载该通道 —— 这正是前后台切换时必须重连的原因。

## 7. 对 Dart 实现的直接影响

1. **必须维护单条长连接**，并把"连接代际"作为一等状态建模。
2. **重连 = 重新 `/connect`**，不能只重建 WebSocket。
3. **前后台切换要换 `interactions`**：后台用 `none`（不参与审批，避免与桌面抢答），
   回前台重连为 `answer`。
4. **HTTP 与 WS 共用一颗 cookie**，cookie jar 必须绑定 authority，不能跨 Host 复用。
5. **`rpcId` / `streamId` 校验不可省**，否则并发请求会串台。
