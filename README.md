# Flutter Harness Mobile

English | [中文](README.zh.md)

[![CI](https://github.com/Edwin-wen/flutterharness/actions/workflows/ci.yml/badge.svg)](https://github.com/Edwin-wen/flutterharness/actions/workflows/ci.yml)

A mobile client for [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness)
on Android, iOS and HarmonyOS, plus a direct-endpoint chat mode that needs no Host.

Design and protocol notes live in [docs/](docs/README.md); read that first.

## What this is

The phone does **not** run the agent. Harness is a Node/Cordis runtime — iOS forbids
`fork`/`exec` and HarmonyOS has no Node — so the app is a client. Rationale in
[ADR-0001](docs/adr/0001-mobile-client-architecture.md).

There are two ways to talk to a model, and they are not equivalent:

| Mode | What you get |
|---|---|
| **Harness Host** | Full agent: tool execution, sandbox approvals, session log (resume/fork/rewind), subagents, jobs, terminal |
| **Direct endpoint** | Chat only. No tools, no sandbox, no session log, no workspace access |

The gap is recorded per capability in [docs/direct-mode.md](docs/direct-mode.md), so
the setup screen can state it instead of implying parity.

## Layout

```
app/                     Flutter app, one project for all three platforms
packages/dsh_client/     Harness protocol layer, pure Dart, testable without a device
packages/direct_llm/     OpenAI-compatible chat client, pure Dart
tool/gen_api/            Typert descriptors -> Dart API generator
tool/probe/              CLI probes (wire, approvals, images, direct endpoint)
tool/env.sh              Switches between the two Flutter SDKs
tool/prepare_ohos.sh     Regenerates the OHOS plugin set before a DevEco build
tool/regenerate.sh       Rebuilds packages/dsh_client from an installed Host
tool/setup_host.md       How to start a Host a phone can reach
docs/                    Architecture, protocol, environment, roadmap
```

## Quick start

```sh
source tool/env.sh

# Android / iOS
use_official
cd app && flutter run

# HarmonyOS (do not set HOS_SDK_HOME by hand; see docs/environment.md)
use_ohos
cd app && flutter run -d <ohos-device-id>

# Building in DevEco Studio after an iOS/Android build? Regenerate first,
# or hvigor will fail with "Cannot read properties of undefined".
./tool/prepare_ohos.sh
```

In VS Code, `Cmd+Shift+B` runs the same commands as tasks
([`.vscode/tasks.json`](.vscode/tasks.json)); each one picks its own SDK, so you
do not have to remember which shell is active.

Two SDKs are required and pinned to the same upstream version (`3.44.9`). The `+ohos`
suffix is SemVer build metadata, not a version bump, so both carry Dart 3.12.2 and
share one `lib/`. Rationale in [ADR-0002](docs/adr/0002-flutter-version-strategy.md);
the one sharp edge they create is written up in
[docs/environment.md](docs/environment.md).

## Verifying against a real Host

```sh
# 1. start a phone-reachable Host (see tool/setup_host.md)
dsh --profile web --no-open --host <LAN-IP> --port 3080 --trusted-host <LAN-IP>:3080

# 2. prove the wire without any UI
dart run tool/probe/bin/probe.dart --url "<dsh web: URL>" --watch
```

Proving the protocol from a CLI first is deliberate: when something fails there, the
cause is the protocol, never the UI layer.

## Direct endpoint

Configure a URL, an API key and a model in the app; no Host required. The model list,
reasoning-effort levels and image support are read from the endpoint rather than
guessed, so a wrong key or an unsupported model fails at setup instead of mid-chat.

```sh
# Same client, against the real provider, from a CLI:
DEEPSEEK_KEY=sk-… dart run tool/probe/bin/direct_probe.dart
```

## Regenerating the API

After a Host upgrade:

```sh
./tool/regenerate.sh
```

Generated output is committed on purpose: the diff is the review artefact for a
contract change.

## Tests

```sh
cd packages/dsh_client && dart test    # 54 tests
cd packages/direct_llm  && dart test    #  9 tests
cd tool/gen_api         && dart test    #  6 tests
cd app                  && flutter test # 76 tests
```

The fixtures under `packages/dsh_client/test/fixtures/` were recorded from a live Host
and redacted; they encode what the Host *actually* sent, so a Host upgrade breaks them
in CI rather than on a phone.
