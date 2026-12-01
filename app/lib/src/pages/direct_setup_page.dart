import 'package:direct_llm/direct_llm.dart';
import 'package:flutter/material.dart';

import '../platform/repositories.dart';
import '../state/direct_chat_state.dart';
import 'direct_chat_page.dart';

/// Configure a model endpoint directly, with no Harness Host.
///
/// Two deliberate choices:
///
///  * The model list is fetched from the endpoint rather than typed, so a typo
///    surfaces here instead of as a failed first message.
///  * The screen says plainly what this mode cannot do. A user coming from the
///    Harness mode will otherwise assume tools still run.
class DirectSetupPage extends StatefulWidget {
  const DirectSetupPage({super.key, this.initial, this.configs, this.onReady});

  /// Pre-fill for editing an existing configuration.
  final DirectConfig? initial;
  final DirectConfigRepository? configs;

  /// Called with the saved configuration.
  ///
  /// The root owns which mode is showing, so it decides what happens next; a
  /// page that pushed its own chat would leave the root out of sync after a
  /// "forget endpoint".
  final void Function(DirectConfig config)? onReady;

  @override
  State<DirectSetupPage> createState() => _DirectSetupPageState();
}

class _DirectSetupPageState extends State<DirectSetupPage> {
  late final TextEditingController _baseUrl =
      TextEditingController(text: widget.initial?.baseUrl ?? 'https://api.deepseek.com');
  late final TextEditingController _apiKey =
      TextEditingController(text: widget.initial?.apiKey ?? '');
  late final TextEditingController _systemPrompt =
      TextEditingController(text: widget.initial?.systemPrompt ?? '');

  List<ModelInfo> _models = const <ModelInfo>[];
  String? _model;
  String? _effort;
  bool _loading = false;
  String? _error;
  bool _obscureKey = true;

  @override
  void initState() {
    super.initState();
    _model = widget.initial?.model;
    _effort = widget.initial?.reasoningEffort;
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _systemPrompt.dispose();
    super.dispose();
  }

  DirectConfig _currentConfig() => DirectConfig(
        baseUrl: _baseUrl.text.trim(),
        apiKey: _apiKey.text.trim(),
        model: _model ?? '',
        reasoningEffort: _effort,
        systemPrompt: _systemPrompt.text.trim().isEmpty ? null : _systemPrompt.text.trim(),
      );

  Future<void> _fetchModels() async {
    if (_baseUrl.text.trim().isEmpty || _apiKey.text.trim().isEmpty) {
      setState(() => _error = '请先填写 URL 和 API key。');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final client = DirectLlmClient(config: _currentConfig());
    try {
      final models = await client.listModels();
      if (!mounted) return;
      setState(() {
        _models = models;
        // Keep a previously chosen model when the endpoint still offers it.
        final stillValid = models.any((model) => model.id == _model);
        _model = stillValid ? _model : (models.isEmpty ? null : models.first.id);
        _effort = _validEffort(_models, _model, _effort);
      });
    } on DirectLlmException catch (error) {
      if (mounted) setState(() => _error = describeDirectFailure(error));
    } finally {
      client.close();
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Keep the chosen effort only when the selected model advertises it.
  String? _validEffort(List<ModelInfo> models, String? model, String? effort) {
    final selected = models.where((item) => item.id == model).firstOrNull;
    if (selected == null || selected.effortLevels.isEmpty) return null;
    if (effort != null && selected.effortLevels.contains(effort)) return effort;
    return null;
  }

  Future<void> _start() async {
    final model = _model;
    if (model == null || model.isEmpty) {
      setState(() => _error = '请先获取并选择一个模型。');
      return;
    }
    final config = _currentConfig();
    // Saving here is what makes the mode stick across launches.
    await (widget.configs ?? DirectConfigRepository()).save(config);
    if (!mounted) return;
    final onReady = widget.onReady;
    if (onReady != null) {
      onReady(config);
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => DirectChatPage(config: config, configs: widget.configs),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedModel =
        _models.where((model) => model.id == _model).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('直连模型')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _LimitsCard(),
            const SizedBox(height: 16),
            TextField(
              controller: _baseUrl,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: const InputDecoration(
                labelText: 'API 地址',
                hintText: 'https://api.deepseek.com',
                helperText: '任何 OpenAI 兼容端点都可以',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _apiKey,
              autocorrect: false,
              enableSuggestions: false,
              obscureText: _obscureKey,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: InputDecoration(
                labelText: 'API key',
                hintText: 'sk-…',
                helperText: '保存在系统安全存储，不会上传到别处',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _obscureKey ? '显示' : '隐藏',
                  icon: Icon(_obscureKey ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _loading ? null : _fetchModels,
              icon: _loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_download_outlined),
              label: Text(_models.isEmpty ? '获取模型列表' : '重新获取'),
            ),
            if (_models.isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _model,
                decoration: const InputDecoration(
                  labelText: '模型',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final model in _models)
                    DropdownMenuItem(
                      value: model.id,
                      child: Text(
                        model.displayName == null
                            ? model.id
                            : '${model.id}  ·  ${model.displayName}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() {
                  _model = value;
                  _effort = _validEffort(_models, value, _effort);
                }),
              ),
              if (selectedModel?.supportsImages ?? false)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '该模型支持图片输入',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (selectedModel != null && selectedModel.effortLevels.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _effort,
                  decoration: const InputDecoration(
                    labelText: '推理强度（可选）',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('默认')),
                    for (final level in selectedModel.effortLevels)
                      DropdownMenuItem(value: level, child: Text(level)),
                  ],
                  onChanged: (value) => setState(() => _effort = value),
                ),
              ],
            ],
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('系统提示词', style: theme.textTheme.bodyMedium),
              subtitle: Text(
                '直连模式没有 Harness 的提示词组装，这里是唯一能设定人格的地方',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              children: [
                TextField(
                  controller: _systemPrompt,
                  minLines: 3,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'You are a terse assistant.',
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _models.isEmpty ? null : _start,
            icon: const Icon(Icons.chat_outlined),
            label: Text(_models.isEmpty ? '先获取模型列表' : '开始对话'),
          ),
        ),
      ),
    );
  }
}

/// States what this mode does not do.
///
/// The whole value of Harness is the agent loop; a direct chat that stayed quiet
/// about that would invite the wrong expectation.
class _LimitsCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline,
                  size: 16, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                '直连模式的能力边界',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '只有对话。没有工具执行、没有沙箱与审批、没有会话日志（无法回溯/分叉/续跑）、'
            '没有子 agent 与后台任务，也没有工作区文件访问。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
