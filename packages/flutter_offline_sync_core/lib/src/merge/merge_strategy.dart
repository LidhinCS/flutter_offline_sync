import 'package:meta/meta.dart';

import '../engine/field_path.dart';
import 'merge_context.dart';
import 'merge_equals.dart';

/// How to treat "deleted on one side, modified/kept on the other".
enum MergeDeletionPolicy {
  /// Prefer the deleting side (drop the value / omit the item).
  preferDelete,

  /// Prefer the keeping / modifying side.
  preferKeep,

  /// Surface as unresolved — safest default for data loss risk.
  unresolved,
}

/// Result of merging a single field value.
sealed class FieldMergeOutcome {
  const FieldMergeOutcome();

  const factory FieldMergeOutcome.value(dynamic value) = FieldMergeValue;
  const factory FieldMergeOutcome.unresolved([String? reason]) =
      FieldMergeUnresolved;
}

@immutable
final class FieldMergeValue extends FieldMergeOutcome {
  const FieldMergeValue(this.value);
  final dynamic value;
}

@immutable
final class FieldMergeUnresolved extends FieldMergeOutcome {
  const FieldMergeUnresolved([this.reason]);
  final String? reason;
}

/// Strategy for merging one field (or an entire map when used as fallback).
@immutable
abstract class MergeStrategy {
  const MergeStrategy();

  /// Short label for diagnostics / [MergeReport.strategiesApplied].
  String get label => runtimeType.toString();

  /// Prefer the local/client value.
  static const MergeStrategy localWins = _LocalWins();

  /// Prefer the remote/server value.
  static const MergeStrategy remoteWins = _RemoteWins();

  /// Prefer whichever side is non-null; if both non-null and unequal →
  /// unresolved.
  static const MergeStrategy preferNonNull = _PreferNonNull();

  /// Prefer non-null, non-empty strings / non-empty collections; else
  /// unresolved when both present and differ.
  static const MergeStrategy preferNonEmpty = _PreferNonEmpty();

  /// Treat both values as timestamps (DateTime, ISO-8601 String, or int
  /// epoch millis) and keep the later one. Missing/invalid → unresolved.
  static const MergeStrategy latestTimestamp = _LatestTimestamp();

  /// Last-write-wins for **this field**, decided by a sibling timestamp on
  /// the parent maps (default `updatedAt`). Tie → [tieBreak].
  static MergeStrategy lastWriteWins({
    String timestampField = 'updatedAt',
    MergeStrategy tieBreak = remoteWins,
  }) => _LastWriteWins(timestampField, tieBreak);

  /// Keep local when it differs from [MergeContext.base] at this path;
  /// otherwise apply [otherwise] (default [remoteWins]). Without a base,
  /// falls through to [otherwise].
  static MergeStrategy preferLocalIfChanged({
    MergeStrategy otherwise = remoteWins,
  }) => _PreferLocalIfChanged(otherwise);

  /// Three-way field merge using [MergeContext.base].
  ///
  /// - No base → [fallback] (two-way)
  /// - Only local changed → local
  /// - Only remote changed → remote
  /// - Both changed the same → that value
  /// - Both changed differently → [onConflict]
  static MergeStrategy threeWay({
    MergeStrategy onConflict = equalOrUnresolved,
    MergeStrategy fallback = remoteWins,
  }) => _ThreeWay(onConflict, fallback);

  /// List/set-like union for [List] values (dedupe with deep equality).
  /// Non-lists → unresolved. Does **not** honor deletions — prefer
  /// [listThreeWay] when a base snapshot exists.
  static const MergeStrategy listUnion = _ListUnion();

  /// Append remote list items onto local, skipping duplicates.
  /// Alias of [listUnion] with explicit naming.
  static const MergeStrategy listAppendUnique = _ListUnion();

  /// Deterministic set-style union: same as [listUnion], then sorts when
  /// every element is [Comparable] and mutually comparable.
  static const MergeStrategy setUnion = _SetUnion();

