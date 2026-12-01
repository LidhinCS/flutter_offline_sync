# flutter_offline_sync_plus

<p align="center">
  <img src="https://lidhincs.github.io/flutter_offline_sync/hero.png" alt="Flutter offline sync — phone, local database, and offline indicator" width="320" />
</p>

[![pub package](https://img.shields.io/pub/v/flutter_offline_sync_plus.svg)](https://pub.dev/packages/flutter_offline_sync_plus)

Convenience meta package for the **flutter_offline_sync** suite: push, pull Flutter adapters, and UI widgets in one dependency.

**Docs:** [Installation](https://lidhincs.github.io/flutter_offline_sync/guide/installation) ·
[Choosing packages](https://lidhincs.github.io/flutter_offline_sync/guide/choosing-packages) ·
[Merge policies](https://lidhincs.github.io/flutter_offline_sync/guide/merge-policies)

## Install

```yaml
dependencies:
  flutter_offline_sync_plus: ^0.1.3
```

```dart
import 'package:flutter_offline_sync_plus/flutter_offline_sync_plus.dart';
```

This re-exports:

| Package | Included |
| --- | --- |
| `flutter_offline_sync_push` | Yes (includes `flutter_offline_sync_core`) |
| `flutter_offline_sync_pull_flutter` | Yes (includes `flutter_offline_sync_pull`) |
| `flutter_offline_sync_ui` | Yes |

## When to use modular packages instead

| Need | Prefer |
| --- | --- |
| Offline writes only | `flutter_offline_sync_push` |
| Server pull only | `flutter_offline_sync_pull_flutter` |
| Job status UI only | `flutter_offline_sync_ui` |
| Dart-only / tests | `flutter_offline_sync_core` / `flutter_offline_sync_pull` |

## Requirements

- Flutter `>=3.47.0` / Dart `^3.13.0` (from `flutter_offline_sync_ui` / `material_ui`)

## License

MIT
