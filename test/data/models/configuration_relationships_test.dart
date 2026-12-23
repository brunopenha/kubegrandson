import 'package:flutter_test/flutter_test.dart';
import 'package:kubegrandson/data/models/kubernetes/pod.dart';
import 'package:kubegrandson/data/models/kubernetes/deployment.dart';

void main() {
  test('extracts actual ConfigMap references from every pod source', () {
    final spec = <String, dynamic>{
      'volumes': [
        {
          'configMap': {'name': 'volume'}
        },
        {
          'projected': {
            'sources': [
              {
                'configMap': {'name': 'projected'}
              },
              {
                'secret': {'name': 'ignore-secret'}
              }
            ]
          }
        }
      ],
      'containers': [
        {
          'envFrom': [
            {
              'configMapRef': {'name': 'env'}
            },
            {
              'secretRef': {'name': 'ignore-secret'}
            }
          ],
          'env': [
            {
              'valueFrom': {
                'configMapKeyRef': {'name': 'key'}
              }
            },
            {'value': 'ignore-literal'},
            {
              'valueFrom': {
                'configMapKeyRef': {'name': 'volume'}
              }
            }
          ]
        }
      ],
      'initContainers': [
        {
          'envFrom': [
            {
              'configMapRef': {'name': 'init'}
            }
          ]
        }
      ],
      'ephemeralContainers': [
        {
          'envFrom': [
            {
              'configMapRef': {'name': 'ephemeral'}
            }
          ]
        }
      ]
    };
    expect(KubePod.configMapsFromSpec(spec),
        ['env', 'ephemeral', 'init', 'key', 'projected', 'volume']);
    expect(KubePod.configMapsFromSpec(null), isEmpty);
    expect(KubePod.configMapsFromSpec({}), isEmpty);
  });

  test('pod references survive serialization and older data defaults empty',
      () {
    final pod =
        KubePod(name: 'api', namespace: 'dev', configMapNames: ['settings']);
    expect(KubePod.fromJson(pod.toJson()).configMapNames, ['settings']);
    expect(KubePod.fromJson({'name': 'old', 'namespace': 'dev'}).configMapNames,
        isEmpty);
  });

  test('deployment matches the complete selector against one pod', () {
    final deployment = KubeDeployment(
        name: 'api',
        namespace: 'dev',
        updatedReplicas: 0,
        selectorLabels: {'app': 'api', 'tier': 'backend'});
    expect(deployment.matchesPodLabels({'app': 'other', 'tier': 'backend'}),
        isFalse);
    expect(deployment.matchesPodLabels({'app': 'api', 'tier': 'frontend'}),
        isFalse);
    expect(
        deployment.matchesPodLabels({'app': 'api', 'tier': 'backend'}), isTrue);
    expect(deployment.matchesPodLabels(null), isFalse);
    expect(
        KubeDeployment(name: 'empty', namespace: 'dev', updatedReplicas: 0)
            .matchesPodLabels({'app': 'api'}),
        isFalse);
  });

  test('supports Kubernetes selector expressions and serialization', () {
    final deployment = KubeDeployment(
        name: 'api',
        namespace: 'dev',
        updatedReplicas: 0,
        selectorLabels: {
          'app': 'api'
        },
        selectorExpressions: [
          {
            'key': 'tier',
            'operator': 'In',
            'values': ['backend']
          },
          {
            'key': 'stage',
            'operator': 'NotIn',
            'values': ['disabled']
          },
          {'key': 'enabled', 'operator': 'Exists'},
          {'key': 'retired', 'operator': 'DoesNotExist'},
        ]);
    final labels = {'app': 'api', 'tier': 'backend', 'enabled': ''};
    expect(deployment.matchesPodLabels(labels), isTrue);
    for (final change in [
      {'tier': 'frontend'},
      {'stage': 'disabled'},
      {'retired': 'yes'}
    ]) {
      expect(deployment.matchesPodLabels({...labels, ...change}), isFalse);
    }
    expect(deployment.matchesPodLabels({'app': 'api', 'tier': 'backend'}),
        isFalse);
    final restored = KubeDeployment.fromJson(deployment.toJson());
    expect(restored.matchesPodLabels(labels), isTrue);
    final listed = KubeDeployment.fromList([
      {
        'metadata': {'name': 'api'},
        'spec': {
          'selector': {
            'matchLabels': deployment.selectorLabels,
            'matchExpressions': deployment.selectorExpressions,
          }
        }
      }
    ], 'dev')
        .single;
    expect(listed.matchesPodLabels(labels), isTrue);
  });
}
