# 协议样本（fixtures）

[English](README.md) | 中文

从**真实 Host** 录制、由测试回放。一份样本只对它录制时那个 Host 版本有效，所以 Host 升级后
要重新录。

## 录制

```sh
source tool/env.sh
dart run tool/probe/bin/probe.dart --url "<dsh 打印的 web 地址>" --record test/fixtures/
```

探针对每一次交互写一个 JSON 文件：

| 文件 | 来源 |
|---|---|
| `session_list.json` | `POST /api/session/list` 返回的 result 值 |
| `session_follow_snapshot.json` | `session/follow` 的第一个 `snapshot` 帧 |
| `session_follow_event.json` | 第一个持久化的 `event` 帧 |
| `session_follow_chunk.json` | 第一个 `assistant-stream` 的 `chunk` 帧 |
| `events_ready.json` | `$events` 上的第一个 `ready` 帧 |

**脱敏**：录制器会抹掉 session id、cwd 路径和消息正文，只保留结构与字段类型。因此回放检验的
是**解析**能力，不是内容本身。
