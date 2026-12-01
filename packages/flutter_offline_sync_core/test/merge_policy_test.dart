import 'package:flutter_offline_sync_core/flutter_offline_sync_core.dart';
import 'package:test/test.dart';

void main() {
  group('FieldPath', () {
    test('tryRead returns null for missing nested path', () {
      expect(FieldPath.tryRead({'a': 1}, 'a.b'), isNull);
      expect(FieldPath.contains({'a': null}, 'a'), isTrue);
      expect(FieldPath.tryRead({'a': null}, 'a'), isNull);
    });

    test('write creates nested maps', () {
      final map = <String, dynamic>{};
      FieldPath.write(map, 'profile.email', 'a@b.c');
      expect(map, {
        'profile': {'email': 'a@b.c'},
      });
    });
  });

  group('MergeStrategy', () {
    const ctx = MergeFieldContext(
      path: 'x',
      parent: MergeContext(local: {}, remote: {}),
    );

    test('localWins / remoteWins', () {
      expect(
        MergeStrategy.localWins.merge(1, 2, ctx),
        isA<FieldMergeValue>().having((v) => v.value, 'value', 1),
      );
      expect(
        MergeStrategy.remoteWins.merge(1, 2, ctx),
        isA<FieldMergeValue>().having((v) => v.value, 'value', 2),
      );
    });

    test('preferNonNull', () {
      expect(
        MergeStrategy.preferNonNull.merge(null, 'r', ctx),
        isA<FieldMergeValue>().having((v) => v.value, 'value', 'r'),
      );
      expect(
        MergeStrategy.preferNonNull.merge('l', 'r', ctx),
        isA<FieldMergeUnresolved>(),
      );
    });

    test('preferNonEmpty', () {
      expect(
        MergeStrategy.preferNonEmpty.merge('', 'hi', ctx),
        isA<FieldMergeValue>().having((v) => v.value, 'value', 'hi'),
      );
      expect(
        MergeStrategy.preferNonEmpty.merge('a', 'b', ctx),
        isA<FieldMergeUnresolved>(),
      );
    });

    test('latestTimestamp', () {
      expect(
        MergeStrategy.latestTimestamp.merge(
          '2024-01-01T00:00:00Z',
          '2025-01-01T00:00:00Z',
          ctx,
        ),
        isA<FieldMergeValue>().having(
          (v) => v.value,
          'value',
          '2025-01-01T00:00:00Z',
        ),
      );
      expect(
        MergeStrategy.latestTimestamp.merge('nope', null, ctx),
        isA<FieldMergeUnresolved>(),
      );
    });

    test('listUnion dedupes', () {
      final outcome = MergeStrategy.listUnion.merge([1, 2], [2, 3], ctx);
      expect(outcome, isA<FieldMergeValue>());
      expect((outcome as FieldMergeValue).value, [1, 2, 3]);
    });

    test('custom strategy', () {
      final strategy = MergeStrategy.custom((local, remote, context) {
        return FieldMergeOutcome.value('$local+$remote');
      });
      expect(
        strategy.merge('a', 'b', ctx),
        isA<FieldMergeValue>().having((v) => v.value, 'value', 'a+b'),
      );
    });

    test('shallowMapMerge', () {
      final outcome = MergeStrategy.shallowMapMerge().merge(
        {'a': 1, 'b': 1},
        {'b': 2, 'c': 3},
        ctx,
      );
      expect(outcome, isA<FieldMergeValue>());
      expect((outcome as FieldMergeValue).value, {'a': 1, 'b': 2, 'c': 3});
    });

    test('deepMapMerge', () {
      final outcome = MergeStrategy.deepMapMerge().merge(
        {
          'profile': {'name': 'L', 'age': 1},
        },
        {
          'profile': {'name': 'R', 'city': 'X'},
        },
        ctx,
      );
      expect(outcome, isA<FieldMergeValue>());
      final value = (outcome as FieldMergeValue).value as Map;
      expect(value['profile'], {'name': 'R', 'age': 1, 'city': 'X'});
    });

    test('lastWriteWins uses sibling timestamp', () {
      final fieldCtx = MergeFieldContext(
        path: 'title',
        parent: const MergeContext(
          local: {'title': 'Local', 'updatedAt': '2025-01-02T00:00:00Z'},
          remote: {'title': 'Remote', 'updatedAt': '2025-01-01T00:00:00Z'},
        ),
      );
      expect(
        MergeStrategy.lastWriteWins().merge('Local', 'Remote', fieldCtx),
        isA<FieldMergeValue>().having((v) => v.value, 'value', 'Local'),
      );
    });

    test('preferLocalIfChanged keeps local edits vs base', () {
      final fieldCtx = MergeFieldContext(
        path: 'title',
        parent: const MergeContext(
          local: {'title': 'Edited'},
          remote: {'title': 'Server'},
          base: {'title': 'Original'},
        ),
      );
      expect(
        MergeStrategy.preferLocalIfChanged().merge(
          'Edited',
          'Server',
          fieldCtx,
        ),
        isA<FieldMergeValue>().having((v) => v.value, 'value', 'Edited'),
      );

      final unchanged = MergeFieldContext(
        path: 'title',
        parent: const MergeContext(
          local: {'title': 'Original'},
          remote: {'title': 'Server'},
          base: {'title': 'Original'},
        ),
      );
      expect(
        MergeStrategy.preferLocalIfChanged().merge(
          'Original',
          'Server',
          unchanged,
        ),
        isA<FieldMergeValue>().having((v) => v.value, 'value', 'Server'),
      );
    });

    test('listUnion null / type mismatch', () {
      expect(
        MergeStrategy.listUnion.merge(null, [1], ctx),
        isA<FieldMergeValue>().having((v) => v.value, 'value', [1]),
      );
      expect(
        MergeStrategy.listUnion.merge('a', [1], ctx),
        isA<FieldMergeUnresolved>(),
      );
    });
  });

  group('MergePolicy', () {
    test('field-level rules + nested path', () {
      final policy = MergePolicy(
        rules: {
          'title': MergeStrategy.localWins,
          'completed': MergeStrategy.remoteWins,
          'tags': MergeStrategy.listUnion,
          'profile.email': MergeStrategy.remoteWins,
        },
        fallback: MergeStrategy.remoteWins,
        base: MergeBase.remote,
      );

      final result = policy.apply(
        const MergeContext(
          local: {
            'title': 'Local title',
            'completed': false,
            'tags': ['a'],
            'profile': {'email': 'local@x.com', 'name': 'Local'},
            'extraLocal': 1,
          },
          remote: {
            'title': 'Remote title',
            'completed': true,
            'tags': ['a', 'b'],
            'profile': {'email': 'remote@x.com', 'name': 'Remote'},
            'extraRemote': 2,
          },
        ),
      );

      expect(result, isA<MergeResolved>());
      final value = (result as MergeResolved).value;
      expect(value['title'], 'Local title');
      expect(value['completed'], isTrue);
      expect(value['tags'], ['a', 'b']);
      expect(value['profile'], {'email': 'remote@x.com', 'name': 'Remote'});
    });

    test('unresolved when strategy cannot decide', () {
      final policy = MergePolicy(
        rules: {'title': MergeStrategy.equalOrUnresolved},
        applyFallbackToUnspecified: false,
        base: MergeBase.empty,
      );

      final result = policy.apply(
        const MergeContext(local: {'title': 'A'}, remote: {'title': 'B'}),
      );

      expect(result, isA<MergeUnresolved>());
      expect((result as MergeUnresolved).unresolvedPaths, ['title']);
    });

    test('fallback covers unspecified top-level keys', () {
      final policy = MergePolicy(
        rules: {'title': MergeStrategy.localWins},
        fallback: MergeStrategy.remoteWins,
        base: MergeBase.empty,
      );

      final result = policy.apply(
        const MergeContext(
          local: {'title': 'L', 'status': 'draft'},
          remote: {'title': 'R', 'status': 'published'},
        ),
      );

      expect(result, isA<MergeResolved>());
      final value = (result as MergeResolved).value;
      expect(value['title'], 'L');
      expect(value['status'], 'published');
    });

    test('nested write does not wipe sibling fields', () {
      final policy = MergePolicy(
        rules: {'profile.email': MergeStrategy.remoteWins},
        applyFallbackToUnspecified: false,
        base: MergeBase.local,
      );

      final result = policy.apply(
        const MergeContext(
          local: {
            'profile': {'email': 'l@x.com', 'name': 'Local'},
          },
          remote: {
            'profile': {'email': 'r@x.com', 'name': 'Remote'},
          },
        ),
      );

      expect(result, isA<MergeResolved>());
      expect((result as MergeResolved).value['profile'], {
        'email': 'r@x.com',
        'name': 'Local',
      });
    });

    test('applyFallbackToUnspecified false ignores extra keys', () {
      final policy = MergePolicy(
        rules: {'title': MergeStrategy.localWins},
        applyFallbackToUnspecified: false,
        base: MergeBase.empty,
      );

      final result = policy.apply(
        const MergeContext(
          local: {'title': 'L', 'extra': 1},
          remote: {'title': 'R', 'extra': 2},
        ),
      );

      expect(result, isA<MergeResolved>());
      expect((result as MergeResolved).value, {'title': 'L'});
    });

    test('three-way merges independent field changes', () {
      final policy = MergePolicy(
        rules: {
          'title': MergeStrategy.threeWay(),
          'completed': MergeStrategy.threeWay(),
        },
        applyFallbackToUnspecified: false,
        base: MergeBase.empty,
      );

      final result = policy.apply(
        const MergeContext(
          local: {'title': 'Local title', 'completed': false},
          remote: {'title': 'Base title', 'completed': true},
          base: {'title': 'Base title', 'completed': false},
        ),
      );

      expect(result, isA<MergeResolved>());
      final resolved = result as MergeResolved;
      expect(resolved.value['title'], 'Local title');
      expect(resolved.value['completed'], isTrue);
      expect(
        resolved.report.resolvedPaths,
        containsAll(['completed', 'title']),
      );
    });

    test('three-way same-field conflict stays unresolved', () {
      final policy = MergePolicy(
        rules: {'title': MergeStrategy.threeWay()},
        applyFallbackToUnspecified: false,
        base: MergeBase.empty,
      );

      final result = policy.apply(
        const MergeContext(
          local: {'title': 'L'},
          remote: {'title': 'R'},
          base: {'title': 'B'},
        ),
      );

      expect(result, isA<MergeUnresolved>());
    });

    test('useThreeWayWhenBaseAvailable on fallback', () {
      final policy = MergePolicy(
        rules: const {},
        useThreeWayWhenBaseAvailable: true,
        fallback: MergeStrategy.equalOrUnresolved,
        base: MergeBase.empty,
      );

      final result = policy.apply(
        const MergeContext(
          local: {'a': 1, 'b': 0},
          remote: {'a': 0, 'b': 2},
          base: {'a': 0, 'b': 0},
        ),
      );

      expect(result, isA<MergeResolved>());
      expect((result as MergeResolved).value, {'a': 1, 'b': 2});
    });

    test('report includes strategies and policy metadata', () {
      final policy = MergePolicy(
        id: 'notes',
        version: '1',
        rules: {'title': MergeStrategy.localWins},
        applyFallbackToUnspecified: false,
        base: MergeBase.empty,
      );

      final result = policy.apply(
        const MergeContext(local: {'title': 'L'}, remote: {'title': 'R'}),
      );

      expect(result, isA<MergeResolved>());
      final report = result.report!;
      expect(report.policyId, 'notes');
      expect(report.policyVersion, '1');
      expect(report.strategiesApplied['title'], 'localWins');
    });

    test('invalid configuration fails without applying', () {
      final policy = MergePolicy(
        rules: {'': MergeStrategy.localWins},
        applyFallbackToUnspecified: false,
      );

      final result = policy.apply(
        const MergeContext(local: {'a': 1}, remote: {'a': 2}),
      );

      expect(result, isA<MergeFailed>());
    });

    test('custom strategy exception becomes MergeFailed', () {
      final policy = MergePolicy(
        rules: {
          'title': MergeStrategy.custom((local, remote, context) {
            throw StateError('boom');
          }),
        },
        applyFallbackToUnspecified: false,
        base: MergeBase.empty,
      );

      final result = policy.apply(
        const MergeContext(local: {'title': 'L'}, remote: {'title': 'R'}),
      );

      expect(result, isA<MergeFailed>());
      expect((result as MergeFailed).error, isA<StateError>());
    });

    test('does not mutate input maps and is deterministic', () {
      final local = {
        'tags': ['a'],
        'nested': {'x': 1},
      };
      final remote = {
        'tags': ['b'],
        'nested': {'x': 2},
      };
      final localCopy = {
        'tags': ['a'],
        'nested': {'x': 1},
      };
      final remoteCopy = {
        'tags': ['b'],
        'nested': {'x': 2},
      };

      final policy = MergePolicy(
        rules: {
          'tags': MergeStrategy.listUnion,
          'nested': MergeStrategy.shallowMapMerge(),
        },
        applyFallbackToUnspecified: false,
        base: MergeBase.empty,
      );

      final first = policy.apply(MergeContext(local: local, remote: remote));
      final second = policy.apply(MergeContext(local: local, remote: remote));

      expect(local, localCopy);
      expect(remote, remoteCopy);
      expect(first, isA<MergeResolved>());
      expect(second, isA<MergeResolved>());
      expect((first as MergeResolved).value, (second as MergeResolved).value);

      ((first.value['tags'] as List).clear());
      expect(local['tags'], ['a']);
    });

    test('observer receives lifecycle events', () {
      final events = <String>[];
      final policy = MergePolicy(
        rules: {'title': MergeStrategy.localWins},
        applyFallbackToUnspecified: false,
        base: MergeBase.empty,
        observer: CallbackMergeObserver(
          started: (_, {policyId}) => events.add('started'),
          completed: (_) => events.add('completed'),
          resolved: (_) => events.add('resolved'),
        ),
      );

      policy.apply(
        const MergeContext(local: {'title': 'L'}, remote: {'title': 'R'}),
      );

      expect(events, ['started', 'resolved', 'completed']);
    });
  });

  group('MergeChangeSet', () {
    test('classifies three-way field changes', () {
      final changes = MergeChangeSet.analyze(
        {'title': 'L', 'done': false},
        {'title': 'B', 'done': true},
        base: {'title': 'B', 'done': false},
      );

      expect(changes.localOnly, ['title']);
      expect(changes.remoteOnly, ['done']);
      expect(changes.both, isEmpty);
    });
  });

  group('Collection strategies', () {
    test('listThreeWay drops deleted items', () {
      final ctx = MergeFieldContext(
        path: 'tags',
        parent: const MergeContext(
          local: {
            'tags': ['a'],
          },
          remote: {
            'tags': ['a', 'b'],
          },
          base: {
            'tags': ['a', 'b'],
          },
        ),
      );

      final outcome = MergeStrategy.listThreeWay().merge(
        ['a'],
        ['a', 'b'],
        ctx,
      );
      expect(outcome, isA<FieldMergeValue>());
      expect((outcome as FieldMergeValue).value, ['a']);
    });

    test('keyedListMerge merges by id and honors local delete', () {
      final ctx = MergeFieldContext(
        path: 'items',
        parent: const MergeContext(
          local: {
            'items': [
              {'id': 1, 'qty': 2},
            ],
          },
          remote: {
            'items': [
              {'id': 1, 'qty': 9},
              {'id': 2, 'qty': 1},
            ],
          },
          base: {
            'items': [
              {'id': 1, 'qty': 1},
              {'id': 2, 'qty': 1},
            ],
          },
        ),
      );

      final outcome =
          MergeStrategy.keyedListMerge(
            itemMerge: MergeStrategy.shallowMapMerge(
              onConflict: MergeStrategy.localWins,
            ),
          ).merge(
            [
              {'id': 1, 'qty': 2},
            ],
            [
              {'id': 1, 'qty': 9},
              {'id': 2, 'qty': 1},
            ],
            ctx,
          );

      expect(outcome, isA<FieldMergeValue>());
      final list = (outcome as FieldMergeValue).value as List;
      expect(list, [
        {'id': 1, 'qty': 2},
      ]);
    });

    test('setUnion dedupes and sorts comparable values', () {
      const ctx = MergeFieldContext(
        path: 'ids',
        parent: MergeContext(local: {}, remote: {}),
      );
      final outcome = MergeStrategy.setUnion.merge([3, 1], [1, 2], ctx);
      expect((outcome as FieldMergeValue).value, [1, 2, 3]);
    });

    test('deletionAware unresolved on local delete vs remote keep', () {
      final ctx = MergeFieldContext(
        path: 'title',
        parent: const MergeContext(
          local: {'title': 'gone', 'deleted': true},
          remote: {'title': 'still here', 'deleted': false},
        ),
      );

      expect(
        MergeStrategy.deletionAware().merge('gone', 'still here', ctx),
        isA<FieldMergeUnresolved>(),
      );
    });
  });
}
