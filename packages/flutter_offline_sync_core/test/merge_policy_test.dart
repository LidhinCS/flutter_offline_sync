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
  });
}
