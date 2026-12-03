# Flutter Harness Mobile

[English](README.md) | 中文

[![CI](https://github.com/Edwin-wen/flutterharness/actions/workflows/ci.yml/badge.svg)](https://github.com/Edwin-wen/flutterharness/actions/workflows/ci.yml)

面向 Android、iOS、鸿蒙的 [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness)
手机客户端，另外提供一个不需要 Host 的直连模型模式。

设计与协议笔记都在 [docs/](docs/README.md)，建议先看那里。

## 这是什么

**手机不跑 agent**。Harness 是 Node/Cordis 运行时——iOS 禁止 `fork`/`exec`，鸿蒙没有
Node——所以 App 是个客户端。原因见
[ADR-0001](docs/adr/0001-mobile-client-architecture.md)。

连接模型有两种方式，**两者能力并不等价**：

| 模式 | 你能得到什么 |
|---|---|
| **连接 Harness Host** | 完整 agent：工具执行、沙箱审批、会话日志（续跑/分叉/回滚）、子 agent、后台任务、终端 |
| **直连模型端点** | 只有对话。没有工具、没有沙箱、没有会话日志、没有工作区文件访问 |

逐项差距记在 [docs/direct-mode.md](docs/direct-mode.md)，配置页据此如实告知用户，而不是让人
以为两种模式等价。

## 目录结构

```
app/                     Flutter 应用，三端共用一个工程
packages/dsh_client/     Harness 协议层，纯 Dart，无需设备即可测
packages/direct_llm/     OpenAI 兼容的对话客户端，纯 Dart
tool/gen_api/            Typert 描述 -> Dart API 生成器
tool/probe/              CLI 探针（协议、审批、图片、直连）
tool/env.sh              两套 Flutter SDK 的切换
tool/prepare_ohos.sh     DevEco 构建前重新生成鸿蒙插件集
tool/regenerate.sh       按已安装的 Host 重建 packages/dsh_client
tool/setup_host.md       怎么起一个手机能连到的 Host
docs/                    架构、协议、环境、路线图
```

## 快速开始

```sh
source tool/env.sh

# Android / iOS
use_official
cd app && flutter run

# 鸿蒙（不要手工设 HOS_SDK_HOME，见 docs/environment.md）
use_ohos
cd app && flutter run -d <ohos-device-id>

# 构建过 iOS/Android 之后要在 DevEco Studio 里构建？先跑这个，
# 否则 hvigor 会报 "Cannot read properties of undefined"。
./tool/prepare_ohos.sh
```

VS Code 里按 `Cmd+Shift+B` 就是上面这些命令，已配成任务
（[`.vscode/tasks.json`](.vscode/tasks.json)）。每个任务自己选 SDK，不用记当前终端是哪种。

需要两套 SDK，且锁定同一个上游版本（`3.44.9`）。`+ohos` 后缀是 SemVer 的构建元数据，
不是版本号提升，所以两边都是 Dart 3.12.2，共用一份 `lib/`。理由见
[ADR-0002](docs/adr/0002-flutter-version-strategy.md)；两套 SDK 造成的那个坑写在
[docs/environment.md](docs/environment.md)。

## 用真实 Host 验证

```sh
# 1. 起一个手机能连到的 Host（见 tool/setup_host.md）
dsh --profile web --no-open --host <局域网IP> --port 3080 --trusted-host <局域网IP>:3080

# 2. 不碰 UI，先把协议跑通
dart run tool/probe/bin/probe.dart --url "<dsh 打印的 web 地址>" --watch
```

**先在 CLI 里验证协议是刻意的**：这一步失败时，原因一定是协议，不可能推到 UI 层。

## 直连模型端点

在 App 里填 URL、API key、模型即可，不需要 Host。模型列表、推理强度档位、是否支持图片，
都从端点**读回来**而不是猜——所以 key 错或模型不支持，会在配置阶段就报，而不是聊到一半才失败。

```sh
# 同一个客户端，直接在 CLI 里打真实服务商：
DEEPSEEK_KEY=sk-… dart run tool/probe/bin/direct_probe.dart
```

## 重新生成 API

Host 升级之后：

```sh
./tool/regenerate.sh
```

生成物**故意入库**：契约变更时，diff 本身就是评审材料。

## 测试

```sh
cd packages/dsh_client && dart test    # 54 个
cd packages/direct_llm  && dart test    #  9 个
cd tool/gen_api         && dart test    #  6 个
cd app                  && flutter test # 76 个
```

`packages/dsh_client/test/fixtures/` 下的样本是从真实 Host 录下来并脱敏的，编码的是 Host
**实际发过什么**。所以 Host 一升级，它们会在 CI 里先坏，而不是坏在手机上。
