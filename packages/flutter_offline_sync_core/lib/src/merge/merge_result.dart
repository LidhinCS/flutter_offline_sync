import 'package:meta/meta.dart';

/// Outcome of applying a [MergePolicy].
sealed class MergeResult {
  const MergeResult();

  /// Merge produced a success-shaped map safe to pass to
  /// [SyncEngine.resolveConflict].
  const factory MergeResult.resolved(Map<String, dynamic> value) =
      MergeResolved;

  /// One or more fields could not be merged safely. Do not call
  /// [SyncEngine.resolveConflict] with a partial guess — keep the job
  /// conflicted and surface [unresolvedPaths] in UI.
  const factory MergeResult.unresolved({
    required List<String> unresolvedPaths,
    Map<String, dynamic>? partial,
    String? message,
  }) = MergeUnresolved;

  bool get isResolved => this is MergeResolved;
  bool get isUnresolved => this is MergeUnresolved;
}

@immutable
final class MergeResolved extends MergeResult {
  const MergeResolved(this.value);

  /// Merged map in the shape expected as step **output**.
  final Map<String, dynamic> value;
}

@immutable
final class MergeUnresolved extends MergeResult {
  const MergeUnresolved({
    required this.unresolvedPaths,
    this.partial,
    this.message,
  });

  /// Dot paths that could not be decided.
  final List<String> unresolvedPaths;

  /// Optional best-effort partial merge (for inspection only).
  final Map<String, dynamic>? partial;

  final String? message;
}
