import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;

/// Renders the Markdown an agent actually emits.
///
/// Deliberately a block-level renderer rather than a full CommonMark widget set:
///
///  * The parser is `package:markdown` (pure Dart, no platform code), so all
///    three targets behave identically.
///  * Code blocks get their own scrollable, monospaced surface — the single most
///    important formatting decision for a chat with a coding agent.
///  * Long transcripts stay cheap because each block is one widget, not a rich
///    text span tree.
class MarkdownBody extends StatelessWidget {
  const MarkdownBody(this.source, {super.key, this.compact = false});

  final String source;

  /// Tighter spacing, for embedded contexts like tool output previews.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final nodes = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
    ).parse(source);

    final children = <Widget>[];
    for (final node in nodes) {
      if (node is md.Element && node.tag == 'pre') {
        children.add(_CodeBlock(_codeText(node)));
      } else if (node is md.Element && node.tag == 'blockquote') {
        children.add(_Quote(_inlineText(node)));
      } else {
        children.add(_InlineParagraph(node, compact: compact));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  String _codeText(md.Element pre) {
    final buffer = StringBuffer();
    for (final child in pre.children ?? const <md.Node>[]) {
      if (child is md.Element && child.tag == 'code') {
        for (final leaf in child.children ?? const <md.Node>[]) {
          if (leaf is md.Text) buffer.write(leaf.text);
        }
        if (buffer.isEmpty) buffer.write(child.textContent);
        break;
      }
    }
    if (buffer.isEmpty) buffer.write(pre.textContent);
    // The parser keeps the trailing newline that closes the fence.
    return buffer.toString().replaceFirst(RegExp(r'\n$'), '');
  }

  String _inlineText(md.Element element) => element.textContent;
}

/// One paragraph-ish line: headings, list items, and plain prose all render as
/// attributed text with their inline markup preserved.
class _InlineParagraph extends StatelessWidget {
  const _InlineParagraph(this.node, {required this.compact});

  final md.Node node;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final local = node;
    final element = local is md.Element ? local : null;
    final isHeading = element != null && _isHeading(element.tag);
    final isListItem = element?.tag == 'li';

    Widget child;
    if (isHeading) {
      final level = int.tryParse(element.tag.substring(1)) ?? 6;
      child = SelectableText.rich(
        _span(context, element, bold: true, size: _headingSize(level)),
      );
    } else if (isListItem && element != null) {
      child = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6, top: 2),
            child: Text('•', style: theme.textTheme.bodyMedium),
          ),
          Expanded(child: SelectableText.rich(_span(context, element))),
        ],
      );
    } else if (element?.tag == 'table') {
      // Tables are rare in agent prose; showing the text keeps them readable
      // without a layout engine's worth of code.
      child = SelectableText(
        element!.textContent,
        style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
      );
    } else {
      child = SelectableText.rich(_span(context, node));
    }

    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 4 : 8),
      child: child,
    );
  }

  double? _headingSize(int level) => switch (level) {
        1 => 22,
        2 => 19,
        3 => 17,
        _ => 15,
      };

  bool _isHeading(String tag) =>
      tag.length == 2 && tag[0] == 'h' && int.tryParse(tag[1]) != null;

  TextSpan _span(
    BuildContext context,
    md.Node node, {
    bool bold = false,
    double? size,
  }) {
    final theme = Theme.of(context);
    final base = (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      height: 1.45,
      fontSize: size ?? 14.5,
      fontWeight: bold ? FontWeight.w600 : null,
    );
    return TextSpan(style: base, children: _children(context, node, bold));
  }

  List<InlineSpan> _children(BuildContext context, md.Node node, bool bold) {
    if (node is md.Text) return [TextSpan(text: node.text)];
    if (node is! md.Element) return const <InlineSpan>[];

    switch (node.tag) {
      case 'code':
        return [
          TextSpan(
            text: node.textContent,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ),
        ];
      case 'strong':
        return [
          TextSpan(
            style: const TextStyle(fontWeight: FontWeight.w700),
            children: _flat(context, node, true),
          ),
        ];
      case 'em':
        return [
          TextSpan(
            style: const TextStyle(fontStyle: FontStyle.italic),
            children: _flat(context, node, bold),
          ),
        ];
      case 'a':
        return [
          TextSpan(
            text: node.textContent,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              decoration: TextDecoration.underline,
            ),
          ),
        ];
      case 'br':
        return const [TextSpan(text: '\n')];
      default:
        return _flat(context, node, bold);
    }
  }

  List<InlineSpan> _flat(BuildContext context, md.Element element, bool bold) {
    final out = <InlineSpan>[];
    for (final child in element.children ?? const <md.Node>[]) {
      out.addAll(_children(context, child, bold));
    }
    return out;
  }
}

/// A fenced code block: monospaced, horizontally scrollable, copyable.
class _CodeBlock extends StatelessWidget {
  const _CodeBlock(this.code);

  final String code;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 0),
              child: Row(
                children: [
                  Text(
                    'code',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  // Agents emit long lines; horizontal scroll beats wrapping,
                  // which destroys indentation.
                  _CopyButton(code: code),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: SelectableText(
                code,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CopyButton extends StatelessWidget {
  const _CopyButton({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      iconSize: 16,
      visualDensity: VisualDensity.compact,
      tooltip: '复制',
      icon: const Icon(Icons.copy_all_outlined),
      onPressed: () {
        // Clipboard is a Flutter service, not a plugin, so it works on every
        // target without an ohos implementation.
        // ignore: unawaited_futures
        Clipboard.setData(ClipboardData(text: code));
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('已复制'), duration: Duration(seconds: 1)),
        );
      },
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: theme.colorScheme.outlineVariant, width: 3),
          ),
        ),
        child: Text(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