  /// Three-way list merge with deletion awareness (requires base list).
  ///
  /// Without base → [listUnion]. With base, items deleted on one side and
  /// unchanged on the other are dropped; delete-vs-modify uses [onDelete].
  static MergeStrategy listThreeWay({
    MergeDeletionPolicy onDelete = MergeDeletionPolicy.preferDelete,
  }) => _ListThreeWay(onDelete);

  /// Merge lists of maps keyed by [idField] (default `id`).
  ///
  /// Items only on one side are kept unless [onDelete] + base imply deletion.
  /// Shared ids are merged with [itemMerge]. Without base, absent-on-one-side
  /// items are kept (union by id). Order: local order first, then remote-only.
  static MergeStrategy keyedListMerge({
    String idField = 'id',
    MergeStrategy itemMerge = remoteWins,
    MergeDeletionPolicy onDelete = MergeDeletionPolicy.preferDelete,
  }) => _KeyedListMerge(idField, itemMerge, onDelete);

  /// Keep local list as-is.
  static const MergeStrategy listLocalWins = _LocalWins();

  /// Keep remote list as-is.
  static const MergeStrategy listRemoteWins = _RemoteWins();

  /// Entity-level deletion vs modification using a boolean flag on the parent
  /// maps (default field `deleted`). Does not invent a tombstone store —
  /// apps encode deletion in the payload they already pass to conflict.
  static MergeStrategy deletionAware({
    String deletedFlag = 'deleted',
    MergeDeletionPolicy policy = MergeDeletionPolicy.unresolved,
    MergeStrategy otherwise = threeWayDefaults,
  }) => _DeletionAware(deletedFlag, policy, otherwise);

  /// Default [threeWay] used by [deletionAware] (const-friendly alias).
  static const MergeStrategy threeWayDefaults = _ThreeWay(
    equalOrUnresolved,
    remoteWins,
  );

  /// Shallow map merge: keys from both; for shared keys use [onConflict].
  static MergeStrategy shallowMapMerge({
    MergeStrategy onConflict = remoteWins,
  }) => _ShallowMapMerge(onConflict);

  /// Deep map merge: recurse into nested maps; leaves use [onConflict].
  static MergeStrategy deepMapMerge({MergeStrategy onConflict = remoteWins}) =>
      _DeepMapMerge(onConflict);

  /// If values are deeply equal keep them; otherwise unresolved.
  static const MergeStrategy equalOrUnresolved = _EqualOrUnresolved();

  /// Custom callback. Return [FieldMergeOutcome.unresolved] to pause.
  static MergeStrategy custom(
    FieldMergeOutcome Function(
      dynamic local,
      dynamic remote,
      MergeFieldContext context,
    )
    merge, {
    String label = 'custom',
  }) => _Custom(merge, label);

  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  );
}

// ---- Built-ins ----------------------------------------------------------

final class _LocalWins extends MergeStrategy {
  const _LocalWins();

  @override
  String get label => 'localWins';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) => FieldMergeOutcome.value(mergeDeepCopy(local));
}

final class _RemoteWins extends MergeStrategy {
  const _RemoteWins();

  @override
  String get label => 'remoteWins';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) => FieldMergeOutcome.value(mergeDeepCopy(remote));
}

final class _PreferNonNull extends MergeStrategy {
  const _PreferNonNull();

  @override
  String get label => 'preferNonNull';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (local == null && remote == null) {
      return const FieldMergeOutcome.value(null);
    }
    if (local == null) return FieldMergeOutcome.value(mergeDeepCopy(remote));
    if (remote == null) return FieldMergeOutcome.value(mergeDeepCopy(local));
    if (mergeDeepEquals(local, remote)) {
      return FieldMergeOutcome.value(mergeDeepCopy(local));
    }
    return const FieldMergeOutcome.unresolved('Both sides non-null and differ');
  }
}

final class _PreferNonEmpty extends MergeStrategy {
  const _PreferNonEmpty();

