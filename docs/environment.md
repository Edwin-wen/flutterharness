# 本机工具链现状

核查时间：2026-12-01（第三次核查 · **两个 Flutter SDK 已安装、三端构建已验证**）。

## 一、Flutter SDK（已安装并验证）

| SDK | 路径 | 版本 | Dart |
|---|---|---|---|
| 官方版 | `~/ENV/flutter-sdk/flutter_official` | **3.44.9** | **3.12.2** |
| 鸿蒙适配版 | `~/ENV/flutter-sdk/flutter_ohos` | **3.44.9+ohos-1.0.0** | **3.12.2** |

**关键验证结果**：两者 Dart 版本**完全一致（3.12.2）**，`pubspec.yaml` 可用单一约束
`^3.12.2`，三端共用同一份 `lib/`。ADR-0002 的"版本对齐即可消除语言集差异"假设成立。

> 注意：Dart 是 **3.12.2**，不是文档早前写的 3.9/3.10。已修正 pubspec 约束。

### 环境脚本

`tool/env.sh` 统一管理两套 SDK 切换：

```sh
source tool/env.sh
use_official    # Android / iOS
use_ohos        # HarmonyOS
flutter_env     # 打印当前生效的工具路径与版本
```

它同时把 `ohpm`、`hvigorw`、`hdc`、`adb` 放进 PATH —— 缺这三个，鸿蒙工具链会报
"missing"，即使 DevEco 装了也没用。

### 镜像（必须）

官方 `storage.googleapis.com` 实测约 **10 MB/分钟**，Dart SDK（205 MB）下载 20 分钟后
只有 10 MB。换 `storage.flutter-io.cn` 后 **1 MB/s 以上**，同一下载 2.5 分钟完成。

`tool/env.sh` 已内置：
```sh
FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
PUB_HOSTED_URL=https://pub.flutter-io.cn
```

**副作用**：`PUB_HOSTED_URL` 会把 `app/pubspec.lock` 里每个包的 `url:` 从 `https://pub.dev`
改写成 `https://pub.flutter-io.cn`，于是每次 `flutter pub get` 之后 lockfile 都显示为已修改。

**不要提交这个改动**：锁定的版本号是一样的，变的只是下载源 URL；提交了会把这个镜像钉进
公开仓库，别人换个网络环境就得改回来。需要时直接丢弃：

```sh
git checkout -- app/pubspec.lock
```

## 二、三端构建验证结果

| 平台 | 命令 | 结果 |
|---|---|---|
| HarmonyOS | `flutter build hap --debug` | ✅ **构建成功**，产出 `entry-default-unsigned.hap`（94 MB） |
| iOS | `flutter build ios --debug --no-codesign` | ✅ `Built build/ios/iphoneos/Runner.app` |
| Android | `flutter build apk --debug` | ✅ `app-debug.apk`（140 MB） |

三端产物均已生成，且 **Android 已在模拟器上实际安装、启动、连上真 Host**。

### 鸿蒙 HAP 签名（已完成）

构建成功但没有签名，`flutter build hap` 提示：

> 请通过 DevEco Studio 打开 ohos 工程后配置调试签名
> (File → Project Structure → Signing Configs 勾选 Automatically generate signature)

**原因**：签名需要 `.p12` 的 `storePassword` / `keyPassword`，DevEco 把它们加密存在
自身配置里，命令行无法读取。

**包名（三端统一）**：`com.edwin.flutterharness`

| 平台 | 声明位置 |
|---|---|
| HarmonyOS | `app/ohos/AppScope/app.json5` 的 `bundleName` |
| Android | `app/android/app/build.gradle.kts` 的 `namespace` 与 `applicationId` |
| iOS | `app/ios/Runner.xcodeproj/project.pbxproj` 的 `PRODUCT_BUNDLE_IDENTIFIER` |

均已实测写入产物：HAP 的 `module.json` 与 APK 的 `aapt badging` 都回报
`com.edwin.flutterharness`，iOS `Runner.app/Info.plist` 的 `CFBundleIdentifier` 一致。

**签名现状**：本机 `~/.ohos/config/` 里现成的 profile 绑定的是
`com.edwin.glfwmobile`，与项目包名不符，**不能复用**。DevEco 曾据此生成过
`.sign/sign-config.json5`，但它会与新 `bundleName` 冲突：

```
00303074 Configuration Error
The bundleName in app.json5/hvigorfile.ts does not match the bundleName
in the generated SigningConfigs.
```

