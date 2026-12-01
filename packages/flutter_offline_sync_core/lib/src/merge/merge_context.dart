import 'package:meta/meta.dart';

/// Inputs available when merging a local (client) payload with a remote
/// (server) conflict payload.
///
/// Typical wiring for a conflicted sync step:
/// - [local] ← decoded step `input` (and/or your App DB draft)
/// - [remote] ← decoded step `conflictData` from [SyncStepResult.conflict]
/// - [base] ← optional common ancestor if your app stored one (not required)
@immutable
class MergeContext {
  const MergeContext({
    required this.local,
    required this.remote,
    this.base,
    this.stepKey,
    this.taskType,
    this.idempotencyKey,
    this.metadata = const {},
  });

  /// Client / local version (often the step input or an App DB snapshot).
  final Map<String, dynamic> local;

  /// Server version from [SyncStepResult.conflict]'s `serverState`.
  final Map<String, dynamic> remote;

  /// Optional three-way base snapshot. Built-in strategies ignore this unless
  /// a custom strategy uses it.
  final Map<String, dynamic>? base;

  final String? stepKey;
  final String? taskType;
  final String? idempotencyKey;

  /// Free-form extras (e.g. UI labels, entity id).
  final Map<String, dynamic> metadata;
}

/// Per-field context passed to [MergeStrategy] implementations.
@immutable
class MergeFieldContext {
  const MergeFieldContext({required this.path, required this.parent});

  /// Dot path being merged (e.g. `profile.email`).
  final String path;

  /// Full merge context for the entity.
  final MergeContext parent;

  Map<String, dynamic> get local => parent.local;
  Map<String, dynamic> get remote => parent.remote;
  Map<String, dynamic>? get base => parent.base;
}
