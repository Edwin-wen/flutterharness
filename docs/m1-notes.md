# M1 实现笔记

记录 M1 期间从**真实 Host** 上得到、且与设计阶段推断不同的结论。
每条都附了验证方式，便于 Host 升级后复核。

## 1. `turn/end` 的成功原因是 `completed`，不是 `stop`

实测（跨 6 个会话取样）：

```
{kind: completed}    ← 正常结束
{kind: interrupted}  ← 被中断
```

而流里的 `finish` chunk 用 `{kind: stop}`。两套词表不同。

**踩过的坑**：初版把"非 `stop` 即失败"，导致每个成功轮次都显示红色错误横幅。
现在成功集合为 `{completed, stop, done}`，中断单独归为中性提示，只有带 `failure`
或未知 kind 才显示为错误。

代码：`packages/dsh_client/lib/src/session/transcript.dart` 的 `_turnEndNotice`。

## 2. 用户消息里混着 Host 注入的上下文

`user/message` 有两种来源，靠 `source.kind` 区分：

| `source.kind` | 含义 | 渲染 |
|---|---|---|
| `user` | 真人输入 | 右侧气泡 |
| `time-context` | 时间/时区提醒 | 折叠成一行「注入上下文」 |
| `tool-jobs` | 后台任务通知 | 同上 |

**踩过的坑**：不区分的话，每一轮都会多出一个占满屏幕的蓝色气泡，是用户从没打过的字，
把真正的对话淹掉。

## 3. `tool/call` 与 assistant 消息里的 tool-call 块是同一件事

在一个 55 次工具调用的会话上比对：`tool/call` 事件的 `callId` 与
`assistant/message.content[].type == 'tool-call'` 的 `id` **55/55 完全一致**。

所以只渲染 assistant 内容块 + 按 `callId` 折叠 `tool/result`；再把 `tool/call` 也画
一遍会让每个工具卡出现两次。

## 4. 一次用户操作可能触发**多个**审批

模型遇到沙箱拒绝会重试，每次重试都要重新申请权限。实测一次"写工作区外文件"的请求
产生了 **3 个** `approval/request`。

结论：审批 UI 必须是**队列**而不是单个弹窗，且每答完一个要允许下一个出现。

代码：`AppState` 用 `Map<eventId, PendingApproval>` 保存所有待答项。

## 5. 用 `/etc` 做审批测试会得到假阴性

`danger-full-access` 只是解除 Harness 的沙箱；写 `/etc` 还需要 root。测试时模型会
一直失败重试，表现为"审批点了没用"。

**正确的测试目标**是用户可写、但在会话工作区之外的路径，例如
`~/Desktop/xxx.txt`。

CLI 验证脚本：`tool/probe/bin/approval_probe.dart`（会自动应答全部审批并等待轮次完成）。

## 6. 后台超过两个心跳周期，socket 就没了

把 App 切到后台约两分钟再回来，连接已断。Host 会断开"两个心跳周期无活动"的 peer，
而 Android 后台会冻结应用的网络处理。

**处置**：`AppState` 自动重连（1s/2s/4s/8s/10s 封顶的退避），并在
`AppLifecycleState.resumed` 时主动检查。token 只存在内存里，所以重连不需要用户重新输入。

## 7. 一个 cookie 只能配一条 socket，所以重启必然要重新配对

Host 的 cookie 与它授权的 WebSocket 同生命周期；socket 一关，后续带该 cookie 的
请求就被拒绝。这意味着**持久化 cookie 毫无意义**，要持久化的是启动 token。

而 token 是 owner 级凭据。M1 因此**不做持久化**：token 只存在内存，App 重启后重新粘贴。
M2 应把它放进 Keychain/Keystore/HUKS —— 那需要先有平台抽象层。

开发期便利：`--dart-define=DSH_LAUNCH_URL="…"` 可让调试包自动配对（仅 `kDebugMode`）。
它会把 token 编进 APK，**只能用于调试包**。

## 8. 渲染层的两个决定

- **流式预览与耐久消息会重复**。`text-delta` 拼出的是预览，随后 `assistant/message`
  带着相同内容落盘。收到耐久消息时必须丢弃预览，否则每条回复显示两遍。
- **Markdown 用块级渲染**（`package:markdown` 解析 + 自绘 widget），代码块单独横向
  滚动。纯 Dart，三端行为一致。

## 9. 未验证项（需如实记录）

| 项 | 状态 |
|---|---|
| `user-questions` 真实请求 | 只做了 widget 测试与解码测试，**没有触发到真实提问** |
| 审批 `cancel` 帧 | 只做了代码路径，**未观测到真实取消** |
| 图片/文件附件上传 | 未实现 |
| iOS 真机运行 | 构建通过，**安装仍被 Apple ID 登录挡住** |
| HarmonyOS 真机运行 | ✅ **已安装并跑通**（见下） |

## 10. 鸿蒙真机验证结果（2026-12-01）

DevEco 的自动签名已对新包名 `com.edwin.flutterharness` 重新签发，HAP 变为
`entry-default-signed.hap`，可直接用 `hdc install` 装到真机（ALN-AL00 / API 26）。

实测通过：

- 启动、配对页渲染
- 配对（用 `--dart-define=DSH_LAUNCH_URL` 注入）、会话列表
- 打开会话：历史事件、工具卡、Markdown、折叠的思考过程
- HTTP + WebSocket 均连通（应用运行在真机上，Host 在 Mac 上，走局域网）

顺带印证了审批链路端到端可用：会话里能看到"Wrote hello … Verified: file exists,
owned by edwin, 5 bytes"，即审批通过后命令真的执行了。

> 注意：`--dart-define` 会把 token 编进 HAP。上面这次只是为了无键盘环境下的验证。
> 正式包不要带这个参数。
