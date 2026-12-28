# Flutter Profiler

[![pub package](https://img.shields.io/pub/v/flutter_profiler.svg)](https://pub.dev/packages/flutter_profiler)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

![Flutter Profiler · Measure tasks. See them live.](doc/visuals/banner.svg)

**Flutter Profiler** measures how long the tasks in your app take and shows the results in a live panel. Use it to answer three questions while you develop. Which task is slow? How much does its duration vary? How often does it fail?

It has no dependencies besides Flutter and runs on Android, iOS, web, Windows, macOS and Linux.

## Table of contents

<details open>
<summary><strong>Chapter overview</strong></summary>

1. **Get started**
   - [Quick start](#quick-start)
   - [Installation](#installation)
   - [Run the demo](#run-the-demo)

2. **Measure tasks**
   - [Choose a method](#choose-a-method)
   - [Synchronous and asynchronous work](#synchronous-and-asynchronous-work)
   - [Parallel tasks](#parallel-tasks)
   - [Manual measurements](#manual-measurements)
   - [Configuration](#configuration)

3. **Read the results**
   - [Live overlay](#live-overlay)
     - [Position, order and labels](#position-order-and-labels)
     - [Send exports elsewhere](#send-exports-elsewhere)
   - [Statistics](#statistics)
   - [JSON and CSV export](#json-and-csv-export)

4. **Understand the package**
   - [Architecture](#architecture)
   - [Known limits](#known-limits)
   - [FAQ](#faq)
   - [Troubleshooting](#troubleshooting)

5. **Follow the project**
   - [Development and tests](#development-and-tests)
   - [Migration](#migration)
   - [Roadmap](#roadmap)
   - [Changelog](CHANGELOG.md)
   - [License](#license)

</details>

![Example app with the profiler panel listing four tasks, two of them slow and one with a failure](doc/screenshots/overlay.png)

*The [example app](example/flutter_profiler_example.dart) after one run. Tasks above their threshold are orange.*

**From a task to a result**

```mermaid
flowchart LR
  Code["Task in<br/>your app"] --> Measure["trace · traceFuture<br/>begin"]
  Measure --> History["Bounded history<br/>1,000 entries"]
  Measure -.-> DevTools["DevTools<br/>timeline"]
  History --> Panel["Live overlay"]
  History --> Stats["Statistics<br/>p50 · p95 · failures"]
  History --> Export["JSON · CSV"]
```

## Quick start

1. Add the package:

   ```sh
   flutter pub add flutter_profiler
   ```

2. Put the overlay into your app and wrap the work you want to measure:

   ```dart
   import 'package:flutter/material.dart';
   import 'package:flutter_profiler/flutter_profiler.dart';

   void main() => runApp(
         MaterialApp(
           builder: (context, child) => ProfilerOverlay(child: child!),
           home: const HomePage(),
         ),
       );

   class HomePage extends StatelessWidget {
     const HomePage({super.key});

     Future<void> _load() => FlutterProfiler.traceFuture(
           'Load user',
           () => Future<void>.delayed(const Duration(milliseconds: 80)),
         );

     @override
     Widget build(BuildContext context) => Scaffold(
           body: Center(
             child: TextButton(onPressed: _load, child: const Text('Load')),
           ),
         );
   }
   ```

3. Run the app in debug or profile mode and press **Load**. The task appears in the panel.

Using `builder` requires version 1.2.2 or later. Earlier versions crash there with "No Overlay widget found", see [Troubleshooting](#troubleshooting).

## Installation

| Requirement | Version |
| --- | --- |
| Flutter | 3.16 or later |
| Dart | 3.2 or later |

`flutter pub add` writes the dependency for you. To add it by hand, edit `pubspec.yaml`:

```yaml
dependencies:
  flutter_profiler: ^1.2.1
```

<details>
<summary>Use an unreleased version from GitHub</summary>

Point `ref` to a commit you have reviewed so that builds stay reproducible.

```yaml
dependencies:
  flutter_profiler:
    git:
      url: https://github.com/jonasermert/Flutter-Profiler.git
      ref: <commit>
```

</details>

### Run the demo

The demo measures a calculation, parallel requests, a profiled future and a failing request. Its web setup requires Flutter 3.22 and Dart 3.4 or later.

```sh
git clone https://github.com/jonasermert/Flutter-Profiler.git
cd Flutter-Profiler/example
flutter pub get
flutter run -d chrome --target flutter_profiler_example.dart
```

A release build hides the panel. To build the demo with a visible panel, run `flutter build web --profile --target flutter_profiler_example.dart`.

## Choose a method

| You want to measure | Use | Failures |
| --- | --- | --- |
| A synchronous function | [`trace`](#synchronous-and-asynchronous-work) | recorded automatically |
| A `Future` you start yourself | [`traceFuture`](#synchronous-and-asynchronous-work) | recorded automatically |
| A `Future` you already have | [`future.profiled`](#synchronous-and-asynchronous-work) | recorded automatically |
| Work that starts and ends in different places | [`begin`](#manual-measurements) | you pass `failed: true` |
| Existing code with named tasks | [`start` and `stop`](#manual-measurements) | not recorded |

### Synchronous and asynchronous work

All three calls return the original result. If the work throws, the measurement is marked as failed and the original error is rethrown with its stack trace.

```dart
final answer = FlutterProfiler.trace('Calculation', () => 6 * 7);

final user = await FlutterProfiler.traceFuture('Load user', () => loadUser());

final settings = await loadSettings().profiled('Load settings');
```

> **Use `traceFuture` for asynchronous work.** `trace` stops when its callback returns. With an `async` callback it measures only the time until the first `await` and misses later errors. Since 1.3.0, debug builds print a warning in this case.

Asynchronous measurements include waiting time. `profiled` starts counting when you call it, not when the future was created.

### Parallel tasks

Calls with the same name are measured independently and grouped in the statistics.

```dart
await Future.wait<void>([
  FlutterProfiler.traceFuture('Request', () => loadUser()),
  FlutterProfiler.traceFuture('Request', () => loadSettings()),
]);
```

### Manual measurements

`begin` returns an independent handle. Calling `stop` more than once has no effect. Stop the handle on errors too.

```dart
final measurement = FlutterProfiler.begin('Import');
try {
  await importData();
  measurement.stop();
} catch (_) {
  measurement.stop(failed: true);
  rethrow;
}
```

<details>
<summary>Named tasks with <code>start</code> and <code>stop</code></summary>

This older API identifies a task by its name, so only one task per name can run at a time. A second `start` leaves the first one running. `stop` ignores unknown names.

```dart
FlutterProfiler.start('Loading');
try {
  await loadData();
} finally {
  FlutterProfiler.stop('Loading');
}
```

</details>

Blank names throw an `ArgumentError`.

### Configuration

```dart
FlutterProfiler.configure(
  enabled: true,
  maxEntries: 500,
  slowThreshold: const Duration(milliseconds: 20),
  slowThresholds: {'Load user': const Duration(milliseconds: 500)},
);
```

| Setting | Default | Meaning |
| --- | --- | --- |
| `enabled` | on in debug and profile, off in release | Whether new measurements are recorded |
| `maxEntries` | 1,000 | Completed measurements to keep. The oldest are removed first. |
| `slowThreshold` | 16 ms | The latest duration above this marks a task as slow |
| `slowThresholds` | none | Thresholds for individual tasks, replacing `slowThreshold` for them. Passing a new map replaces the previous one. |

Omitted settings keep their value. **Every call to `configure` also clears the history and discards running measurements**, so call it once at startup. `clear` does the same without changing settings.

## Live overlay

The panel updates when a measurement completes, at most every 100 ms. While collapsed it calculates nothing. It respects the safe area and large system text, scrolls when space is tight and works with a keyboard. Tab moves from the last control of a page into the panel and from there back to the page.

| Element | What it does |
| --- | --- |
| **Profiler** | Collapses or expands the panel |
| **Sort** | Switches between recorded order, p95 and total time. Appears with two or more tasks. |
| Task row | Shows the average, number of samples, p95 and failures. Slow tasks are orange. |
| **Export JSON** · **Export CSV** | Copies the [export](#json-and-csv-export) to the clipboard |
| **Reset** | Clears the history and discards running measurements |

`ProfilerOverlay.enabled` controls only whether the panel is visible. Recording is controlled by [`configure`](#configuration). In release builds both are off by default.

### Position, order and labels

```dart
ProfilerOverlay(
  initiallyExpanded: false,
  alignment: Alignment.bottomLeft,
  initialSort: ProfilerSort.p95,
  labels: const ProfilerLabels(reset: 'Start over'),
  child: const HomePage(),
);
```

| Option | Default | Meaning |
| --- | --- | --- |
| `initiallyExpanded` | `true` | Whether the panel starts expanded |
| `alignment` | `Alignment.topRight` | Where the panel is placed |
| `initialSort` | `ProfilerSort.recorded` | Order until it is changed in the panel |
| `labels` | English | Panel texts. German is included as `ProfilerLabels.german()`. |

### Send exports elsewhere

```dart
ProfilerOverlay(
  onExport: (json) => uploadFile('profile.json', json),
  onExportCsv: (csv) => uploadFile('profile.csv', csv),
  child: const HomePage(),
);
```

If a callback returns a future, the panel waits for it before it reports success. Errors are shown in the panel and passed to `FlutterError`.

## Statistics

```dart
final api = FlutterProfiler.statisticsFor('Load user');
if (api != null) {
  debugPrint('p95: ${api.p95.inMilliseconds} ms, failures: ${api.failures}');
}
```

| API | Returns |
| --- | --- |
| `statisticsFor(key)` | `ProfileStatistics` for one task, or `null` without measurements |
| `getStatistics()` | `ProfileStatistics` for every task |
| `getReport()` | Average and sample count as text, such as `12.345ms (x3)` |
| `entries` | All retained measurements as `ProfileEntry` objects |
| `getTimeline()` | The same measurements as JSON-compatible maps |
| `isSlow(key)` | Whether the latest measurement exceeded the task's threshold |
| `thresholdFor(key)` | The threshold that applies to a task |
| `activeCount` | Number of running measurements |
| `changes` | Stream that fires after history or configuration changes |

`ProfileStatistics` contains `count`, `failures`, `min`, `max`, `average`, `p50`, `p95` and `total`. Percentiles use the nearest-rank method. All values describe only the retained history. Returned lists and maps cannot be modified.

## JSON and CSV export

```dart
final json = FlutterProfiler.exportTimelineJson();
final csv = FlutterProfiler.exportCsv();
```

```csv
key,duration_us,timestamp,failed
API,20125,2026-10-09T09:59:59.000Z,false
"Import, part 1",58200,2026-10-09T09:59:58.000Z,true
```

Task names with commas, quotation marks or line breaks are quoted. Timestamps are in UTC and mark the end of a measurement.

<details>
<summary><strong>JSON schema 3 with an example</strong></summary>

| Field | Content |
| --- | --- |
| `max_entries`, `slow_threshold_us`, `slow_thresholds_us` | Settings at the time of the export |
| `statistics` | Text report per task |
| `detailed_statistics` | Statistics per task in microseconds |
| `raw_timeline` | Every retained measurement. `duration` is in whole milliseconds, `duration_us` in microseconds. |

```json
{
  "schema_version": 3,
  "export_date": "2026-10-09T10:00:00.000Z",
  "max_entries": 1000,
  "slow_threshold_us": 16000,
  "slow_thresholds_us": {"API": 500000},
  "statistics": {"API": "20.125ms (x1)"},
  "detailed_statistics": {
    "API": {
      "key": "API",
      "count": 1,
      "failures": 0,
      "min_us": 20125,
      "max_us": 20125,
      "average_us": 20125,
      "p50_us": 20125,
      "p95_us": 20125,
      "total_us": 20125
    }
  },
  "raw_timeline": [
    {
      "key": "API",
      "duration": 20,
      "duration_us": 20125,
      "timestamp": "2026-10-09T09:59:59.000Z",
      "failed": false
    }
  ]
}
```

Use `duration_us` for analysis and let parsers ignore unknown fields.

</details>

## Architecture

| Type | Role |
| --- | --- |
| [`FlutterProfiler`](lib/src/profiler_logic.dart) | Records measurements and keeps the bounded history |
| [`ProfileMeasurement`](lib/src/profiler_logic.dart) | Handle for one running measurement |
| [`ProfileEntry`](lib/src/profile_entry.dart) | One completed measurement |
| [`ProfileStatistics`](lib/src/profile_statistics.dart) | Summary of one task |
| [`ProfilerOverlay`](lib/src/profiler_overlay.dart) | Live panel with export and reset |
| [`ProfilerLabels`](lib/src/profiler_labels.dart) | Texts of the panel |

**What happens during `traceFuture`**

```mermaid
sequenceDiagram
  participant App
  participant Profiler as FlutterProfiler
  participant Handle as ProfileMeasurement
  participant History as Bounded history
  App->>Profiler: traceFuture(key, action)
  Profiler->>Handle: begin
  Profiler->>App: run and await action
  alt action succeeds
    App-->>Profiler: result
    Profiler->>Handle: stop(failed: false)
    Handle->>History: add ProfileEntry
    Profiler-->>App: result
  else action fails
    App-->>Profiler: error and stack trace
    Profiler->>Handle: stop(failed: true)
    Handle->>History: add failed ProfileEntry
    Profiler-->>App: same error
  end
```

<details>
<summary><strong>Class diagram</strong></summary>

```mermaid
classDiagram
  class FlutterProfiler {
    +configure(enabled, maxEntries, slowThreshold, slowThresholds)
    +trace(key, action)
    +traceFuture(key, action)
    +begin(key) ProfileMeasurement
    +getStatistics() Map
    +statisticsFor(key) ProfileStatistics
    +exportTimelineJson() String
    +exportCsv() String
    +clear()
  }
  class ProfileMeasurement {
    +key String
    +stop(failed)
  }
  class ProfileEntry {
    +key String
    +elapsed Duration
    +timestamp DateTime
    +failed bool
  }
  class ProfileStatistics {
    +count int
    +failures int
    +average Duration
    +p50 Duration
    +p95 Duration
  }
  class ProfilerOverlay {
    +enabled bool
    +alignment AlignmentGeometry
    +labels ProfilerLabels
    +onExport callback
    +onExportCsv callback
  }
  FlutterProfiler "1" o-- "0..*" ProfileMeasurement : active
  FlutterProfiler "1" o-- "0..*" ProfileEntry : bounded history
  FlutterProfiler ..> ProfileStatistics : calculates
  ProfilerOverlay ..> FlutterProfiler : observes and exports
```

</details>

## Known limits

- The history exists only in memory and separately for each isolate.
- The number of running measurements is not limited. Stop every handle you begin.
- The panel can cover controls of your app. [Move it or start it collapsed](#position-order-and-labels).

## FAQ

**Does it measure FPS or GPU time?** No. It measures task durations. Use Flutter DevTools in profile mode for frames, rasterization and memory.

**Does "slow" mean that a frame was dropped?** No. The 16 ms threshold is a hint that a task took long. Asynchronous work can take much longer without blocking a frame.

**Do measurements appear in DevTools?** Yes. Each measurement also creates a `TimelineTask` with the same name.

**Does it run in release builds?** Your callbacks still run, but nothing is recorded and the panel is hidden. If you turn recording on, consider that task names may end up in exports.

## Troubleshooting

| Problem | Solution |
| --- | --- |
| "No Overlay widget found" | Update to 1.2.2 or later. On older versions, wrap the widget passed to `home` instead of using `builder`. |
| The panel is missing | Check that the app does not run in release mode and that `ProfilerOverlay.enabled` is not `false`. |
| "No Directionality widget found" | Place `ProfilerOverlay` inside the app widget, not around it. |
| The panel says "Recording is disabled." | Recording is off. Call `FlutterProfiler.configure(enabled: true)`. |
| An asynchronous task shows almost 0 ms | Replace `trace` with `traceFuture`. |
| Measurements disappear | `configure` and `clear` empty the history, and entries beyond `maxEntries` are removed. |

## Development and tests

Run these commands from the repository root:

```sh
flutter pub get
dart format --output=none --set-exit-if-changed lib test example/flutter_profiler_example.dart
flutter analyze
flutter test --coverage
```

| Area | What the tests check |
| --- | --- |
| [Measurements](test/flutter_profiler_test.dart) | Results, original errors, parallel and nested tasks, late completions |
| [History and statistics](test/flutter_profiler_test.dart) | Size limit, percentiles, failure counts, unmodifiable results |
| [Thresholds and cache](test/profiler_thresholds_test.dart) | Thresholds per task, cached statistics, warning for asynchronous callbacks |
| [Export](test/flutter_profiler_test.dart) | CSV quoting |
| [Overlay](test/profiler_overlay_test.dart) | Updates, keyboard, screen readers, JSON export, reset, small screens and large text |
| [Overlay options](test/profiler_overlay_options_test.dart) | Position, order, labels, limited updates, asynchronous and CSV exports |
| [App builder](test/profiler_overlay_builder_test.dart) | Use in `MaterialApp.builder` and `WidgetsApp.builder`, moving between app and panel with Tab |

## Migration

Code written for 1.0.0 and 1.1.0 continues to work. Since 1.1.0 the history is limited to 1,000 entries and recording is off in release builds. JSON schema 3 in 1.2.0 added `detailed_statistics` and kept the existing fields. Since 1.3.0 the panel is in English. Pass `labels: ProfilerLabels.german()` to keep the German texts. Import `package:flutter_profiler/flutter_profiler.dart` instead of files under `src`.

## Roadmap

Possible next steps, without a fixed date:

- Separate profiler instances for tests and modules
- Tags and parent tasks for measurements
- Changing settings without clearing the history
- More export destinations

Frame, GPU and memory profiling stay out of scope.

## License

Flutter Profiler is available under the [MIT License](LICENSE).

[Back to top](#flutter-profiler)