该过期配置已删除。**处置**：在 DevEco 里打开 `app/ohos`，File → Project Structure
→ Signing Configs → 勾选 **Automatically generate signature**，DevEco 会按
`com.edwin.flutterharness` 新建 profile（设备 UDID 已在账号下注册过）。

> `.sign/` 含 `.p12` 明文密码，已加入 `.gitignore`，**绝不可提交**。

## 三、设备（均已连通，flutter 可见）

| 设备 | 标识 | 系统 | `flutter devices` |
|---|---|---|---|
| HarmonyOS 真机 | `FMR0223C13000138`（ALN-AL00, Mate 60） | OpenHarmony 7.0.0.111 / API 26 | ✅ `ohos-arm64` |
| iOS 真机 | `framework-iPhone`（iPhone 15） | **iOS 18.3.1** | ✅ `ios` |
| Android | — | — | ⚠️ 无真机；有 AVD `Pixel_9` |

## 四、已就绪组件

| 组件 | 版本 |
|---|---|
| DevEco Studio | 26.0.1（SDK **API 26** / 26.0.1.120，**Beta1**） |
| hdc | 3.2.0f |
| ohpm | 26.0.1.220 |
| hvigor / DevEco node | v24.14.1 |
| Xcode | 26.6 (17F113) |
| CocoaPods | 1.16.2 |
| Android SDK | platforms 30–37、build-tools 30–36、NDK 21/27 |
| cmdline-tools | ✅ 本次补装（13114758），licenses 已接受 |
| NDK 28.2 | ✅ Flutter 3.44.9 要求，Gradle 首次构建时自动安装 |
| JDK | 17.0.14 |
| 鸿蒙签名证书 | `~/.ohos/config/` 7 套，其中 1 套匹配本机 |

## 五、装到真机：两个一次性人工步骤

三端**构建**全部通过，但要把包装上真机，各有一道需要人工授权的门，都无法用脚本绕过：

| 平台 | 阻塞 | 需要你做什么 | 耗时 |
|---|---|---|---|
| HarmonyOS | `.p12` 的 `storePassword`/`keyPassword` 被 DevEco 加密保存 | DevEco 打开 `app/ohos` → File → Project Structure → Signing Configs → 勾选 **Automatically generate signature** | 1 分钟 |
| iOS | Apple ID `591120836@qq.com` 登录凭据被拒 | Xcode → Settings → Accounts → 重新登录该 Apple ID | 2 分钟 |

两条都只需做一次；之后命令行 `flutter run -d <device>` 即可直接安装。

### iOS 的具体报错

```
error: The operation couldn't be completed. Unable to log in with account
'591120836@qq.com'. The login details for account were rejected.
error: No profiles for 'com.deepseek.harnessMobile' were found
```

本机 `~/Library/MobileDevice/Provisioning Profiles/` 为**空**，说明从未成功拉取过 profile。
Xcode 里已配好 `DEVELOPMENT_TEAM = K8SZVR7T4B`（Personal Team）与自动签名，
只等账号重新登录后由 Xcode 自动创建。

## 六、剩余问题（按优先级）

### 1. 鸿蒙 HAP 签名 —— 需人工点一次
见上文。不影响代码开发，只影响"装到鸿蒙真机"。

### 2. Android 无真机
AVD `Pixel_9`（android-36）可用，模拟器足够满足 M0。

### 3. DevEco SDK 是 Beta1
`releaseType: Beta1`。API 26 达标、设备侧也是 API 26，但 CPF-Flutter 官方矩阵写的是
DevEco **26.0.0 Release**。当前 26.0.1 Beta1 属未验证组合，**但 HAP 构建已实测通过**，
说明这个差异不构成阻塞。

### 4. Flutter 的 channel 警告
`Currently on an unknown channel` / `Upstream repository unknown source`。原因是
`git clone` 而非官方安装器。**无害**，可通过设置 `FLUTTER_GIT_URL` 消除。

### 5. iOS 有一张已吊销证书
```
"Apple Development: LIANG YAOWEN (4858S8438J)"  (CSSMERR_TP_CERT_REVOKED)
```
但 `flutter create` 已自动选中有效的 `3KKK3QFBV8` 并成功构建，**不阻塞**。
建议仍在 Xcode 里删掉吊销那张，避免偶发选错。

## 七、Host 侧待办（M0-b 需要）

手机要连 Host，三件事未做：

