# Merge Policies & Conflict Resolution

Reusable, map-based merge policies for push conflicts in `flutter_offline_sync_core`.

Policies are **opt-in**. Existing apps that call `SyncEngine.resolveConflict` manually keep working unchanged.

## What conflicts are

A push step returns `SyncStepResult.conflict(serverState)` when the server rejects an optimistic write (typically HTTP 409) and you want the job to **pause** instead of retrying.

The engine:

1. Stores `serverState` on the step as `conflictData`
2. Marks the job `JobStatus.conflict`
3. Skips that job on later `syncAll` passes until you resolve it

Default resolution is still manual: show UI, then call `resolveConflict` with the map that becomes the step’s success **output**.

## When merge policies are useful

Use a [MergePolicy](/packages/flutter_offline_sync_core) when the same model is conflicted often and the rules are stable, for example:

- Prefer local edits for free-text fields
- Prefer remote for server-owned status
- Union tags / cart line ids
- Pick the newer `updatedAt`

Policies operate on **JSON-like maps** (`Map<String, dynamic>`), matching step `input`, `conflictData`, and `output`. Convert models with `toJson` / `fromJson` at the edges — no Freezed or ORM requirement.

## Default conflict-resolution behavior

Without a policy:

```dart
return SyncStepResult.conflict({'title': serverTitle, 'id': id});

// Later, after the user decides:
await engine.resolveConflict(jobId, 'updateNote', {
  'title': chosenTitle,
  'id': id,
});
```

Unresolved conflicts are never auto-cleared. That is intentional — silent retries must not overwrite either side.

## Defining a reusable policy

```dart
final noteMergePolicy = MergePolicy(
  id: 'note',       // optional diagnostics
  version: '1',
  rules: {
    'title': MergeStrategy.localWins,
    'body': MergeStrategy.localWins,
    'pinned': MergeStrategy.remoteWins,
    'tags': MergeStrategy.listThreeWay(),
    'updatedAt': MergeStrategy.latestTimestamp,
    'author.email': MergeStrategy.remoteWins,
  },
  fallback: MergeStrategy.threeWay(), // independent edits auto-merge when base is set
  base: MergeBase.remote,             // seed output before applying rules
);
```

Reuse the same instance for every conflict of that shape:

```dart
final result = await engine.resolveConflictWithPolicy(
  jobId,
  'updateNote',
  noteMergePolicy,
);

switch (result) {
  case MergeResolved(:final value, :final report):
    // Applied; inspect report.strategiesApplied / report.changes if needed.
  case MergeUnresolved(:final unresolvedPaths, :final report):
    // Keep the job conflicted; show UI for unresolvedPaths.
  case MergeFailed(:final message, :final error):
    // Validation or strategy exception — job unchanged.
}
```

Preview without mutating the DB:

```dart
final preview = await engine.previewConflictMerge(
  jobId,
  'updateNote',
  noteMergePolicy,
);
```

By default, **local** is the step’s stored `input` and **remote** is `conflictData`. Pass `local:` if your App DB draft is the source of truth.

## Built-in strategies

### Scalars

| Strategy | Behavior |
| --- | --- |
| `localWins` | Keep local |
| `remoteWins` | Keep remote |
| `preferNonNull` | Prefer the non-null side; both non-null and different → unresolved |
| `preferNonEmpty` | Prefer non-empty string/collection; both non-empty and different → unresolved |
| `latestTimestamp` | Compare the field values as timestamps; keep the later value |
| `lastWriteWins()` | Compare a sibling timestamp field (default `updatedAt`) on the parent maps; keep this field from the newer side |
| `preferLocalIfChanged()` | If `MergeContext.base` is set and local ≠ base at this path, keep local; else use `otherwise` (default remote) |
| `threeWay()` | Auto-merge non-conflicting edits vs base; same-field conflicts use `onConflict` (default unresolved). No base → two-way `fallback` |
| `deletionAware()` | Reads a `deleted` flag on parent maps; configurable delete-vs-modify policy |
| `equalOrUnresolved` | Keep if equal; else unresolved |
| `custom(...)` | Your callback |