  @override
  String get label => 'preferNonEmpty';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    final localEmpty = _isEmpty(local);
    final remoteEmpty = _isEmpty(remote);
    if (localEmpty && remoteEmpty) {
      return FieldMergeOutcome.value(mergeDeepCopy(local));
    }
    if (localEmpty) return FieldMergeOutcome.value(mergeDeepCopy(remote));
    if (remoteEmpty) return FieldMergeOutcome.value(mergeDeepCopy(local));
    if (mergeDeepEquals(local, remote)) {
      return FieldMergeOutcome.value(mergeDeepCopy(local));
    }
    return const FieldMergeOutcome.unresolved(
      'Both sides non-empty and differ',
    );
  }
}

final class _LatestTimestamp extends MergeStrategy {
  const _LatestTimestamp();

  @override
  String get label => 'latestTimestamp';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    final localTs = _parseTimestamp(local);
    final remoteTs = _parseTimestamp(remote);
    if (localTs == null && remoteTs == null) {
      return const FieldMergeOutcome.unresolved('No valid timestamps');
    }
    if (localTs == null) return FieldMergeOutcome.value(mergeDeepCopy(remote));
    if (remoteTs == null) return FieldMergeOutcome.value(mergeDeepCopy(local));
    return FieldMergeOutcome.value(
      mergeDeepCopy(localTs.isAfter(remoteTs) ? local : remote),
    );
  }
}

final class _LastWriteWins extends MergeStrategy {
  const _LastWriteWins(this.timestampField, this.tieBreak);

  final String timestampField;
  final MergeStrategy tieBreak;

  @override
  String get label => 'lastWriteWins($timestampField)';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    final localTs = _parseTimestamp(context.local[timestampField]);
    final remoteTs = _parseTimestamp(context.remote[timestampField]);
    if (localTs == null && remoteTs == null) {
      return tieBreak.merge(local, remote, context);
    }
    if (localTs == null) return FieldMergeOutcome.value(mergeDeepCopy(remote));
    if (remoteTs == null) return FieldMergeOutcome.value(mergeDeepCopy(local));
    if (localTs.isAtSameMomentAs(remoteTs)) {
      return tieBreak.merge(local, remote, context);
    }
    return FieldMergeOutcome.value(
      mergeDeepCopy(localTs.isAfter(remoteTs) ? local : remote),
    );
  }
}

final class _PreferLocalIfChanged extends MergeStrategy {
  const _PreferLocalIfChanged(this.otherwise);

  final MergeStrategy otherwise;

  @override
  String get label => 'preferLocalIfChanged';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    final baseMap = context.base;
    if (baseMap == null) {
      return otherwise.merge(local, remote, context);
    }
    final baseValue = FieldPath.tryRead(baseMap, context.path);
    if (!mergeDeepEquals(local, baseValue)) {
      return FieldMergeOutcome.value(mergeDeepCopy(local));
    }
    return otherwise.merge(local, remote, context);
  }
}

final class _ThreeWay extends MergeStrategy {
  const _ThreeWay(this.onConflict, this.fallback);

  final MergeStrategy onConflict;
  final MergeStrategy fallback;

  @override
  String get label => 'threeWay';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    final baseMap = context.base;
    if (baseMap == null) {
      return fallback.merge(local, remote, context);
    }

    final baseValue = FieldPath.contains(baseMap, context.path)
        ? FieldPath.tryRead(baseMap, context.path)
        : null;
    final localChanged = !mergeDeepEquals(local, baseValue);
    final remoteChanged = !mergeDeepEquals(remote, baseValue);

    if (!localChanged && !remoteChanged) {
      return FieldMergeOutcome.value(mergeDeepCopy(local));
    }
    if (localChanged && !remoteChanged) {
      return FieldMergeOutcome.value(mergeDeepCopy(local));
    }
    if (!localChanged && remoteChanged) {
      return FieldMergeOutcome.value(mergeDeepCopy(remote));
    }
    if (mergeDeepEquals(local, remote)) {
      return FieldMergeOutcome.value(mergeDeepCopy(local));
    }
    return onConflict.merge(local, remote, context);
  }
}

final class _ListUnion extends MergeStrategy {
  const _ListUnion();