1. **Host 当前只监听 `127.0.0.1:58933`**，手机访问不到。需非回环启动：
   ```sh
   source tool/env.sh
   dsh --profile web --no-open --host <局域网IP> --port 3080 \
       --trusted-host <局域网IP>:3080
   ```
   本机 en0 当前 `10.13.146.32`。

2. `--host` **不接受通配地址**（`0.0.0.0` 会被拒），必须写具体 IP。

3. 必须加 `--trusted-host`，否则手机以 403 失败。

## 七点四、`[!] No Hmos SDK found`：变量优先级与 SDK 种类

**症状**：

```
[!] No Hmos SDK found. Try setting the HOS_SDK_HOME environment variable.
```

甚至 `echo $HOS_SDK_HOME` 明明有值，指着 `/Users/edwin/ENV/OpenHarmonySdk/26.0.0`。

**原因有三层，缺一不可**：

1. **变量用错**。`flutter_ohos` 按这个顺序找 SDK：

   | 顺序 | 变量 | 期望的 SDK |
   |---|---|---|
   | 1 | `OHOS_HOME` | OpenHarmony |
   | 2 | `OHOS_SDK_HOME` | OpenHarmony |
   | 3 | `DEVECO_SDK_HOME` | HarmonyOS（DevEco 自带） |
   | 4 | `HOS_SDK_HOME` | HarmonyOS（手工安装） |

   先命中先生效。手工设的 `HOS_SDK_HOME` 排在最后，但又**早于**兜底逻辑，
   所以它一旦无效，整套解析直接失败，不会回退到 DevEco 的 SDK。

2. **目录布局不认**。合法性靠找 `<root>/<数字版本>/{base,openharmony}/toolchains/hdc`。
   手工解压的 SDK 通常是 `<root>/26.0.0/{ets,js,native,previewer,toolchains}`：
   版本名 `26.0.0` 因为带点不算数字，`toolchains/hdc` 又直接在它下面，**两种布局都对不上**。

3. **SDK 种类不对**（本项目最致命的一条）。`app/ohos/build-profile.json5` 里是：

   ```json5
   "compatibleSdkVersion": "5.0.5(17)",
   "targetSdkVersion": "26.0.0",
   "runtimeOS": "HarmonyOS",     // 不是 OpenHarmony
   ```

   `runtimeOS: HarmonyOS` 需要带 `hms` 的 HarmonyOS SDK。纯 OpenHarmony SDK 即使布局
   改对了也满足不了它。

**正确用法**：别手工设 `HOS_SDK_HOME` / `OHOS_SDK_HOME`，走脚本即可——它会把工具链钉到
DevEco 自带的那套 SDK，并补齐 `ohpm` / `hvigorw` / `hdc` 的 PATH：

```sh
source tool/env.sh
use_ohos
cd app && flutter build hap --debug
```

`env.sh` 现在会**忽略**外部设置的 `OHOS_HOME` / `OHOS_SDK_HOME` / `HOS_SDK_HOME` 并打印一行
note（它们会抢先命中，从而把本来能用的工具链搞坏）。确实要用自己的 SDK 时：

```sh
export FLUTTER_HARNESS_KEEP_SDK_ENV=1
```

`use_ohos` 还会先检查四样东西（`DEVECO_SDK_HOME` 目录、`hdc`、`ohpm`、`hvigorw`），
缺哪个就点名报哪个，而不是让你去猜那句 "No Hmos SDK found"。

> 另一个容易混淆的报错：只设 `DEVECO_SDK_HOME` 但没把 DevEco 的工具目录加进 PATH 时，
> SDK 能被找到，接着会崩在 `Failed to find "hvigorw" in the search path`。这也是走
> `env.sh` 就不用管的事。

## 七点五、两套 SDK 的踩坑：DevEco 报 `Cannot read properties of undefined (reading 'filter')`

**症状**：`flutter build hap` 正常，但在 DevEco Studio 里构建（或执行它那条
`hvigorw.js --mode module ... assembleHap`）失败：

```
> hvigor ERROR: 00305010 Syntax Error
Error Message: TypeError Cannot read properties of undefined (reading 'filter')
```

**根因**（已定位到具体代码）：

`flutter pub get` 会生成 `app/.flutter-plugins-dependencies`。用**官方 SDK** 跑时，它不知道
ohos 平台，写出的文件里**没有 `plugins.ohos`** 键。而 OHOS 侧的插件
（`flutter_tools/hvigor/src/plugin/flutter-hvigor-plugin.ts` 的 `findFlutterPlugins`）
是这样读的：

