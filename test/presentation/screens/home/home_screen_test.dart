import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kubegrandson/data/models/kubernetes/pod.dart';
import 'package:kubegrandson/presentation/screens/home/home_screen.dart';
import 'package:kubegrandson/presentation/theme/app_theme.dart';

KubePod _pod({
  required String name,
  String phase = 'Running',
  Map<String, String>? labels,
  DateTime? creationTimestamp,
}) {
  return KubePod(
    name: name,
    namespace: 'default',
    phase: phase,
    labels: labels,
    creationTimestamp: creationTimestamp,
  );
}

void main() {
  test('pods are ordered oldest first with stable ties and missing dates last',
      () {
    final oldest = DateTime.utc(2026, 12, 1);
    final newest = DateTime.utc(2026, 12, 24);
    final pods = [
      _pod(name: 'api-unknown-z', labels: {'app': 'api'}),
      _pod(
          name: 'api-newest',
          labels: {'app': 'api'},
          creationTimestamp: newest),
      _pod(
          name: 'api-oldest-z',
          labels: {'app': 'api'},
          creationTimestamp: oldest),
      _pod(name: 'api-unknown-a', labels: {'app': 'api'}),
      _pod(
          name: 'api-oldest-a',
          labels: {'app': 'api'},
          creationTimestamp: oldest),
    ];
    expect(groupPodsByLabel(pods).single.pods.map((pod) => pod.name), [
      'api-oldest-a',
      'api-oldest-z',
      'api-newest',
      'api-unknown-a',
      'api-unknown-z',
    ]);
    expect(pods.first.name, 'api-unknown-z');
  });

  testWidgets('a single pod keeps its complete name next to the label',
      (tester) async {
    final group = groupPodsByLabel([
      _pod(name: 'api-6f6d9575c5-zsb9j', labels: {'app': 'api'}),
    ]).single;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ListTile(title: PodGroupTitle(group: group))),
    ));
    final title = tester.widget<Text>(
      find.descendant(
          of: find.byType(PodGroupTitle), matching: find.byType(Text)),
    );
    expect(title.textSpan!.toPlainText(), 'api  |  api-6f6d9575c5-zsb9j');
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('pod names wrap with enlarged text in ${brightness.name} theme',
        (tester) async {
      tester.view.physicalSize = const Size(600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final group = groupPodsByLabel([
        _pod(
            name: 'whitelist-digest-spawn-0sj1vgwm7kk80-cgk7g',
            labels: {'app': 'whitelist-digest-spawn'}),
        _pod(
            name: 'whitelist-digest-spawn-0sj1w5ga3kk81-czcw5',
            labels: {'app': 'whitelist-digest-spawn'}),
        _pod(
            name: 'whitelist-digest-spawn-0sj1wp8bqkk82-sjlcp',
            labels: {'app': 'whitelist-digest-spawn'}),
      ]).single;
      await tester.pumpWidget(MaterialApp(
        theme: brightness == Brightness.light
            ? AppTheme.lightTheme
            : AppTheme.darkTheme,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: Scaffold(
              body: Card(
                  child: ListTile(
            leading: const Icon(Icons.circle),
            title: PodGroupTitle(group: group),
            subtitle: const Text('3 replica(s)'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(onPressed: () {}, icon: const Icon(Icons.article)),
              IconButton(onPressed: () {}, icon: const Icon(Icons.apps)),
              IconButton(onPressed: () {}, icon: const Icon(Icons.settings)),
            ]),
          ))),
        ),
      ));
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
            of: find.byType(PodGroupTitle), matching: find.byType(RichText)),
      );
      for (final pod in group.pods) {
        expect(paragraph.text.toPlainText(), contains(pod.name));
      }
      final title = tester.widget<Text>(
        find.descendant(
            of: find.byType(PodGroupTitle), matching: find.byType(Text)),
      );
      final podSpan = (title.textSpan! as TextSpan).children!.last as TextSpan;
      final cardMaterial = tester.widget<Material>(
        find
            .descendant(of: find.byType(Card), matching: find.byType(Material))
            .first,
      );
      final foreground = podSpan.style!.color!.computeLuminance();
      final background = cardMaterial.color!.computeLuminance();
      final contrast = foreground > background
          ? (foreground + 0.05) / (background + 0.05)
          : (background + 0.05) / (foreground + 0.05);
      expect(contrast, greaterThanOrEqualTo(4.5));
      expect(paragraph.text.toPlainText(), startsWith(group.title));
      expect(paragraph.maxLines, isNull);
      expect(paragraph.size.height, greaterThan(60));
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  test('groupPodsByLabel groups replicas by app label', () {
    final groups = groupPodsByLabel([
      _pod(name: 'api-abc-123', labels: {'app': 'api'}),
      _pod(name: 'api-def-456', labels: {'app': 'api'}),
      _pod(name: 'worker-abc-123', labels: {'app': 'worker'}),
    ]);

    expect(groups, hasLength(2));

    final apiGroup = groups.singleWhere((group) => group.title == 'api');
    expect(apiGroup.pods.map((pod) => pod.name), [
      'api-abc-123',
      'api-def-456',
    ]);
  });

  test('groupPodsByLabel falls back to replicaset-style pod prefix', () {
    final groups = groupPodsByLabel([
      _pod(name: 'api-7df786b7c9-a1b2c'),
      _pod(name: 'api-7df786b7c9-d3e4f'),
    ]);

    expect(groups, hasLength(1));
    expect(groups.single.title, 'api');
    expect(groups.single.pods, hasLength(2));
  });

  test('logViewerTitleForPods uses grouped labels for multiple pods', () {
    final title = logViewerTitleForPods([
      _pod(name: 'api-abc-123', labels: {'app': 'api'}),
      _pod(name: 'api-def-456', labels: {'app': 'api'}),
      _pod(name: 'worker-abc-123', labels: {'app': 'worker'}),
    ]);

    expect(title, 'api, worker');
  });
}
