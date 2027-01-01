# Flutter Profiler

[![pub package](https://img.shields.io/pub/v/flutter_profiler.svg)](https://pub.dev/packages/flutter_profiler)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

![Flutter Profiler · Measure tasks. See them live.](docs/visuals/banner.svg)

Measure work in your Flutter app and see the results in a live overlay. Give each task a name, then compare its latest run with its median and p95. Open the DevTools timeline to see which tasks overlap.

[Watch the 1:42 demo](docs/videos/flutter-profiler-en.mp4) · [See the overlay](docs/screenshots/overlay.png) · [Read the guide](docs/README.md)

## Quick start

Requires Flutter 3.16 or later and Dart 3.2 or later. The package depends only on Flutter.

```sh
flutter pub add flutter_profiler
```

Try this in `lib/main.dart`. Run in debug or profile mode and tap **Load** a few times.

```dart
import 'package:flutter/material.dart';
import 'package:flutter_profiler/flutter_profiler.dart';

void main() {
  runApp(
    MaterialApp(
      builder: (context, child) => ProfilerOverlay(child: child!),
      home: Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () async {
              await FlutterProfiler.traceFuture(
                'Load user',
                () => Future<void>.delayed(const Duration(milliseconds: 80)),
              );
            },
            child: const Text('Load'),
          ),
        ),
      ),
    ),
  );
}
```

The overlay lists **Load user** and its duration. Replace the delay with your own asynchronous work. For synchronous code, use `FlutterProfiler.trace`.

## Explore the profiler

| Goal | Guide |
| --- | --- |
| Measure parallel work, nested tasks or isolates | [Choose a method](docs/README.md#choose-a-method) |
| Filter results or move the panel | [Live overlay](docs/README.md#live-overlay) |
| Inspect overlapping tasks | [DevTools timeline](docs/README.md#devtools-extension) |
| Compare runs and set test budgets | [JSON and CSV export](docs/README.md#json-and-csv-export) |
| Follow a measurement through the code | [Architecture and diagrams](docs/README.md#architecture) |
| Upgrade an existing app | [Migration guide](docs/README.md#migration) |

History is kept in memory. Export it before restarting the app and remove private task names or tags before sharing.

[Example app](example/flutter_profiler_example.dart) · [Troubleshooting](docs/README.md#troubleshooting) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md) · [MIT License](LICENSE)