```ts
const ohosPlugins = JSON.parse(fileContent).plugins.ohos
const filteredPlugins = ohosPlugins.filter(plugin => plugin.native_build !== false)
```

对 `undefined` 直接 `.filter` → 崩。

**所以它只在"先构建 iOS/Android，再打开 DevEco"时出现** —— 也就是两套流水线的日常用法。

**处置（两层）**：

1. `app/ohos/hvigorconfig.ts` 在调用 `injectNativeModules` 之前**自愈**：发现缺 `ohos` 键就补
   一个空数组并打印警告。这条路保证 DevEco 永远能构建，且已实测"iOS 构建后立刻 DevEco 构建"
   能通过。
2. `tool/prepare_ohos.sh` 做**正确**的修复：用 OHOS SDK 跑一遍 `flutter pub get`，让插件列表
   真实生成。切换流水线后建议跑一次。

> 自愈补的是空列表。如果将来引入**带 ohos 实现的插件**，务必用 `prepare_ohos.sh` 或
> `flutter build hap`（它会先跑 OHOS 的 pub get），否则插件不会被接进 hvigor。

## 七点六、`flutter pub get` 在 OHOS 下返回 1（工具自身缺陷）

用 OHOS SDK 跑 `flutter pub get` 时会看到：

```
Got dependencies!
[!] No Hmos SDK found. Try setting the HOS_SDK_HOME environment variable.
```

退出码 **1**，但**依赖和 `.flutter-plugins-dependencies` 都已经写好了**（包含 `ohos` 键）。
实测确认过：先删掉 `ohos` 键，跑一次 `pub get`，键被正确写回，退出码仍是 1。

原因在 OHOS fork 的收尾自检：`pub get` 完成后它会调 `updateLocalProperties(requireHarmonySdk: true)`，
那个检查拿的是 `context.get<HmosSdk>()`，和构建时用的解析路径不是同一条，于是即便构建
（`flutter build hap`）能正常找到 SDK，这里仍然判空并抛错。SDK 是钉死的外部依赖，改不了。

**处置**：不要让 `set -e` 直接吃这个退出码。`tool/prepare_ohos.sh` 现在**先删掉旧文件**，
再把 `pub get` 的退出码降级为提示，最后**按结果判定**——文件存在且含 `ohos` 键才算成功。
这样既不会被假失败打断，也不会掩盖真的失败（真失败时文件根本写不出来）。

## 八、Host 侧已完成的配置（2026-12-01）

为了让手机能连上，Host 侧做了两处调整，均已生效：

1. **模型路由**：`~/.dsh/profiles/web/cordis.patch.yml` 原本是空数组，web profile
   因此没有任何可用模型。已从 desktop profile 复制 `agent-default-model` 与
   `llm-pi-ai` 两段（provider `wpsai`），使 web profile 能真正跑 agent。

   > 这是 Host 侧配置，不属于 App 代码。换机器部署时同样需要。

2. **启动参数**：
   ```sh
   dsh --profile web --no-open \
       --host 10.13.146.32 --port 3080 \
       --trusted-host 10.13.146.32:3080
   ```
   详见 [../tool/setup_host.md](../tool/setup_host.md)。

## 九、M0 验证清单

- [x] DevEco Studio ≥ 26.0.0（26.0.1）
- [x] HarmonyOS SDK API 26
- [x] 鸿蒙真机连接
- [x] iOS 真机连接
- [x] CocoaPods / Xcode / JDK
- [x] 鸿蒙签名证书（已确认 UDID 匹配）
- [x] **官方 Flutter 3.44.9**
- [x] **CPF-Flutter 3.44.9+ohos-1.0.0**
- [x] `flutter doctor` 除 channel 警告外全绿
- [x] `flutter create --platforms ohos` 生成 `ohos/`
- [x] **鸿蒙 HAP 构建成功**（待签名）
- [x] **iOS 构建成功**
- [x] Android APK 构建
- [x] 鸿蒙真机安装运行（DevEco 自动签名已按新包名重签，`hdc install` 成功）
- [x] iOS 真机安装运行（`devicectl install` + `launch` 成功）
- [x] Android 模拟器运行（已安装、启动、连上真 Host）
- [x] 纯 Dart CLI 打通 Host（`tool/probe`，已对真 Host 实测）
- [x] Android 模拟器内 App 连真 Host 成功（`session/list` + `session/follow`）