Timestamps accept `DateTime`, ISO-8601 `String`, or `int` epoch (seconds or millis heuristic).

### Collections

| Strategy | Behavior |
| --- | --- |
| `listUnion` / `listAppendUnique` | Deduped union (no deletion semantics) |
| `setUnion` | Union + sort when elements are mutually `Comparable` |
| `listThreeWay()` | Deletion-aware list merge when base exists; delete-vs-keep via `MergeDeletionPolicy` |
| `keyedListMerge()` | Merge list-of-maps by `id` (configurable); item merge + deletion policy |
| `listLocalWins` / `listRemoteWins` | Explicit whole-list replacement |

Do **not** use naive `listUnion` for ordered playlists or when removals must stick — use `listThreeWay` / `keyedListMerge` / local|remote wins instead.

### Maps / nested JSON

| Strategy | Behavior |
| --- | --- |
| `shallowMapMerge()` | Merge one level of keys; shared keys use `onConflict` |
| `deepMapMerge()` | Recurse into nested maps; leaves use `onConflict` |

You can also declare **field rules** with nested paths (preferred for policies):

```dart
rules: {
  'profile.name': MergeStrategy.localWins,
  'profile.email': MergeStrategy.remoteWins,
  'settings.notifications': MergeStrategy.localWins,
}
```

Nested writes only update the leaf path — sibling keys under the same parent are preserved when you seed with `MergeBase.local` or `MergeBase.remote`.

## Field-level & nested merging

Each entry in `rules` is a dot path → strategy. Paths not listed are handled by `fallback` when `applyFallbackToUnspecified` is `true` (default). Nested rule keys (e.g. `profile.email`) also count as covering the top-level `profile` key for fallback purposes, so the whole `profile` map is not overwritten by fallback.

```dart
MergePolicy(
  rules: {'title': MergeStrategy.localWins},
  applyFallbackToUnspecified: false, // only `title` is written
  base: MergeBase.empty,
);
```

## Custom strategies

```dart
final qtyStrategy = MergeStrategy.custom((local, remote, context) {
  final a = (local as num?) ?? 0;
  final b = (remote as num?) ?? 0;
  return FieldMergeOutcome.value(a + b); // e.g. cart quantity
});

final cartPolicy = MergePolicy(
  rules: {
    'items': MergeStrategy.listUnion,
    'quantity': qtyStrategy,
  },
);
```

`MergeFieldContext` exposes `path`, `local` / `remote` / `base` maps, and optional metadata from `MergeContext`. Return `FieldMergeOutcome.unresolved('reason')` when you cannot decide safely.

## Three-way merge & change detection

The sync engine does **not** store base snapshots. If your app already keeps a last-synced copy, pass it as `MergeContext.base`:

```dart
policy.apply(MergeContext(
  local: draftJson,
  remote: conflictData,
  base: lastSyncedJson, // optional
));
```

- `MergeStrategy.threeWay()` merges independent field edits automatically
- `MergeChangeSet.analyze(local, remote, base: ...)` classifies `localOnly` / `remoteOnly` / `both` / `unchanged`
- Without base, three-way falls back to two-way (`fallback` / `onConflict`)
- `useThreeWayWhenBaseAvailable: true` upgrades the policy fallback to three-way when base is present

## Fallback & precedence

```dart
MergePolicy(
  rules: {
    'title': MergeStrategy.localWins,
  },
  fallback: MergeStrategy.remoteWins,
);
```

Deterministic precedence:

1. Exact path match in `rules`
2. Else effective fallback for uncovered top-level keys (`applyFallbackToUnspecified`)
3. A top-level key is covered if any rule is `key` or `key.*`
4. Paths are applied in sorted order for stable results
5. Strategy exception or invalid config → `MergeFailed` (never a silent destructive fallback)

## Results, validation, observability

`MergeResult` is sealed: `MergeResolved` | `MergeUnresolved` | `MergeFailed`.

Each successful apply attaches a `MergeReport` with resolved/unresolved paths, strategy labels, optional `MergeChangeSet`, and optional `policyId` / `policyVersion`.

