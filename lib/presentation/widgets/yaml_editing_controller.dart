import 'package:flutter/material.dart';
import 'package:flutter_highlight/themes/github.dart';
import 'package:flutter_highlight/themes/monokai-sublime.dart';
import 'package:highlight/highlight.dart' show highlight, Node;

/// Applies syntax colors without changing the editable text or selection.
class YamlEditingController extends TextEditingController {
  YamlEditingController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    // Keep Flutter's composing underline and IME behavior while composing.
    if (withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed) {
      return super.buildTextSpan(
          context: context, style: style, withComposing: withComposing);
    }
    final theme = Theme.of(context).brightness == Brightness.dark
        ? monokaiSublimeTheme
        : githubTheme;
    TextSpan convert(Node node) => TextSpan(
          text: node.value,
          style: node.className == 'attr'
              ? TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF66D9EF)
                      : const Color(0xFF005CC5))
              : theme[node.className],
          children: node.children?.map(convert).toList(),
        );
    try {
      final nodes = highlight.parse(text, language: 'yaml').nodes;
      final span =
          TextSpan(style: style, children: nodes?.map(convert).toList());
      // An incomplete document must never lose characters in the editor.
      if (span.toPlainText() == text) return span;
    } catch (_) {
      // Invalid, partially typed YAML remains editable.
    }
    return super.buildTextSpan(
        context: context, style: style, withComposing: withComposing);
  }
}
