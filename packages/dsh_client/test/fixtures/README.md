# Protocol fixtures

English | [中文](README.zh.md)

Captured from a live Host, replayed by tests. A fixture is only valid for the
Host version it came from; re-record after upgrading.

## Recording

```sh
source tool/env.sh
dart run tool/probe/bin/probe.dart --url "<dsh web: URL>" --record test/fixtures/
```

The probe writes one JSON file per exchange:

| File | Source |
|---|---|
| `session_list.json` | `POST /api/session/list` result value |
| `session_follow_snapshot.json` | first `snapshot` frame of `session/follow` |
| `session_follow_event.json` | first durable `event` frame |
| `session_follow_chunk.json` | first `assistant-stream` `chunk` frame |
| `events_ready.json` | first `ready` frame on `$events` |

Redaction: the recorder strips session ids, cwd paths and message text, keeping
structure and field types. Replay therefore exercises parsing, not content.
