# app

[English](README.md) | 中文

Flutter 应用，三端（Android / iOS / 鸿蒙）共用一个工程。

**这里不装协议知识**。和 Host 通信的一切都在
[`packages/dsh_client`](../packages/dsh_client/)，直连端点的客户端在
[`packages/direct_llm`](../packages/direct_llm/)；这个目录只有 UI、状态，以及各平台的接缝。

## 运行

```sh
cd ..
source tool/env.sh        # 选一个 Flutter SDK，并设置镜像
cd app

flutter run               # Android / iOS（先 use_official）
flutter run -d <ohos-id>  # 鸿蒙（先 use_ohos）
```

## 目录

```
lib/src/app.dart          AppScope + 根节点：决定进哪种模式（Host / 直连 / 选择页）
lib/src/pages/            各个页面
lib/src/state/            AppState（Host）、DirectChatState、会话存储
lib/src/platform/         凭据存储、本地文件、图片选择
lib/src/widgets/          Markdown 渲染、工具卡片、交互卡片
test/                     Widget 与单元测试，不需要设备
```

要了解整体设计，看仓库根目录的 [`docs/`](../docs/README.md)，不用从这里开始。