  @override
  String get label => 'listUnion';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (local == null && remote == null) {
      return const FieldMergeOutcome.value(null);
    }
    if (local == null) return FieldMergeOutcome.value(mergeDeepCopy(remote));
    if (remote == null) return FieldMergeOutcome.value(mergeDeepCopy(local));
    if (local is! List || remote is! List) {
      return const FieldMergeOutcome.unresolved(
        'listUnion requires List values',
      );
    }
    final result = <dynamic>[];
    for (final item in local) {
      if (!result.any((e) => mergeDeepEquals(e, item))) {
        result.add(mergeDeepCopy(item));
      }
    }
    for (final item in remote) {
      if (!result.any((e) => mergeDeepEquals(e, item))) {
        result.add(mergeDeepCopy(item));
      }
    }
    return FieldMergeOutcome.value(result);
  }
}

final class _SetUnion extends MergeStrategy {
  const _SetUnion();

  @override
  String get label => 'setUnion';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    final union = const _ListUnion().merge(local, remote, context);
    if (union is! FieldMergeValue) return union;
    final list = union.value;
    if (list is! List) return union;
    final copied = List<dynamic>.from(list);
    if (copied.isNotEmpty && copied.every((e) => e is Comparable)) {
      try {
        copied.sort((a, b) => (a as Comparable).compareTo(b));
      } on Object {
        // Mixed comparable types — keep insertion order.
      }
    }
    return FieldMergeOutcome.value(copied);
  }
}

final class _ListThreeWay extends MergeStrategy {
  const _ListThreeWay(this.onDelete);

  final MergeDeletionPolicy onDelete;

  @override
  String get label => 'listThreeWay';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    final baseMap = context.base;
    if (baseMap == null) {
      return const _ListUnion().merge(local, remote, context);
    }
    final baseValue = FieldPath.tryRead(baseMap, context.path);
    if (local == null && remote == null) {
      return const FieldMergeOutcome.value(null);
    }
    if (local is! List || remote is! List || baseValue is! List) {
      return MergeStrategy.threeWay().merge(local, remote, context);
    }

    bool containsItem(List list, dynamic item) =>
        list.any((e) => mergeDeepEquals(e, item));

    final result = <dynamic>[];
    void addUnique(dynamic item) {
      if (!containsItem(result, item)) result.add(mergeDeepCopy(item));
    }

    // Items added locally or remotely (not in base).
    for (final item in local) {
      if (!containsItem(baseValue, item)) addUnique(item);
    }
    for (final item in remote) {
      if (!containsItem(baseValue, item)) addUnique(item);
    }

    // Items present in base: handle keep / delete / conflict.
    for (final item in baseValue) {
      final inLocal = containsItem(local, item);
      final inRemote = containsItem(remote, item);
      if (inLocal && inRemote) {
        addUnique(item);
        continue;
      }
      if (!inLocal && !inRemote) {
        // Deleted on both sides.
        continue;
      }
      // Deleted on one side, kept on the other.
      switch (onDelete) {
        case MergeDeletionPolicy.preferDelete:
          continue;
        case MergeDeletionPolicy.preferKeep:
          addUnique(item);
        case MergeDeletionPolicy.unresolved:
          return FieldMergeOutcome.unresolved(
            'List item deleted on one side and kept on the other',
          );
      }
    }

    return FieldMergeOutcome.value(result);
  }
}

final class _KeyedListMerge extends MergeStrategy {
  const _KeyedListMerge(this.idField, this.itemMerge, this.onDelete);

  final String idField;
  final MergeStrategy itemMerge;
  final MergeDeletionPolicy onDelete;

  @override
  String get label => 'keyedListMerge($idField)';

  Object? _idOf(dynamic item) {
    if (item is Map && item.containsKey(idField)) return item[idField];
    return null;
  }

  Map<Object?, Map<String, dynamic>> _index(List list) {
    final out = <Object?, Map<String, dynamic>>{};
    for (final item in list) {
      if (item is! Map) continue;
      final id = _idOf(item);
      if (id == null) continue;
      out[id] = Map<String, dynamic>.from(item);
    }
    return out;
  }

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (local == null && remote == null) {
      return const FieldMergeOutcome.value(null);
    }
    if (local == null) return FieldMergeOutcome.value(mergeDeepCopy(remote));
    if (remote == null) return FieldMergeOutcome.value(mergeDeepCopy(local));
    if (local is! List || remote is! List) {
      return const FieldMergeOutcome.unresolved(
        'keyedListMerge requires List values',
      );
    }

