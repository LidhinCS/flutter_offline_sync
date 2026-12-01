import 'merge_context.dart';
import 'merge_result.dart';

/// Optional lifecycle hooks for merge diagnostics.
///
/// Implementations must not assume payloads are attached to events — only
/// paths, labels, and status. Override selectively; defaults are no-ops.
abstract class MergeObserver {
  const MergeObserver();

  void onMergeStarted(MergeContext context, {String? policyId}) {}

  void onConflictDetected(MergeContext context, {List<String>? paths}) {}

  void onMergeCompleted(MergeResult result) {}

  void onConflictResolved(MergeResolved result) {}

  void onConflictUnresolved(MergeUnresolved result) {}

  void onMergeFailed(MergeFailed result) {}
}

/// Functional adapter when you only need a subset of callbacks.
final class CallbackMergeObserver extends MergeObserver {
  const CallbackMergeObserver({
    this.started,
    this.conflictDetected,
    this.completed,
    this.resolved,
    this.unresolved,
    this.failed,
  });

  final void Function(MergeContext context, {String? policyId})? started;
  final void Function(MergeContext context, {List<String>? paths})?
  conflictDetected;
  final void Function(MergeResult result)? completed;
  final void Function(MergeResolved result)? resolved;
  final void Function(MergeUnresolved result)? unresolved;
  final void Function(MergeFailed result)? failed;

  @override
  void onMergeStarted(MergeContext context, {String? policyId}) =>
      started?.call(context, policyId: policyId);

  @override
  void onConflictDetected(MergeContext context, {List<String>? paths}) =>
      conflictDetected?.call(context, paths: paths);

  @override
  void onMergeCompleted(MergeResult result) => completed?.call(result);

  @override
  void onConflictResolved(MergeResolved result) => resolved?.call(result);

  @override
  void onConflictUnresolved(MergeUnresolved result) => unresolved?.call(result);

  @override
  void onMergeFailed(MergeFailed result) => failed?.call(result);
}
