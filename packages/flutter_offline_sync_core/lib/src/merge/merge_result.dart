import 'package:meta/meta.dart';

import 'merge_change_set.dart';

/// Outcome of applying a [MergePolicy].
sealed class MergeResult {
  const MergeResult();

  /// Merge produced a success-shaped map safe to pass to
  /// [SyncEngine.resolveConflict].
  const factory MergeResult.resolved(
    Map<String, dynamic> value, {
    MergeReport report,
  }) = MergeResolved;

  /// One or more fields could not be merged safely. Do not call
  /// [SyncEngine.resolveConflict] with a partial guess — keep the job
  /// conflicted and surface unresolved paths in UI.
  const factory MergeResult.unresolved({
    required List<String> unresolvedPaths,
    Map<String, dynamic>? partial,
    String? message,
    MergeReport? report,
  }) = MergeUnresolved;

  /// Strategy threw or validation failed; nothing was applied to the job.
  const factory MergeResult.failed({
    required String message,
    Object? error,
    MergeReport? report,
  }) = MergeFailed;

  bool get isResolved => this is MergeResolved;
  bool get isUnresolved => this is MergeUnresolved;
  bool get isFailed => this is MergeFailed;

  /// Diagnostics when present (always set by [MergePolicy.apply]).
  MergeReport? get report;
}

@immutable
final class MergeResolved extends MergeResult {
  const MergeResolved(this.value, {this.report = const MergeReport()});

  /// Merged map in the shape expected as step **output**.
  final Map<String, dynamic> value;

  @override
  final MergeReport report;
}

@immutable
final class MergeUnresolved extends MergeResult {
  const MergeUnresolved({
    required this.unresolvedPaths,
    this.partial,
    this.message,
    this.report,
  });

  /// Dot paths that could not be decided.
  final List<String> unresolvedPaths;

  /// Optional best-effort partial merge (for inspection only).
  final Map<String, dynamic>? partial;

  final String? message;

  @override
  final MergeReport? report;
}

@immutable
final class MergeFailed extends MergeResult {
  const MergeFailed({required this.message, this.error, this.report});

  final String message;
  final Object? error;

  @override
  final MergeReport? report;
}

/// Metadata describing how a merge was produced.
///
/// Payloads are not included — only paths and strategy labels — so observers
/// can log safely by default.
@immutable
class MergeReport {
  const MergeReport({
    this.resolvedPaths = const [],
    this.unresolvedPaths = const [],
    this.strategiesApplied = const {},
    this.changes,
    this.policyId,
    this.policyVersion,
    this.message,
  });

  /// Paths successfully written.
  final List<String> resolvedPaths;

  /// Paths that remained unresolved (may duplicate [MergeUnresolved]).
  final List<String> unresolvedPaths;

  /// path → strategy label (e.g. `localWins`, `threeWay`).
  final Map<String, String> strategiesApplied;

  /// Optional change classification when a base (or two-way compare) was used.
  final MergeChangeSet? changes;

  final String? policyId;
  final String? policyVersion;
  final String? message;
}