    final localIndex = _index(local);
    final remoteIndex = _index(remote);
    final baseList = context.base == null
        ? null
        : FieldPath.tryRead(context.base!, context.path);
    final baseIndex = baseList is List ? _index(baseList) : null;

    final orderedIds = <Object?>[];
    void track(Object? id) {
      if (id != null && !orderedIds.contains(id)) orderedIds.add(id);
    }

    for (final item in local) {
      track(_idOf(item));
    }
    for (final item in remote) {
      track(_idOf(item));
    }
    if (baseIndex != null) {
      for (final id in baseIndex.keys) {
        track(id);
      }
    }

    final result = <dynamic>[];
    for (final id in orderedIds) {
      final hasLocal = localIndex.containsKey(id);
      final hasRemote = remoteIndex.containsKey(id);
      final hasBase = baseIndex?.containsKey(id) ?? false;

      if (hasBase && !hasLocal && hasRemote) {
        switch (onDelete) {
          case MergeDeletionPolicy.preferDelete:
            continue;
          case MergeDeletionPolicy.preferKeep:
            result.add(mergeDeepCopy(remoteIndex[id]));
            continue;
          case MergeDeletionPolicy.unresolved:
            return FieldMergeOutcome.unresolved(
              'Keyed item "$id" deleted locally but present remotely',
            );
        }
      }
      if (hasBase && hasLocal && !hasRemote) {
        switch (onDelete) {
          case MergeDeletionPolicy.preferDelete:
            continue;
          case MergeDeletionPolicy.preferKeep:
            result.add(mergeDeepCopy(localIndex[id]));
            continue;
          case MergeDeletionPolicy.unresolved:
            return FieldMergeOutcome.unresolved(
              'Keyed item "$id" deleted remotely but present locally',
            );
        }
      }
      if (hasLocal && !hasRemote) {
        result.add(mergeDeepCopy(localIndex[id]));
        continue;
      }
      if (!hasLocal && hasRemote) {
        result.add(mergeDeepCopy(remoteIndex[id]));
        continue;
      }
      if (hasLocal && hasRemote) {
        final child = MergeFieldContext(
          path: context.path.isEmpty ? '$id' : '${context.path}[$id]',
          parent: context.parent,
        );
        final outcome = itemMerge.merge(localIndex[id], remoteIndex[id], child);
        switch (outcome) {
          case FieldMergeValue(:final value):
            result.add(value);
          case FieldMergeUnresolved():
            return outcome;
        }
      }
    }

    return FieldMergeOutcome.value(result);
  }
}

final class _DeletionAware extends MergeStrategy {
  const _DeletionAware(this.deletedFlag, this.policy, this.otherwise);

  final String deletedFlag;
  final MergeDeletionPolicy policy;
  final MergeStrategy otherwise;

  @override
  String get label => 'deletionAware($deletedFlag)';

  bool _isDeleted(Map<String, dynamic> map) {
    final value = map[deletedFlag];
    return value == true || value == 1 || value == 'true';
  }

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    final localDeleted = _isDeleted(context.local);
    final remoteDeleted = _isDeleted(context.remote);

    if (!localDeleted && !remoteDeleted) {
      return otherwise.merge(local, remote, context);
    }
    // Field-level outcome only — never replace a field with the whole entity.
    if (localDeleted && remoteDeleted) {
      return const FieldMergeOutcome.value(null);
    }
    if (localDeleted && !remoteDeleted) {
      return _resolveDeleteVsKeep(
        fieldIfDelete: null,
        fieldIfKeep: remote,
        deletedIsLocal: true,
      );
    }
    return _resolveDeleteVsKeep(
      fieldIfDelete: null,
      fieldIfKeep: local,
      deletedIsLocal: false,
    );
  }

  FieldMergeOutcome _resolveDeleteVsKeep({
    required dynamic fieldIfDelete,
    required dynamic fieldIfKeep,
    required bool deletedIsLocal,
  }) {
    switch (policy) {
      case MergeDeletionPolicy.preferDelete:
        return FieldMergeOutcome.value(mergeDeepCopy(fieldIfDelete));
      case MergeDeletionPolicy.preferKeep:
        return FieldMergeOutcome.value(mergeDeepCopy(fieldIfKeep));
      case MergeDeletionPolicy.unresolved:
        return FieldMergeOutcome.unresolved(
          deletedIsLocal
              ? 'Local deleted vs remote modified'
              : 'Remote deleted vs local modified',
        );
    }
  }
}

