import 'package:meta/meta.dart';

import '../engine/field_path.dart';
import 'merge_equals.dart';

/// Classification of how a field differs across local / remote / optional base.
enum FieldChangeKind {
  /// Local, remote, and base (if any) all match.
  unchanged,

  /// Only local differs from base (or from remote when base is absent).
  localOnly,

  /// Only remote differs from base (or from local when base is absent).
  remoteOnly,

  /// Both sides differ from base (or from each other when base is absent).
  both,

  /// Present on one side only (key missing on the other).
  presenceMismatch,
}

/// Per-path change classification used for three-way merges and diagnostics.
@immutable
class FieldChange {
  const FieldChange({
    required this.path,
    required this.kind,
    this.localChangedFromBase = false,
    this.remoteChangedFromBase = false,
  });

  final String path;
  final FieldChangeKind kind;
  final bool localChangedFromBase;
  final bool remoteChangedFromBase;
}

/// Summary of field-level changes between [local], [remote], and optional [base].
@immutable
class MergeChangeSet {
  const MergeChangeSet({
    required this.fields,
    required this.localOnly,
    required this.remoteOnly,
    required this.both,
    required this.unchanged,
  });

  final List<FieldChange> fields;
  final List<String> localOnly;
  final List<String> remoteOnly;
  final List<String> both;
  final List<String> unchanged;

  /// Analyze top-level keys (and optional explicit [paths]).
  ///
  /// When [base] is null, two-way classification is used:
  /// equal → [FieldChangeKind.unchanged], unequal → [FieldChangeKind.both]
  /// (unless a key exists on only one side → [FieldChangeKind.presenceMismatch]).
  factory MergeChangeSet.analyze(
    Map<String, dynamic> local,
    Map<String, dynamic> remote, {
    Map<String, dynamic>? base,
    Iterable<String>? paths,
  }) {
    final keys = <String>{
      ...?paths,
      ...local.keys,
      ...remote.keys,
      if (base != null) ...base.keys,
    };

    final fields = <FieldChange>[];
    final localOnly = <String>[];
    final remoteOnly = <String>[];
    final both = <String>[];
    final unchanged = <String>[];

    for (final path in keys) {
      final hasLocal = FieldPath.contains(local, path);
      final hasRemote = FieldPath.contains(remote, path);
      final localValue = hasLocal ? FieldPath.tryRead(local, path) : null;
      final remoteValue = hasRemote ? FieldPath.tryRead(remote, path) : null;

      if (base == null) {
        if (!hasLocal && !hasRemote) continue;
        if (hasLocal != hasRemote) {
          fields.add(
            FieldChange(path: path, kind: FieldChangeKind.presenceMismatch),
          );
          both.add(path);
          continue;
        }
        if (mergeDeepEquals(localValue, remoteValue)) {
          fields.add(FieldChange(path: path, kind: FieldChangeKind.unchanged));
          unchanged.add(path);
        } else {
          fields.add(FieldChange(path: path, kind: FieldChangeKind.both));
          both.add(path);
        }
        continue;
      }

      final hasBase = FieldPath.contains(base, path);
      final baseValue = hasBase ? FieldPath.tryRead(base, path) : null;
      final localChanged =
          !mergeDeepEquals(localValue, baseValue) || hasLocal != hasBase;
      final remoteChanged =
          !mergeDeepEquals(remoteValue, baseValue) || hasRemote != hasBase;

      late final FieldChangeKind kind;
      if (!localChanged && !remoteChanged) {
        kind = FieldChangeKind.unchanged;
        unchanged.add(path);
      } else if (localChanged && !remoteChanged) {
        kind = FieldChangeKind.localOnly;
        localOnly.add(path);
      } else if (!localChanged && remoteChanged) {
        kind = FieldChangeKind.remoteOnly;
        remoteOnly.add(path);
      } else if (mergeDeepEquals(localValue, remoteValue) &&
          hasLocal == hasRemote) {
        // Both changed the same way.
        kind = FieldChangeKind.unchanged;
        unchanged.add(path);
      } else {
        kind = FieldChangeKind.both;
        both.add(path);
      }

      fields.add(
        FieldChange(
          path: path,
          kind: kind,
          localChangedFromBase: localChanged,
          remoteChangedFromBase: remoteChanged,
        ),
      );
    }

    return MergeChangeSet(
      fields: List.unmodifiable(fields),
      localOnly: List.unmodifiable(localOnly),
      remoteOnly: List.unmodifiable(remoteOnly),
      both: List.unmodifiable(both),
      unchanged: List.unmodifiable(unchanged),
    );
  }
}
