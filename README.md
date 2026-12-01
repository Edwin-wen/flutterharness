# Flutter Harness Mobile

A DeepSeek Harness client for Android, iOS and HarmonyOS. Design and protocol
notes live in [docs/](docs/README.md); read that first.

## What this is

The phone does **not** run the agent. Harness is a Node/Cordis runtime — iOS
forbids `fork`/`exec` and HarmonyOS has no Node — so the app is a client of a
Host that runs on a development machine or server. See
[ADR-0001](docs/adr/0001-mobile-client-architecture.md).

## Layout

```
app/                     Flutter app, one project for all three platforms
packages/dsh_client/     Protocol layer, pure Dart, testable without a device
tool/gen_api/            Typert descriptors -> Dart API generator
tool/probe/              CLI probes that verify the wire without any UI
tool/env.sh              Switches between the two Flutter SDKs
tool/setup_host.md       How to start a Host a phone can reach
docs/                    Architecture, protocol, environment, roadmap
```

## Quick start

```sh
source tool/env.sh

# Android / iOS
use_official
cd app && flutter run

# HarmonyOS
use_ohos
cd app && flutter run -d <ohos-device-id>

# Building in DevEco Studio after an iOS/Android build? Regenerate first:
./tool/prepare_ohos.sh
```

Two SDKs are required and pinned to the same upstream version (`3.44.9`); the
`+ohos` suffix is SemVer build metadata, not a version bump, so both carry Dart
3.12.2 and share one `lib/`. Rationale in
[ADR-0002](docs/adr/0002-flutter-version-strategy.md).

## Verifying against a real Host

```sh
# 1. start a phone-reachable Host (see tool/setup_host.md)
dsh --profile web --no-open --host <LAN-IP> --port 3080 --trusted-host <LAN-IP>:3080

# 2. prove the wire without any UI
dart run tool/probe/bin/probe.dart --url "<dsh web: URL>" --watch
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
cd packages/dsh_client && dart test   # 29 tests
cd tool/gen_api        && dart test   #   6 tests
cd app                 && flutter test
```

The fixtures under `packages/dsh_client/test/fixtures/` were recorded from a live
Host and redacted; they encode what the Host *actually* sent, so a Host upgrade
breaks them in CI rather than on a phone.
