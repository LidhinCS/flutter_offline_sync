# flutter_offline_sync_plus

<p align="center">
  <img src="docs/public/hero.png" alt="Flutter offline sync — phone, local database, and offline indicator" width="420" />
</p>

Offline-first sync for Flutter/Dart. Start with **`flutter_offline_sync_plus`** (push + pull + UI), or pick modular packages for push-only / pull-only apps. Includes opt-in [merge policies](https://lidhincs.github.io/flutter_offline_sync/guide/merge-policies) for push conflicts.

📖 **[Documentation](https://lidhincs.github.io/flutter_offline_sync/)** · [GitHub](https://github.com/LidhinCS/flutter_offline_sync) · [Changelog](https://lidhincs.github.io/flutter_offline_sync/changelog)

## Packages

| Package | Role | pub.dev |
| --- | --- | --- |
| [`flutter_offline_sync_plus`](packages/flutter_offline_sync_plus) | Convenience meta — push + pull + UI | [![pub](https://img.shields.io/pub/v/flutter_offline_sync_plus.svg)](https://pub.dev/packages/flutter_offline_sync_plus) |
| [`flutter_offline_sync_core`](packages/flutter_offline_sync_core) | Write queue — jobs, steps, `SyncEngine` | [![pub](https://img.shields.io/pub/v/flutter_offline_sync_core.svg)](https://pub.dev/packages/flutter_offline_sync_core) |
| [`flutter_offline_sync_push`](packages/flutter_offline_sync_push) | Workmanager + connectivity for push | [![pub](https://img.shields.io/pub/v/flutter_offline_sync_push.svg)](https://pub.dev/packages/flutter_offline_sync_push) |
| [`flutter_offline_sync_pull`](packages/flutter_offline_sync_pull) | Pull coordinator — lists, batches, checkpoints | [![pub](https://img.shields.io/pub/v/flutter_offline_sync_pull.svg)](https://pub.dev/packages/flutter_offline_sync_pull) |
| [`flutter_offline_sync_pull_flutter`](packages/flutter_offline_sync_pull_flutter) | Workmanager + connectivity for pull | [![pub](https://img.shields.io/pub/v/flutter_offline_sync_pull_flutter.svg)](https://pub.dev/packages/flutter_offline_sync_pull_flutter) |
| [`flutter_offline_sync_ui`](packages/flutter_offline_sync_ui) | Sync job status widgets | [![pub](https://img.shields.io/pub/v/flutter_offline_sync_ui.svg)](https://pub.dev/packages/flutter_offline_sync_ui) |

## Install

Full stack (recommended for most apps):

```yaml
dependencies:
  flutter_offline_sync_plus: ^0.1.3
```

Or pick modular packages:

```yaml
dependencies:
  flutter_offline_sync_push: ^0.1.3
  flutter_offline_sync_pull_flutter: ^0.1.3
  flutter_offline_sync_ui: ^0.1.3 # optional
```

`flutter_offline_sync_plus` / `_push` / `_pull_flutter` re-export their core packages.

See the [installation guide](https://lidhincs.github.io/flutter_offline_sync/guide/installation) for details.

## Development

```bash
dart pub get
dart run melos run test
dart run melos run analyze
```

## Documentation site (local)

```bash
cd docs && npm install && npm run dev
```

## Examples

Full-stack sample:

```bash
cd examples/notes_app && flutter pub get && flutter run
```

Per-package examples:

```bash
cd packages/flutter_offline_sync_core/example && flutter run
cd packages/flutter_offline_sync_push/example && flutter run
cd packages/flutter_offline_sync_pull/example && flutter run
cd packages/flutter_offline_sync_pull_flutter/example && flutter run
cd packages/flutter_offline_sync_ui/example && flutter run
```

## Codegen

```bash
dart run melos run build_runner
```

## License

MIT — see [LICENSE](LICENSE).