final class _ShallowMapMerge extends MergeStrategy {
  const _ShallowMapMerge(this.onConflict);

  final MergeStrategy onConflict;

  @override
  String get label => 'shallowMapMerge';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (local == null && remote == null) {
      return const FieldMergeOutcome.value(null);
    }
    if (local == null) return FieldMergeOutcome.value(mergeDeepCopy(remote));
    if (remote == null) return FieldMergeOutcome.value(mergeDeepCopy(local));
    if (local is! Map || remote is! Map) {
      return onConflict.merge(local, remote, context);
    }
    final localMap = Map<String, dynamic>.from(local);
    final remoteMap = Map<String, dynamic>.from(remote);
    // Deterministic key order: local keys first, then remote-only.
    final keys = <String>[
      ...localMap.keys.map((k) => k.toString()),
      for (final k in remoteMap.keys)
        if (!localMap.containsKey(k)) k.toString(),
    ];
    final out = <String, dynamic>{};
    for (final key in keys) {
      final hasLocal = localMap.containsKey(key);
      final hasRemote = remoteMap.containsKey(key);
      if (hasLocal && !hasRemote) {
        out[key] = mergeDeepCopy(localMap[key]);
        continue;
      }
      if (!hasLocal && hasRemote) {
        out[key] = mergeDeepCopy(remoteMap[key]);
        continue;
      }
      final child = MergeFieldContext(
        path: context.path.isEmpty ? key : '${context.path}.$key',
        parent: context.parent,
      );
      final outcome = onConflict.merge(localMap[key], remoteMap[key], child);
      switch (outcome) {
        case FieldMergeValue(:final value):
          out[key] = value;
        case FieldMergeUnresolved():
          return outcome;
      }
    }
    return FieldMergeOutcome.value(out);
  }
}

final class _DeepMapMerge extends MergeStrategy {
  const _DeepMapMerge(this.onConflict);

  final MergeStrategy onConflict;

  @override
  String get label => 'deepMapMerge';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (local == null && remote == null) {
      return const FieldMergeOutcome.value(null);
    }
    if (local == null) return FieldMergeOutcome.value(mergeDeepCopy(remote));
    if (remote == null) return FieldMergeOutcome.value(mergeDeepCopy(local));
    if (local is Map && remote is Map) {
      return _ShallowMapMerge(
        MergeStrategy.deepMapMerge(onConflict: onConflict),
      ).merge(local, remote, context);
    }
    return onConflict.merge(local, remote, context);
  }
}

final class _EqualOrUnresolved extends MergeStrategy {
  const _EqualOrUnresolved();

  @override
  String get label => 'equalOrUnresolved';

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (mergeDeepEquals(local, remote)) {
      return FieldMergeOutcome.value(mergeDeepCopy(local));
    }
    return const FieldMergeOutcome.unresolved('Values differ');
  }
}

final class _Custom extends MergeStrategy {
  const _Custom(this._merge, this._label);

  final FieldMergeOutcome Function(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  )
  _merge;

  final String _label;

  @override
  String get label => _label;

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) => _merge(local, remote, context);
}

// ---- helpers ------------------------------------------------------------

bool _isEmpty(dynamic value) {
  if (value == null) return true;
  if (value is String) return value.trim().isEmpty;
  if (value is Iterable) return value.isEmpty;
  if (value is Map) return value.isEmpty;
  return false;
}

DateTime? _parseTimestamp(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is int) {
    if (value > 100000000000) {
      return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
    }
    return DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true);
  }
  if (value is String) {
    return DateTime.tryParse(value);
  }
  return null;
}
