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
| 图片附件上传 | ✅ 已实现；**协议层已对真 Host 验证**（见 §12），相册/相机选择在鸿蒙上降级 |
| 配对持久化 | ✅ 已实现并在 Android / 鸿蒙真机验证（见 §14） |
| iOS 真机运行 | ✅ 构建、签名、安装、启动均成功；视觉验证用模拟器（§11） |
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

## 11. iOS：真机可装，截图要用模拟器

Apple ID 重新登录后，命令行签名链路打通：

```
flutter build ios --debug         → Runner.app（Apple Development: LIANG YAOWEN，team YK4WKE5WAM）
xcrun devicectl device install app --device <udid> build/ios/iphoneos/Runner.app   → App installed
xcrun devicectl device process launch --device <udid> com.edwin.flutterharness    → Launched
```

**截图不能这样拿**：`idevicescreenshot`（Flutter 自带）需要挂载开发者镜像，
否则报 `Could not start screenshotr service: Invalid service`。

所以视觉验证改走模拟器，它本地原生运行、不需要镜像：

```sh
flutter build ios --simulator --debug --dart-define=DSH_LAUNCH_URL=…
xcrun simctl boot <udid> && xcrun simctl install booted build/ios/iphonesimulator/Runner.app
xcrun simctl launch booted com.edwin.flutterharness
xcrun simctl io booted screenshot /tmp/sim.png
```

实测通过：会话列表、连接状态、中文排版都正常。

## 12. 图片附件：协议已通，选择能力分平台降级

`session/prompt` 的 content 直接接受内联 base64 图片：

```jsonc
{ "type": "image", "mediaType": "image/png", "data": "<base64>", "name": "shot.png" }
```

**已对真 Host 验证**：`tool/probe/bin/image_probe.dart` 发送一张真实 PNG，
Host 接受 prompt 并完成轮次（`IMAGE TURN COMPLETED`）。Host 会按字节校验声明的
媒体类型，所以客户端必须**嗅探 magic bytes** 而不是相信文件扩展名——否则一个改名的
文件会让整条 prompt 被拒。

**选择能力**：`image_picker` 有 Android/iOS 实现，**没有 OpenHarmony 实现**。
因此它被包在 `app/lib/src/platform/image_source.dart` 门面后面，返回四态之一：

| 结果 | 含义 |
|---|---|
| `PickSuccess` | 拿到图片 |
| `PickCancelled` | 用户取消 |
| `PickUnsupported` | 平台没有这个能力（鸿蒙）→ 提示"可以先发文字" |
| `PickFailure` | 真正出错（如尺寸超限） |

鸿蒙上 `flutter build hap` 仍能通过（插件只是不会被注册），运行时抛
`MissingPluginException`，由门面翻译成可读提示，而不是崩溃或静默。

**iOS 必需的两条 Info.plist 声明**（缺了会在打开选择器瞬间被系统杀掉）：
`NSPhotoLibraryUsageDescription`、`NSCameraUsageDescription`。已添加。

## 13. 一条关于测试手段的教训

模拟器上靠 `adb shell input tap x y` 点击审批按钮**不可靠**：输入法弹出/收起动画期间
掉帧严重（日志里成片 `Missed SF frame ... IME_INSETS_SHOW_ANIMATION`，甚至 Activity
重建），内容也在流式更新，截图量出的坐标在下一次触摸时已经失效。我为此浪费了多轮。

正确做法是把链路拆成能确定性验证的三段，全部覆盖：

| 环节 | 手段 |
|---|---|
| 按钮 → 回调 | widget 测试（直接 pump 卡片并点 finder） |
| 回调 → 线上载荷 | `InteractionResponder` + 假 `RpcCaller` 断言精确 JSON |
| 载荷 → Host | CLI 探针（`approval_probe.dart`，真 Host、真审批、真完成） |

**结论**：像素级点击不是验证手段。真机截图只用来确认"长得对"。

## 14. 配对持久化：存 token，不存 cookie

### 为什么不能存 cookie

Host 的 cookie 与它授权的 WebSocket 同生命周期：socket 一关，带该 cookie 的后续请求就被拒。
进程退出必然关 socket，所以**存 cookie 毫无意义**。要存的是启动 token。

### 存在哪

token 是 owner 级凭据，能对 Host 做任何事，所以按平台能力分层：

| 平台 | 实际落点 | 保护 |
|---|---|---|
| Android | `FlutterSecureStorage.xml`（密文） | AES-GCM 数据 + RSA-OAEP 包裹，密钥在 Keystore |
| iOS | Keychain | 系统钥匙串，`first_unlock` 允许后台重连 |
| HarmonyOS | `cache/dsh_pairing.json`，权限 `0600` | **仅应用沙箱**，没有硬件保护 |

鸿蒙这一档是降级：`flutter_secure_storage` 只有 android/darwin/linux/web/windows 实现。
门面 `TieredCredentialStore` 探测到 `MissingPluginException` 后切到文件，并在设置菜单里
**如实显示当前用的是哪一档**——让用户误以为有 Keychain 级保护是更糟的选择。

> 后续应把鸿蒙这一档换成 Asset Store Kit（`@ohos.security.asset`），需要一个小的 ArkTS
> 通道。当前标记为已知不足，不做静默掩盖。

### 生命周期

| 场景 | 行为 |
|---|---|
| 首次配对成功 | 写入（**只在真的连通之后**，避免存下一个从没验证过的 token） |
| 重启 App | 直接恢复，不停留在配对页 |
| Host 重启（token 换新） | 恢复失败 → **清除凭据** → 配对页说明"上次保存的配对已失效" |
| Host 不可达（网络问题） | 保留凭据，配对页显示具体网络错误，下次还能恢复 |
| 用户点「忘记此 Host」 | 二次确认 → 清除两档 + 断开连接 |

区分「token 失效」和「暂时连不上」是关键：前者要清，后者清了就是白白让用户重新粘贴。

### 实测（真机）

Android：
```
首次启动（dart-define 注入）→ 连接成功
shared_prefs/FlutterSecureStorage.xml → 密文（base64，不可读）
force-stop → 重启 → 直接进会话列表
重启 Host（换 token）→ 重启 App → 配对页 + "上次保存的配对已失效"
shared_prefs 中该 key 已被删除
```

鸿蒙：
```
hdc install → 启动 → 连接成功
/data/app/el2/100/base/com.edwin.flutterharness/haps/entry/cache/dsh_pairing.json  -rw------- 91 bytes
aa force-stop（pid 6781 → 无）→ aa start（pid 7409）→ 直接进会话列表
```

### 两个要知道的行为

- **iOS Keychain 在卸载后仍然存在**。重装 App 会恢复旧配对，这通常是想要的；若用户想
  彻底清掉，用「忘记此 Host」。
- 文件档落在 **cache** 目录：系统在存储紧张时可能清理它。这不是 bug 而是可接受的降级——
  凭据没了就重新配对，不会丢数据。
