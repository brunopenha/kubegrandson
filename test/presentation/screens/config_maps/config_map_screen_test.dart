import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:kubegrandson/data/models/kubernetes/pod.dart';
import 'package:kubegrandson/data/models/kubernetes/config_map.dart';
import 'package:kubegrandson/data/models/kubernetes/deployment.dart';
import 'package:kubegrandson/domain/services/kubernetes_service.dart';
import 'package:kubegrandson/presentation/providers/kubernetes_provider.dart';
import 'package:kubegrandson/presentation/screens/config_maps/config_map_screen.dart';

class MockService extends Mock implements KubernetesService {}

void main() {
  KubeConfigMap cm(String name, {String namespace = 'dev'}) => KubeConfigMap(
      name: name,
      namespace: namespace,
      labels: {'team': 'shared'},
      data: {'setting': name});
  KubePod pod({String name = 'api-1', List<String> refs = const []}) => KubePod(
      name: name,
      namespace: 'dev',
      labels: {'app': 'api', 'team': 'shared'},
      configMapNames: refs);

  Future<void> open(
    WidgetTester tester, {
    required List<KubePod> pods,
    required List<KubeConfigMap> maps,
    List<KubeDeployment> deployments = const [],
    MockService? service,
    bool deployment = false,
    String group = 'api',
  }) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
        overrides: [
          podsProvider('dev').overrideWith((_) async => pods),
          configMapsProvider('dev').overrideWith((_) async => maps),
          deploymentsProvider('dev').overrideWith((_) async => deployments),
          if (service != null)
            kubernetesServiceProvider.overrideWithValue(service),
        ],
        child: MaterialApp(
            home: ConfigMapScreen(
                namespace: 'dev',
                groupName: group,
                podNames: const ['api-1'],
                editDeployment: deployment))));
    await tester.pumpAndSettle();
  }

  testWidgets('tabs contain only referenced resources and preserve edits',
      (tester) async {
    final service = MockService();
    when(() => service.updateConfigMapData(
        namespace: 'dev',
        name: 'b',
        data: {'setting': 'edited-b'})).thenAnswer((_) async => cm('b'));
    await open(tester,
        pods: [
          pod(refs: ['a', 'b', 'a', 'missing']),
          pod(name: 'other-1', refs: ['other'])
        ],
        maps: [
          cm('a'),
          cm('b'),
          cm('other'),
          cm('missing', namespace: 'other')
        ],
        service: service);
    expect(find.byType(Tab), findsNWidgets(3));
    expect(find.text('other'), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    await tester.enterText(find.byType(TextField), 'setting: edited-a');
    await tester.tap(find.text('b'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'setting: edited-b');
    await tester.tap(find.text('Save ConfigMap'));
    await tester.pumpAndSettle();
    verify(() => service.updateConfigMapData(
        namespace: 'dev', name: 'b', data: {'setting': 'edited-b'})).called(1);
    await tester.tap(find.text('a'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'setting: edited-a');
    await tester.tap(find.text('missing'));
    await tester.pumpAndSettle();
    expect(find.text('ConfigMap missing is unavailable.'), findsOneWidget);
    expect(find.text('Save ConfigMap'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('no references never exposes namespace resources',
      (tester) async {
    await open(tester, pods: [pod()], maps: [cm('other')]);
    expect(find.text('No ConfigMaps referenced by the selected microservice.'),
        findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('other'), findsNothing);
  });

  testWidgets('missing selected pods never exposes namespace resources',
      (tester) async {
    await open(tester, pods: [], maps: [cm('other')]);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('other'), findsNothing);
  });

  testWidgets('deployment ignores shared labels and other namespaces',
      (tester) async {
    final service = MockService();
    when(() => service.readDeploymentSpec(namespace: 'dev', name: 'api'))
        .thenAnswer((_) async => {'replicas': 2});
    await open(tester,
        pods: [pod()],
        maps: [],
        deployment: true,
        service: service,
        deployments: [
          KubeDeployment(
              name: 'other',
              namespace: 'dev',
              updatedReplicas: 0,
              selectorLabels: {'app': 'other', 'team': 'shared'}),
          KubeDeployment(
              name: 'wrong-namespace',
              namespace: 'other',
              updatedReplicas: 0,
              selectorLabels: {'app': 'api'}),
          KubeDeployment(
              name: 'api',
              namespace: 'dev',
              updatedReplicas: 0,
              selectorLabels: {'app': 'api', 'team': 'shared'}),
        ]);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.text('api'), findsOneWidget);
    expect(find.text('other'), findsNothing);
    verify(() => service.readDeploymentSpec(namespace: 'dev', name: 'api'))
        .called(1);
    verifyNever(
        () => service.readDeploymentSpec(namespace: 'dev', name: 'other'));
  });

  testWidgets('changing microservice clears old content even with shared names',
      (tester) async {
    await open(tester, pods: [
      pod(refs: ['shared'])
    ], maps: [
      cm('shared')
    ]);
    await tester.enterText(find.byType(TextField), 'setting: unsaved');
    await open(tester,
        pods: [
          pod(refs: ['shared'])
        ],
        maps: [cm('shared')],
        group: 'another-service');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isNot(contains('unsaved')));
    expect(tester.takeException(), isNull);
  });
}
