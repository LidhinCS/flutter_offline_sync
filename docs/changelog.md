# Changelog

Aggregated release notes. Per-package details live in each package’s `CHANGELOG.md` on [pub.dev](https://pub.dev).

## 0.1.3 — 2026-12-01

Merge policies for push conflicts, plus suite version alignment.

| Package | Version | pub.dev |
| --- | --- | --- |
| `flutter_offline_sync_plus` | 0.1.3 | [flutter_offline_sync_plus](https://pub.dev/packages/flutter_offline_sync_plus) |
| `flutter_offline_sync_core` | 0.1.3 | [flutter_offline_sync_core](https://pub.dev/packages/flutter_offline_sync_core) |
| `flutter_offline_sync_push` | 0.1.3 | [flutter_offline_sync_push](https://pub.dev/packages/flutter_offline_sync_push) |
| `flutter_offline_sync_pull` | 0.1.3 | [flutter_offline_sync_pull](https://pub.dev/packages/flutter_offline_sync_pull) |
| `flutter_offline_sync_pull_flutter` | 0.1.3 | [flutter_offline_sync_pull_flutter](https://pub.dev/packages/flutter_offline_sync_pull_flutter) |
| `flutter_offline_sync_ui` | 0.1.3 | [flutter_offline_sync_ui](https://pub.dev/packages/flutter_offline_sync_ui) |

### Highlights

- **Merge policies** in `flutter_offline_sync_core`: field-level / nested rules,
  three-way merge (optional base snapshot), keyed & deletion-aware collections,
  `MergeReport`, validation, optional observers
- Opt-in `previewConflictMerge` / `resolveConflictWithPolicy` — existing
  `resolveConflict` unchanged
- Guide: [Merge policies & conflict resolution](/guide/merge-policies)
- `flutter_offline_sync_ui`: restore `package:flutter/material.dart` (fix
  Material type mismatch with `material_ui`)
- Push / plus / pull packages aligned to `^0.1.3`

## 0.1.2 — 2026-11-29

Adds the convenience meta package and keeps the suite aligned.

| Package | Version | pub.dev |
| --- | --- | --- |
| `flutter_offline_sync_plus` | 0.1.2 | [flutter_offline_sync_plus](https://pub.dev/packages/flutter_offline_sync_plus) |
| `flutter_offline_sync_core` | 0.1.2 | [flutter_offline_sync_core](https://pub.dev/packages/flutter_offline_sync_core) |
| `flutter_offline_sync_push` | 0.1.2 | [flutter_offline_sync_push](https://pub.dev/packages/flutter_offline_sync_push) |
| `flutter_offline_sync_pull` | 0.1.2 | [flutter_offline_sync_pull](https://pub.dev/packages/flutter_offline_sync_pull) |
| `flutter_offline_sync_pull_flutter` | 0.1.2 | [flutter_offline_sync_pull_flutter](https://pub.dev/packages/flutter_offline_sync_pull_flutter) |
| `flutter_offline_sync_ui` | 0.1.2 | [flutter_offline_sync_ui](https://pub.dev/packages/flutter_offline_sync_ui) |

### Highlights

- New **`flutter_offline_sync_plus`** meta package (re-exports push + pull Flutter + UI)
- Fix homepage / documentation URLs (`lidhincs.github.io`)
- Shorten long pubspec descriptions
- Drop obsolete `sqlite3_flutter_libs`; keep `sqlite3` 3.x
- Raise Drift lower bound to `^2.35.3` for pub lower-bound analysis
- Migrate `flutter_offline_sync_ui` to `package:material_ui` (Flutter `>=3.47`)
- Clean up analyzer infos (initializing formals, unnecessary library names)

## 0.1.1 — 2026-11-27

`flutter_offline_sync_core` only (other packages shipped the same fixes in **0.1.2**).

| Package | Version | pub.dev |
| --- | --- | --- |
| `flutter_offline_sync_core` | 0.1.1 | [flutter_offline_sync_core](https://pub.dev/packages/flutter_offline_sync_core) |

### Highlights

- Fix homepage / documentation URLs (`lidhincs.github.io`)
- Shorten long pubspec description
- Drop obsolete `sqlite3_flutter_libs`; keep `sqlite3` 3.x
- Raise Drift lower bound to `^2.35.3`

## 0.1.0 — 2026-11-27

Initial public release.

| Package | Version | pub.dev |
| --- | --- | --- |
| `flutter_offline_sync_core` | 0.1.0 | [flutter_offline_sync_core](https://pub.dev/packages/flutter_offline_sync_core) |
| `flutter_offline_sync_push` | 0.1.0 | [flutter_offline_sync_push](https://pub.dev/packages/flutter_offline_sync_push) |
| `flutter_offline_sync_pull` | 0.1.0 | [flutter_offline_sync_pull](https://pub.dev/packages/flutter_offline_sync_pull) |
| `flutter_offline_sync_pull_flutter` | 0.1.0 | [flutter_offline_sync_pull_flutter](https://pub.dev/packages/flutter_offline_sync_pull_flutter) |
| `flutter_offline_sync_ui` | 0.1.0 | [flutter_offline_sync_ui](https://pub.dev/packages/flutter_offline_sync_ui) |
