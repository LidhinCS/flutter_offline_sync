import 'package:meta/meta.dart';

import '../engine/field_path.dart';
import 'merge_context.dart';
import 'merge_result.dart';
import 'merge_strategy.dart';

/// Reusable, model-agnostic merge policy over JSON-like maps.
///
/// Conflicts in this package store free-form maps (`input` / `conflictData` /
/// step `output`). Policies therefore operate on [Map]s — wrap your models
/// with `toJson` / `fromJson` at the edges if you prefer typed objects.
///
/// Example:
/// ```dart
/// final policy = MergePolicy(
///   rules: {
///     'title': MergeStrategy.localWins,
///     'completed': MergeStrategy.remoteWins,
///     'tags': MergeStrategy.listUnion,
///     'updatedAt': MergeStrategy.latestTimestamp,
///     'profile.email': MergeStrategy.remoteWins,
///   },
///   fallback: MergeStrategy.remoteWins,
/// );
///
/// final result = policy.apply(MergeContext(
///   local: stepInput,
///   remote: conflictData,
/// ));
/// ```
@immutable
class MergePolicy {
  const MergePolicy({
    required this.rules,
    this.fallback = MergeStrategy.remoteWins,
    this.base = MergeBase.remote,
    this.applyFallbackToUnspecified = true,
  });

  /// Dot-path → strategy. Nested paths (e.g. `profile.name`) are supported.
  final Map<String, MergeStrategy> rules;

  /// Used for top-level keys not covered by [rules] when
  /// [applyFallbackToUnspecified] is true.
  final MergeStrategy fallback;

  /// Which side seeds the output map before applying [rules].
  final MergeBase base;

  /// When true, top-level keys present on either side that are not covered
  /// by an exact or nested [rules] entry are merged with [fallback].
  final bool applyFallbackToUnspecified;

  /// Convenience constructor alias.
  factory MergePolicy.fromRules(
    Map<String, MergeStrategy> rules, {
    MergeStrategy fallback = MergeStrategy.remoteWins,
    MergeBase base = MergeBase.remote,
    bool applyFallbackToUnspecified = true,
  }) => MergePolicy(
    rules: rules,
    fallback: fallback,
    base: base,
    applyFallbackToUnspecified: applyFallbackToUnspecified,
  );

  /// Apply this policy to [context].
  MergeResult apply(MergeContext context) {
    final seed = switch (base) {
      MergeBase.local => _deepCopyMap(context.local),
      MergeBase.remote => _deepCopyMap(context.remote),
      MergeBase.empty => <String, dynamic>{},
    };

    final unresolved = <String>[];
    final paths = _pathsToMerge(
      local: context.local,
      remote: context.remote,
      rules: rules,
      includeUnspecified: applyFallbackToUnspecified,
    );

    for (final path in paths) {
      final strategy = rules[path] ?? fallback;
      final localValue = FieldPath.tryRead(context.local, path);
      final remoteValue = FieldPath.tryRead(context.remote, path);
      final fieldCtx = MergeFieldContext(path: path, parent: context);
      final outcome = strategy.merge(localValue, remoteValue, fieldCtx);
      switch (outcome) {
        case FieldMergeValue(:final value):
          FieldPath.write(seed, path, value);
        case FieldMergeUnresolved():
          unresolved.add(path);
      }
    }

    if (unresolved.isNotEmpty) {
      return MergeResult.unresolved(
        unresolvedPaths: List.unmodifiable(unresolved),
        partial: seed,
        message: 'Unresolved fields: ${unresolved.join(', ')}',
      );
    }
    return MergeResult.resolved(seed);
  }
}

/// Which map seeds the merge result before field rules run.
enum MergeBase {
  /// Start from a deep copy of local, then overlay rule results.
  local,

  /// Start from a deep copy of remote, then overlay rule results.
  remote,

  /// Start empty; only paths written by rules/fallback appear.
  empty,
}

Set<String> _pathsToMerge({
  required Map<String, dynamic> local,
  required Map<String, dynamic> remote,
  required Map<String, MergeStrategy> rules,
  required bool includeUnspecified,
}) {
  final paths = <String>{...rules.keys};
  if (!includeUnspecified) return paths;

  final topKeys = <String>{...local.keys, ...remote.keys};
  for (final key in topKeys) {
    final covered = rules.keys.any(
      (path) => path == key || path.startsWith('$key.'),
    );
    if (!covered) paths.add(key);
  }
  return paths;
}

Map<String, dynamic> _deepCopyMap(Map<String, dynamic> source) {
  final out = <String, dynamic>{};
  for (final entry in source.entries) {
    out[entry.key] = _deepCopyValue(entry.value);
  }
  return out;
}

dynamic _deepCopyValue(dynamic value) {
  if (value is Map) {
    return _deepCopyMap(Map<String, dynamic>.from(value));
  }
  if (value is List) {
    return value.map(_deepCopyValue).toList();
  }
  return value;
}
