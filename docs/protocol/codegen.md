# 代码生成：Typert 描述符 → Dart API

## 1. 为什么必须生成，而不是手写

Host 有 **224 个 Remote 端点**（本机 39 个包实测，判定条件为同时具备 `service:` 与
`invocation:`）。手写 Dart 客户端意味着：

- 每次 Host 升级（`0.2.x` 阶段很频繁）都要人工比对契约变化；
- 字段名拼写错误在运行时才暴露；
- 无人愿意维护，最终变成"只实现了当初用到的那 20 个方法"。

而 Typert 描述符里**已经带着机器可读的严格 JSON Schema**，这是现成的生成输入。

## 2. 输入：描述符里有什么

以 `session/fork` 为例（`@deepseek-ai/dsh-api-session-controller/lib/typert.host.js`）：

```js
'session/fork': {
  service: 'sessionController',
  description: '...',
  invocation: { kind: 'direct' },
  parameters: [{
    name: 'request',
    source: 'json',
    strictCodec: {
      mode: 'strict',
      typeSymbol: '@deepseek-ai/dsh-api-session-controller/types#SessionForkRequest',
      jsonSchema: { type:'object', properties:{ sessionId:{type:'string'}, atSeq:{type:'number',...} },
                    required:['sessionId'], additionalProperties:false },
    },
  }],
  result: {
    mode: 'strict',
    typeSymbol: '...#SessionForkValue',
    jsonSchema: { type:'object', properties:{ sessionId:{type:'string'} }, required:['sessionId'] },
  },
  sourceLocation: { file:'packages/api/session-controller/src/index.ts', line:449, column:9 },
}
```

可提取的信息：

| 字段 | 用途 |
|---|---|
| `namespace/method` | Dart 方法名 |
| `description` | Dart doc comment |
| `mode: 'stream'` | 是否生成 `Stream<T>` 而非 `Future<T>` |
| `parameters[].strictCodec.jsonSchema` | 请求模型 |
| `result.jsonSchema` | 响应模型 |
| `typeSymbol` | 稳定的类型标识，用于去重与命名 |
| `sourceLocation` | 生成文件里回链到 Host 源码，便于排查 |

注意**优先用 `strictCodec.jsonSchema` 而非 `codec.jsonSchema`**：前者是
`additionalProperties: false` 的严格版，与线上实际校验一致。

## 3. 覆盖率与缺口（已实测）

对本机 39 个包、224 个真实端点统计（`dart run tool/gen_api/bin/gen_api.dart --install-dir <dir>` 可复现）：

- 有可用 `jsonSchema` 的端点：**210**
- 只能退化为弱类型的端点：**14**

> 早前记录的"776 / 70"是把转发事件条目也算进去了，属统计口径错误，已更正。

`jsonSchemaError` 表示该处 schema **无法自动表达**，典型原因是：

```js
jsonSchemaError: 'typert tool schema: selected dictionaries require string keys and unconstrained JSON values'
jsonSchemaError: 'typert tool schema: unsupported void value'
```

受影响的方法包括 `session/list`（返回 `SessionListValue` 含投影字典）、
`session/initializeDefaultModel`（返回 void）等。

### 应对

生成器必须把"schema 缺失"当作**一等情况**处理，而不是报错退出：

1. 有 `jsonSchema` → 直接生成 `json_serializable` 模型。
2. 仅有 `jsonSchemaError` → 生成一个**弱类型存根**：方法签名用 `Map<String, dynamic>`，
   并在 doc comment 里附上 `jsonSchemaError` 原文与 `typeSymbol`。
3. 对高频使用的缺口方法（`session/list` 就是典型），**手工补一个强类型模型**，
   放在 `lib/src/models/manual/` 下，并在生成器里登记覆盖规则。

这样生成的 API 层永远是**完整可调用**的，只是部分方法类型精度较低，不会阻塞开发。

## 4. 生成器设计

```
tool/gen_api/
  main.dart          入口：读 DSH 安装目录 → 输出 Dart
  reader.dart        定位并解析各包 lib/typert.host.js
  model.dart         JSON Schema → Dart 类
  emitter.dart       生成 namespace 客户端与方法签名
```

### 4.1 读取方式

`typert.host.js` 是 ES module，含 Zod 调用与一个大对象字面量。两种读取方式：