```dart
policy.validate(); // List<String> issues
policy.apply(ctx); // returns MergeFailed on invalid config (or throws if throwOnInvalid)
```

Optional `MergeObserver` / `CallbackMergeObserver` hooks: started, conflict detected, completed, resolved, unresolved, failed. Events expose paths/labels — not full payloads — so logging stays safe by default.

## Unresolved conflicts

`resolveConflictWithPolicy` only calls `resolveConflict` when the result is `MergeResolved`. Partial maps on `MergeUnresolved.partial` are for inspection/UI only.

Recommended UX:

1. Preview or apply policy
2. If unresolved, show both versions + list of `unresolvedPaths`
3. Let the user pick, then `resolveConflict` with the final map
4. Downstream steps resume as usual

## Real-world examples

### User profile

```dart
final profilePolicy = MergePolicy(
  rules: {
    'displayName': MergeStrategy.localWins,
    'bio': MergeStrategy.preferNonEmpty,
    'avatarUrl': MergeStrategy.remoteWins,
    'email': MergeStrategy.remoteWins,
    'updatedAt': MergeStrategy.latestTimestamp,
  },
);
```

### Todo / task

```dart
final todoPolicy = MergePolicy(
  rules: {
    'title': MergeStrategy.localWins,
    'completed': MergeStrategy.remoteWins,
    'tags': MergeStrategy.listUnion,
    'updatedAt': MergeStrategy.latestTimestamp,
  },
);
```

### Shopping cart

```dart
final cartPolicy = MergePolicy(
  rules: {
    'items': MergeStrategy.keyedListMerge(
      itemMerge: MergeStrategy.shallowMapMerge(
        onConflict: MergeStrategy.localWins,
      ),
    ),
    'couponCode': MergeStrategy.preferNonNull,
    'total': MergeStrategy.remoteWins, // server is authoritative
  },
  fallback: MergeStrategy.remoteWins,
);
```

### Offline form editing

```dart
final formPolicy = MergePolicy(
  rules: {
    'answers': MergeStrategy.deepMapMerge(
      onConflict: MergeStrategy.preferLocalIfChanged(),
    ),
  },
);

// Provide base = last known synced snapshot when available:
policy.apply(MergeContext(
  local: localDraft,
  remote: serverForm,
  base: lastSynced,
));
```

### Nested settings

```dart
final settingsPolicy = MergePolicy(
  rules: {
    'theme': MergeStrategy.localWins,
    'notifications.email': MergeStrategy.localWins,
    'notifications.push': MergeStrategy.remoteWins,
    'featureFlags': MergeStrategy.shallowMapMerge(
      onConflict: MergeStrategy.remoteWins,
    ),
  },
  base: MergeBase.local,
  applyFallbackToUnspecified: false,
);
```

## Best practices

- Keep policies **pure** and reusable; put App DB / network I/O outside
- Prefer explicit field rules over a single deep merge of the whole document
- Use `equalOrUnresolved` or `custom` for money, inventory, or identity fields
- Pass `base` only when you actually stored a common ancestor
- Never call `resolveConflict` with a guessed partial merge
- Treat step **output** shape as what dependents and your handler contract expect

## Limitations

- Policies are map-based, not generic `MergePolicy<T>` — wrap models at the boundary
- The engine does not persist base snapshots — your app must supply `MergeContext.base`
- No built-in tombstone table: encode deletion in payloads (`deleted: true`) and use `deletionAware` / list three-way / keyed delete policies
- `lastWriteWins` reads a **top-level** sibling timestamp on the entity maps
- Deep merge does not detect cycles; avoid cyclic map graphs
- Large collections use O(n²) deep-equality dedupe — fine for typical tag lists, not huge arrays
- Custom strategies that mutate inputs are unsupported; built-ins deep-copy results

## Related

- [Push (write queue)](/guide/push) — conflict lifecycle
- [flutter_offline_sync_core](/packages/flutter_offline_sync_core) — package overview
- [Core concepts](/guide/core-concepts)
