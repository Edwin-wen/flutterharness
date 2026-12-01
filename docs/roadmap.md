# 路线图

原则：**按风险排序，不按功能排序。** 最大不确定项最先验证。

## M0 · 风险验证（1–2 周）

目标不是做出功能，而是确认三个前提各自成立。**任一项失败都要先停下来重估方案，而不是绕过去。**

### M0-a 三端工具链打通

见 [environment.md](environment.md) 的验证清单。出口标准：

- [ ] Android 模拟器跑通 Hello World（已确认可用 AVD `Pixel_9`）
- [ ] iOS **真机**跑通 Hello World（设备 `framework-iPhone` / iOS 18.3.1 已连通）
- [ ] 鸿蒙**真机**跑通 HAP（设备 `FMR0223C13000138` / API 26 已连通）

> 2026-12-01 进展：两个 Flutter SDK 已安装并对齐到同一上游版本；
> HarmonyOS HAP 与 iOS 均已构建成功；Android 首次构建在装 NDK。
> 见 [environment.md](environment.md)。

### M0-b 协议连通性验证

工具已就绪：`tool/probe/bin/probe.dart`（纯 Dart CLI，不涉及 UI）。

```sh
source tool/env.sh && use_official
dart run tool/probe/bin/probe.dart --url "<dsh web: 的完整 URL>" --watch
```

- [x] `/connect` 换到 cookie，且能通过信任栅栏
- [x] `POST /api/session/list` 拿到真实会话列表
- [x] 打开 `/api/remote.mux`，`open` 一条 `session/follow`，收到 `snapshot`
- [x] 收到至少一个 `assistant-stream` 的 `chunk` 帧（需在桌面上发一条消息触发）
- [x] 打开 `$events`，收到 `ready` 帧

> **2026-12-01 实测全部通过**（Host 0.2.2-rc.5，以 `--host 10.13.146.32 --trusted-host`
> 启动）：
> ```
> ✓ cookie obtained, interactions=answer
> ✓ mux open
> ✓ 9 session(s)
> ✓ snapshot cursor=2592 records=326
> ✓ first chunk: {type: block-start, index: 0, blockType: text}
> ✓ chunks=5 events=18  (含 assistant/message)
> ✓ event channel ready
> ```
> 同一条链路在 **Android 模拟器上的 App 内**也跑通了：connected → mux open →
> `session/list -> 9 session(s)` → `snapshot cursor=20 records=21` → PROBE PASSED。

> 这一步刻意**不用 Flutter**，用纯 Dart CLI 跑。理由：把协议问题和 UI/平台问题
> 彻底隔离，出问题时不需要怀疑是不是 WebView/网络插件/平台差异。

### M0-c 录制回放基线

- [x] 回放工具：`packages/dsh_client/tool/replay_fixtures.dart`
- [x] fixture 约定：`packages/dsh_client/test/fixtures/README.md`
- [x] 录制工具：`tool/probe/bin/record_fixtures.dart`
- [x] 从真 Host 录制 5 个 fixture（已脱敏：路径/ID/文本替换为占位符，字段与类型保留）
- [x] 回放测试：`packages/dsh_client/test/fixture_replay_test.dart`（6 条）
- [x] 有一条测试专门检查 fixture 不含 `/Users/` 与 token

这个投入在 M1 会十倍收回：所有后续 UI bug 都能先在单测层排除协议因素。

**M0 总出口**：三个前提全部确认，且有一套可回放的协议 fixture。

---

## M1 · 可用 MVP（2026-12-01 已实现，真机联调通过）

目标：**用手机完整完成一次"提问 → 审批 → 看结果"。**

**已完成并实测**：配对 → 会话列表 → 打开会话（历史 + 直播）→ 流式渲染 →
发送消息 → 工具卡片 → 审批卡（真实弹出，含 Host 的理由）→ 中断/重连。

关键实测结论见 [protocol/session-events.md](protocol/session-events.md) 与
[m1-notes.md](m1-notes.md)。

### 功能范围

| 模块 | 内容 |
|---|---|
| 配对 | 手工输入一次；token 分层存储（Keychain/Keystore，鸿蒙降级为私有文件），支持"忘记此 Host" |
| 连接 | 单条长连接，连接状态可视化，断线自动重连 |
| 会话列表 | 拉取、刷新、新建 |
| 对话 | 历史加载、发送文本、流式渲染 |
| 审批 | `approval/request` 弹出、回应、处理 cancel |
| 提问 | `user-questions/request` 选项渲染、回应 |
| 中断 | 取消当前轮次（运行中出现停止按钮） |
| 图片 | 相册/拍照 → 内联 base64 发送（鸿蒙无选择器，降级提示） |

### 刻意不做

- 搜索、任务视图、子 agent 树（仅列出，不展开）
- 推送通知
- 多 Host 切换
- 文件（非图片）附件上传
- iOS/鸿蒙的安全存储硬件级方案（鸿蒙待接 Asset Store Kit）

### 出口标准

能在手机上在不碰电脑的情况下，完成一次需要审批的 agent 任务并看到结果。

---

## M2 · 好用

- 工具卡片精修（读文件、diff、命令输出、搜索结果）
- 会话搜索、会话重命名、fork
- 后台任务与子 agent 视图
- 断线增量补齐（替代 M1 的全量重建）
- 离线缓存最近会话
- 模型切换、推理强度切换

---

## M3 · 打磨

- 推送通知（审批到达、轮次完成）
- 主题 / 深色模式 / 无障碍
- 多 Host 管理
- 性能：长会话（千条以上）的列表虚拟化与增量渲染
- 平板 / 折叠屏适配

---

## 横向：持续投入项

这些不是某个里程碑的交付物，而是**每个迭代都要维护**的：

| 项 | 频率 | 说明 |
|---|---|---|
| 重新生成 Dart API | 每次 Host 升级 | 见 [codegen.md](protocol/codegen.md) |
| 协议 fixture 更新 | 每次协议变更 | 从真 Host 重新录制 |
| 鸿蒙插件可用性核查 | 引入新插件时 | 带原生代码的插件必须逐个验证 |
| 三端回归 | 每个里程碑 | 鸿蒙侧尤其要真机验证 |

---

## 排期风险提示

M0-b 的出口标准里有一条容易被低估：**"收到 assistant-stream 的 chunk 帧"**。

这要求 Host 侧真的在跑一个 agent。如果 M0 阶段 Host 还没配好模型凭据，这条就卡住。
所以 M0 开始前应先确认 Host 本身可用（能正常对话），否则协议验证会变成空转。