| 方式 | 说明 |
|---|---|
| **正则/轻量解析**（推荐） | 只需抽出 `jsonSchema: {...}` 与 `'ns/method': {` 结构，不必执行 JS |
| 用 Node 执行 | 需要 `zod` 依赖与完整模块解析，易受 Host 内部实现变化影响 |

推荐**轻量解析**：目标只是拿 schema，不需要运行 Host 代码。

但要注意对象字面量里嵌着 `describe('中文/英文说明')` 之类的调用，JSON 解析器不能直接吃。
建议按括号配平手写分词器，或先剥离 `\.describe\(...\)` 再解析。

### 4.2 输出结构

```
packages/dsh_client/lib/src/generated/
  namespaces/
    session.g.dart          // class SessionApi { Future<...> list(...); Stream<...> follow(...); }
    approval.g.dart
    ...
  models/
    session_fork_request.g.dart
    session_fork_value.g.dart
    ...
  manifest.dart             // 生成时记录的 Host 版本、包版本、端点总数
```

`manifest.dart` 很重要：App 启动时把它与 Host `/api` 回报的事实比对，
版本不匹配时在设置页给出明确警告，而不是让用户面对诡异的解析失败。

### 4.3 流式方法

`mode: 'stream'` 的方法生成：

```dart
Stream<SessionFollowFrame> follow(SessionFollowRequest request, {CancelToken? cancel});
```

内部对应 mux 的 `open` / `cancel` 帧。`Frame` 类型是 union，Dart 侧用 sealed class +
手写 `fromJson` 分派（`json_serializable` 对 union 支持不好，这里手工更可靠）。

### 4.4 对外签名风格

```dart
// 生成的薄层
abstract class GeneratedSessionApi {
  Future<SessionListValue> list(SessionListRequest request);
  Future<SessionCreateValue> create(SessionCreateRequest request);
  Stream<SessionFollowFrame> follow(SessionFollowRequest request);
}

// 手写的 facade，只包高频路径
class SessionRepository {
  SessionRepository(this._api);
  final GeneratedSessionApi _api;

  Future<List<SessionSummary>> listVisible() async =>
      (await _api.list(const SessionListRequest())).items;

  Stream<SessionFollowFrame> follow(String sessionId) =>
      _api.follow(SessionFollowRequest(address: SessionAddress.session(sessionId), assistantStream: true));
}
```

生成层保持**一对一映射**，不做任何便利包装 —— 这样重新生成时 diff 干净，
人工改动永远不会被覆盖。便利方法全部放在手写 facade 里。

### 4.5 生成器已实现的判定规则（实测）

解析 `typert.host.js` 时，一个键 `'ns/method': {` **不足以**判定为端点 —— 转发事件条目的
键形态完全相同（`'turn/start'`、`'user/message'`）。实测 92 个这样的键里只有 27 个是真端点。

判定条件（缺一即跳过）：

1. 正文含 **`service:` 且值为带引号的字符串**；
2. 正文含 **`invocation:`**。

用 Python 独立实现同一规则复核，结果一致：**39 个包、224 个端点**。

另外两个已修的解析缺陷，均已有回归测试守着：

- 方法名可含**连字符**（`session/load-older`），键字符集必须是 `[\w$.-]` 而非 `\w`，
  否则整个端点被静默丢弃。
- schema 字面量里嵌着 `.describe('...')`，必须先剥离再交给 JSON 解析器。

## 5. 生成物必须纳入版本控制

生成代码要**提交进仓库**，理由：

- CI 与代码评审能看到契约变化（这是升级时唯一的真实 diff）。
- 开发者不需要先装 Host 才能编译。
- 回归时能直接看出"是生成物变了还是手写代码变了"。

配套：CI 里跑一次 `dart run tool/gen_api` 并 `git diff --exit-code`，
确保生成物与当前 Host 版本同步。

## 6. 契约漂移的检测

三层防线：

| 层 | 手段 | 发现时机 |
|---|---|---|
| 编译期 | 生成物入仓 + CI diff 检查 | 提交时 |
| 运行期 | `manifest.dart` 与 Host 回报版本比对 | App 启动 / 连接建立 |
| 请求期 | Host 的 `gateway/arguments-invalid` 错误码 | 首次调用 |

三层都不能省。仅靠运行期意味着用户先遇到故障；仅靠编译期意味着无法覆盖
"用户连的是另一台 Host"这种场景。
