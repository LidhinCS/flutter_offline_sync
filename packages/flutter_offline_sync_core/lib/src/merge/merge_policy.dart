import 'package:meta/meta.dart';

import '../engine/field_path.dart';
import 'merge_change_set.dart';
import 'merge_context.dart';
import 'merge_equals.dart';
import 'merge_observer.dart';
import 'merge_result.dart';
import 'merge_strategy.dart';

/// Thrown when [MergePolicy.validate] finds a configuration error and
/// [MergePolicy.apply] is called with [MergePolicy.throwOnInvalid] true
/// (default false — apply returns [MergeResult.failed] instead).
class MergePolicyException implements Exception {
  MergePolicyException(this.issues);
  final List<String> issues;

  @override
  String toString() => 'MergePolicyException: ${issues.join('; ')}';
}

/// Reusable, model-agnostic merge policy over JSON-like maps.
///
/// ## Precedence (deterministic)
/// 1. Exact path match in [rules]
/// 2. Else if [applyFallbackToUnspecified]: [fallback] for uncovered
///    top-level keys (a key is covered if any rule is `key` or `key.*`)
/// 3. When [useThreeWayWhenBaseAvailable] is true and [MergeContext.base]
///    is set, the effective fallback becomes [MergeStrategy.threeWay]
///    wrapping [fallback] as `onConflict`
///
/// Nested writes only update the leaf — siblings under the same parent are
/// preserved from the [base] seed map.
///
/// Example:
/// ```dart
/// final policy = MergePolicy(
///   id: 'note-v1',
///   version: '1',
///   rules: {
///     'title': MergeStrategy.localWins,
///     'tags': MergeStrategy.listThreeWay(),
///     'items': MergeStrategy.keyedListMerge(),
///     'updatedAt': MergeStrategy.latestTimestamp,
///   },
///   fallback: MergeStrategy.threeWay(),
/// );
/// ```
@immutable
class MergePolicy {
  const MergePolicy({
    required this.rules,
    this.fallback = MergeStrategy.remoteWins,
    this.base = MergeBase.remote,
    this.applyFallbackToUnspecified = true,
    this.useThreeWayWhenBaseAvailable = false,
    this.id,
    this.version,
    this.observer,
    this.throwOnInvalid = false,
  });

  /// Dot-path → strategy. Nested paths (e.g. `profile.name`) are supported.
  final Map<String, MergeStrategy> rules;

  /// Used for top-level keys not covered by [rules] when
  /// [applyFallbackToUnspecified] is true.
  final MergeStrategy fallback;

  /// Which map seeds the output before applying [rules].
  final MergeBase base;

  /// When true, top-level keys present on either side that are not covered
  /// by an exact or nested [rules] entry are merged with the effective
  /// fallback.
  final bool applyFallbackToUnspecified;

  /// When true and [MergeContext.base] is non-null, unspecified keys (and
  /// any rule that is exactly [MergeStrategy.remoteWins] / localWins as
  /// fallback) use three-way auto-merge with [fallback] as conflict handler.
  /// Explicit per-path [rules] are unchanged.
  final bool useThreeWayWhenBaseAvailable;

  /// Optional identifier for diagnostics / replay.
  final String? id;

  /// Optional version string for diagnostics / replay.
  final String? version;

  /// Optional lifecycle observer (no logging package required).
  final MergeObserver? observer;

  /// When true, invalid configuration throws [MergePolicyException] from
  /// [apply]. When false (default), [apply] returns [MergeResult.failed].
  final bool throwOnInvalid;

  /// Convenience constructor alias.
  factory MergePolicy.fromRules(
    Map<String, MergeStrategy> rules, {
    MergeStrategy fallback = MergeStrategy.remoteWins,
    MergeBase base = MergeBase.remote,
    bool applyFallbackToUnspecified = true,
    bool useThreeWayWhenBaseAvailable = false,
    String? id,
    String? version,
    MergeObserver? observer,
    bool throwOnInvalid = false,
  }) => MergePolicy(
    rules: rules,
    fallback: fallback,
    base: base,
    applyFallbackToUnspecified: applyFallbackToUnspecified,
    useThreeWayWhenBaseAvailable: useThreeWayWhenBaseAvailable,
    id: id,
    version: version,
    observer: observer,
    throwOnInvalid: throwOnInvalid,
  );

