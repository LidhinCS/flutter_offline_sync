## 0.1.3

### Features

- **Merge policies**: reusable, map-based field-level conflict merging
  (`MergePolicy`, `MergeStrategy`, `MergeContext`, `MergeResult`)
- Built-in strategies: local/remote wins, prefer non-null/non-empty,
  latest timestamp, last-write-wins (sibling `updatedAt`), prefer-local-if-changed,
  three-way auto-merge, deletion-aware fields, list union / set union /
  list three-way / keyed list merge, shallow/deep map merge, custom
- `MergeChangeSet` change detection; `MergeReport` metadata on results;
  optional policy `id` / `version`; `MergeObserver` lifecycle hooks;
  `validate()` / `MergeFailed` for safe failure handling
- Nested dot-path rules (e.g. `profile.email`) via `FieldPath`
- Opt-in engine helpers: `previewConflictMerge`, `resolveConflictWithPolicy`
  (existing `resolveConflict` unchanged)

## 0.1.2

### Fixes

- Prefer initializing formals in `SyncEngine` / `JobBuilder` constructors
- Remove unnecessary library name

## 0.1.1

### Fixes

- Shorten pubspec description to meet pub.dev limits
- Correct homepage / documentation URLs (`lidhincs.github.io`)
- Remove obsolete `sqlite3_flutter_libs` dependency (use `sqlite3` 3.x)
- Raise `drift` / `drift_dev` lower bound to `^2.35.3` for generated manager APIs

## 0.1.0

Initial public release.

### Features

- Job/Step write queue with `SyncEngine` and Drift-backed `SyncDatabase`
- `JobBuilder` for enqueueing multi-step DAGs (`dependsOn`, cross-job deps)
- Partial retry: successful steps keep output; only failed steps re-run
- Conflict handling via `SyncStepResult.conflict` + `resolveConflict`
- `syncAll` auto-requeues retryable failed jobs (respects retry budget / backoff)
- `isSyncing` / `isSyncingStream` for foreground busy UI
- Interrupted-work recovery (`recoverInterruptedWork`) for stuck `running` rows
- Cross-isolate DB lock + coalescing concurrent `syncAll` calls
- `pruneCompletedJobs` to bound history of success/cancelled jobs
- Free-form job `meta` for UI labels

### Notes

- Requires Drift codegen artifacts (`lib/src/db/database.g.dart` is included)
