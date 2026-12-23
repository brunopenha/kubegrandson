import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kubegrandson/presentation/widgets/yaml_editing_controller.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('YAML colors preserve text and editing in ${brightness.name}',
        (tester) async {
      const source =
          '# comment\nname: "api"\nenabled: true\ncount: 42\nitems:\n  - value\nempty: null\n';
      final controller = YamlEditingController(text: source);
      addTearDown(controller.dispose);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: Scaffold(body: TextField(controller: controller, maxLines: null)),
      ));
      final context = tester.element(find.byType(TextField));
      final span =
          controller.buildTextSpan(context: context, withComposing: false);
      expect(span.toPlainText(), source);
      final colors = <Color>{};
      void collect(InlineSpan s) {
        if (s.style?.color != null) colors.add(s.style!.color!);
        if (s is TextSpan) s.children?.forEach(collect);
      }

      collect(span);
      expect(colors.length, greaterThanOrEqualTo(4));
      controller.value = const TextEditingValue(
          text: 'items: [unfinished',
          selection: TextSelection.collapsed(offset: 8));
      final before = controller.value;
      expect(
          controller
              .buildTextSpan(context: context, withComposing: true)
              .toPlainText(),
          before.text);
      expect(controller.value, before);
      controller.value = const TextEditingValue(
          text: 'name: api',
          selection: TextSelection.collapsed(offset: 9),
          composing: TextRange(start: 6, end: 9));
      final composing = controller.value;
      expect(
          controller
              .buildTextSpan(context: context, withComposing: true)
              .toPlainText(),
          composing.text);
      expect(controller.value, composing);
      await tester.enterText(find.byType(TextField), 'list:\n  - changed');
      expect(controller.text, 'list:\n  - changed');
      expect(tester.takeException(), isNull);
    });
  }
}