  /// Returns human-readable configuration issues (empty if valid).
  List<String> validate() {
    final issues = <String>[];
    for (final path in rules.keys) {
      if (path.isEmpty) {
        issues.add('Rule path must not be empty');
      }
      if (path.startsWith('.') || path.endsWith('.') || path.contains('..')) {
        issues.add('Invalid rule path "$path"');
      }
    }
    // Redundant nested + parent exact rules are allowed but warned.
    for (final path in rules.keys) {
      for (final other in rules.keys) {
        if (path != other && other.startsWith('$path.')) {
          // Parent and child both ruled — OK, document as child wins for
          // child path; parent strategy runs only if parent path is merged.
          break;
        }
      }
    }
    return issues;
  }

  /// Apply this policy to [context].
  ///
  /// Never mutates [context.local] / [context.remote] / [context.base].
  /// Strategy exceptions become [MergeResult.failed] (no destructive
  /// fallback).
  MergeResult apply(MergeContext context, {MergeObserver? observer}) {
    final activeObserver = observer ?? this.observer;
    activeObserver?.onMergeStarted(context, policyId: id);

    final issues = validate();
    if (issues.isNotEmpty) {
      if (throwOnInvalid) {
        throw MergePolicyException(issues);
      }
      final failed = MergeResult.failed(
        message: 'Invalid merge policy: ${issues.join('; ')}',
        report: MergeReport(
          policyId: id,
          policyVersion: version,
          message: issues.join('; '),
        ),
      );
      activeObserver?.onMergeFailed(failed as MergeFailed);
      activeObserver?.onMergeCompleted(failed);
      return failed;
    }

    try {
      final changes = MergeChangeSet.analyze(
        context.local,
        context.remote,
        base: context.base,
        paths: rules.keys,
      );
      if (changes.both.isNotEmpty || context.base == null) {
        activeObserver?.onConflictDetected(
          context,
          paths: changes.both.isNotEmpty ? changes.both : null,
        );
      }

      final seed = switch (base) {
        MergeBase.local => mergeDeepCopyMap(context.local),
        MergeBase.remote => mergeDeepCopyMap(context.remote),
        MergeBase.empty => <String, dynamic>{},
      };

      final unresolved = <String>[];
      final unresolvedReasons = <String, String?>{};
      final resolved = <String>[];
      final strategiesApplied = <String, String>{};

      final paths = _pathsToMerge(
        local: context.local,
        remote: context.remote,
        rules: rules,
        includeUnspecified: applyFallbackToUnspecified,
      );

      // Stable order for determinism.
      final orderedPaths = paths.toList()..sort();

      final effectiveFallback = _effectiveFallback(context);

      for (final path in orderedPaths) {
        final strategy = rules[path] ?? effectiveFallback;
        strategiesApplied[path] = strategy.label;
        final localValue = FieldPath.tryRead(context.local, path);
        final remoteValue = FieldPath.tryRead(context.remote, path);
        final fieldCtx = MergeFieldContext(path: path, parent: context);
        final outcome = strategy.merge(localValue, remoteValue, fieldCtx);
        switch (outcome) {
          case FieldMergeValue(:final value):
            FieldPath.write(seed, path, value);
            resolved.add(path);
          case FieldMergeUnresolved(:final reason):
            unresolved.add(path);
            unresolvedReasons[path] = reason;
        }
      }

      final report = MergeReport(
        resolvedPaths: List.unmodifiable(resolved),
        unresolvedPaths: List.unmodifiable(unresolved),
        strategiesApplied: Map.unmodifiable(strategiesApplied),
        changes: changes,
        policyId: id,
        policyVersion: version,
        message: unresolved.isEmpty
            ? null
            : 'Unresolved fields: ${unresolved.join(', ')}',
      );

      if (unresolved.isNotEmpty) {
        final result = MergeResult.unresolved(
          unresolvedPaths: List.unmodifiable(unresolved),
          partial: seed,
          message: report.message,
          report: report,
        );
        activeObserver?.onConflictUnresolved(result as MergeUnresolved);
        activeObserver?.onMergeCompleted(result);
        return result;
      }

      final result = MergeResult.resolved(seed, report: report);
      activeObserver?.onConflictResolved(result as MergeResolved);
      activeObserver?.onMergeCompleted(result);
      return result;
    } on Object catch (error) {
      final failed = MergeResult.failed(
        message: 'Merge failed: $error',
        error: error,
        report: MergeReport(
          policyId: id,
          policyVersion: version,
          message: '$error',
        ),
      );
      activeObserver?.onMergeFailed(failed as MergeFailed);
      activeObserver?.onMergeCompleted(failed);
      return failed;
    }
  }

  MergeStrategy _effectiveFallback(MergeContext context) {
    if (useThreeWayWhenBaseAvailable && context.base != null) {
      return MergeStrategy.threeWay(onConflict: fallback, fallback: fallback);
    }
    return fallback;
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
