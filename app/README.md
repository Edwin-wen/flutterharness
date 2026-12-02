# app

English | [中文](README.zh.md)

The Flutter application: one project for Android, iOS and HarmonyOS.

It holds no protocol knowledge. Everything about talking to a Host lives in
[`packages/dsh_client`](../packages/dsh_client/), and the direct-endpoint client
in [`packages/direct_llm`](../packages/direct_llm/); this directory is UI,
state, and platform seams.

## Run

```sh
cd ..
source tool/env.sh        # picks a Flutter SDK and sets the mirrors
cd app

flutter run               # Android / iOS (use_official)
flutter run -d <ohos-id>  # HarmonyOS (use_ohos first)
```

## Layout

```
lib/src/app.dart          AppScope + root: chooses the mode (Host / direct / picker)
lib/src/pages/            Screens
lib/src/state/            AppState (Host), DirectChatState, conversation store
lib/src/platform/         Credential store, local files, image picking
lib/src/widgets/          Markdown, tool cards, interaction cards
test/                     Widget and unit tests; no device required
```

Start with [`docs/`](../docs/README.md) at the repository root rather than here.
