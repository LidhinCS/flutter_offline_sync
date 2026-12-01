import 'package:meta/meta.dart';

import '../engine/field_path.dart';
import 'merge_context.dart';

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

  /// Prefer the local/client value.
  static const MergeStrategy localWins = _LocalWins();

  /// Prefer the remote/server value.
  static const MergeStrategy remoteWins = _RemoteWins();

  /// Prefer whichever side is non-null; if both non-null and unequal →
  /// unresolved unless [preferWhenBoth] is set.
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

  /// List/set-like union for [List] values (dedupe with `==`). Non-lists →
  /// unresolved.
  static const MergeStrategy listUnion = _ListUnion();

  /// Append remote list items onto local, skipping duplicates (`==` /
  /// deep-equals). Alias of [listUnion] with explicit naming.
  static const MergeStrategy listAppendUnique = _ListUnion();

  /// Keep local list as-is.
  static const MergeStrategy listLocalWins = _LocalWins();

  /// Keep remote list as-is.
  static const MergeStrategy listRemoteWins = _RemoteWins();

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
    merge,
  ) => _Custom(merge);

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
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) => FieldMergeOutcome.value(local);
}

final class _RemoteWins extends MergeStrategy {
  const _RemoteWins();

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) => FieldMergeOutcome.value(remote);
}

final class _PreferNonNull extends MergeStrategy {
  const _PreferNonNull();

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (local == null && remote == null) {
      return const FieldMergeOutcome.value(null);
    }
    if (local == null) return FieldMergeOutcome.value(remote);
    if (remote == null) return FieldMergeOutcome.value(local);
    if (_deepEquals(local, remote)) return FieldMergeOutcome.value(local);
    return const FieldMergeOutcome.unresolved('Both sides non-null and differ');
  }
}

final class _PreferNonEmpty extends MergeStrategy {
  const _PreferNonEmpty();

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    final localEmpty = _isEmpty(local);
    final remoteEmpty = _isEmpty(remote);
    if (localEmpty && remoteEmpty) {
      return FieldMergeOutcome.value(local);
    }
    if (localEmpty) return FieldMergeOutcome.value(remote);
    if (remoteEmpty) return FieldMergeOutcome.value(local);
    if (_deepEquals(local, remote)) return FieldMergeOutcome.value(local);
    return const FieldMergeOutcome.unresolved(
      'Both sides non-empty and differ',
    );
  }
}

final class _LatestTimestamp extends MergeStrategy {
  const _LatestTimestamp();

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
    if (localTs == null) return FieldMergeOutcome.value(remote);
    if (remoteTs == null) return FieldMergeOutcome.value(local);
    return FieldMergeOutcome.value(localTs.isAfter(remoteTs) ? local : remote);
  }
}

final class _LastWriteWins extends MergeStrategy {
  const _LastWriteWins(this.timestampField, this.tieBreak);

  final String timestampField;
  final MergeStrategy tieBreak;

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
    if (localTs == null) return FieldMergeOutcome.value(remote);
    if (remoteTs == null) return FieldMergeOutcome.value(local);
    if (localTs.isAtSameMomentAs(remoteTs)) {
      return tieBreak.merge(local, remote, context);
    }
    return FieldMergeOutcome.value(localTs.isAfter(remoteTs) ? local : remote);
  }
}

final class _PreferLocalIfChanged extends MergeStrategy {
  const _PreferLocalIfChanged(this.otherwise);

  final MergeStrategy otherwise;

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
    if (!_deepEquals(local, baseValue)) {
      return FieldMergeOutcome.value(local);
    }
    return otherwise.merge(local, remote, context);
  }
}

final class _ListUnion extends MergeStrategy {
  const _ListUnion();

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (local == null && remote == null) {
      return const FieldMergeOutcome.value(null);
    }
    if (local == null) return FieldMergeOutcome.value(remote);
    if (remote == null) return FieldMergeOutcome.value(local);
    if (local is! List || remote is! List) {
      return const FieldMergeOutcome.unresolved(
        'listUnion requires List values',
      );
    }
    final result = <dynamic>[];
    for (final item in local) {
      if (!result.any((e) => _deepEquals(e, item))) result.add(item);
    }
    for (final item in remote) {
      if (!result.any((e) => _deepEquals(e, item))) result.add(item);
    }
    return FieldMergeOutcome.value(result);
  }
}

final class _ShallowMapMerge extends MergeStrategy {
  const _ShallowMapMerge(this.onConflict);

  final MergeStrategy onConflict;

  @override
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (local == null && remote == null) {
      return const FieldMergeOutcome.value(null);
    }
    if (local == null) return FieldMergeOutcome.value(remote);
    if (remote == null) return FieldMergeOutcome.value(local);
    if (local is! Map || remote is! Map) {
      return onConflict.merge(local, remote, context);
    }
    final localMap = Map<String, dynamic>.from(local);
    final remoteMap = Map<String, dynamic>.from(remote);
    final keys = {...localMap.keys, ...remoteMap.keys};
    final out = <String, dynamic>{};
    for (final key in keys) {
      final hasLocal = localMap.containsKey(key);
      final hasRemote = remoteMap.containsKey(key);
      if (hasLocal && !hasRemote) {
        out[key] = localMap[key];
        continue;
      }
      if (!hasLocal && hasRemote) {
        out[key] = remoteMap[key];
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
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (local == null && remote == null) {
      return const FieldMergeOutcome.value(null);
    }
    if (local == null) return FieldMergeOutcome.value(remote);
    if (remote == null) return FieldMergeOutcome.value(local);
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
  FieldMergeOutcome merge(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  ) {
    if (_deepEquals(local, remote)) return FieldMergeOutcome.value(local);
    return const FieldMergeOutcome.unresolved('Values differ');
  }
}

final class _Custom extends MergeStrategy {
  const _Custom(this._merge);

  final FieldMergeOutcome Function(
    dynamic local,
    dynamic remote,
    MergeFieldContext context,
  )
  _merge;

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
    // Heuristic: treat large values as millis.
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

bool _deepEquals(dynamic a, dynamic b) {
  if (identical(a, b)) return true;
  if (a == b) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
    }
    return true;
  }
  return false;
}
