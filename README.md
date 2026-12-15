# Flutter Profiler

A lightweight Flutter package for measuring task durations, with bounded history, detailed statistics, JSON/CSV export, and a live development overlay. It requires Flutter 3.16 or later and Dart 3.2 or later.

## Contents

[Overview](#overview) · [FAQ](#faq) · [Quick start](#quick-start) · [Installation](#installation) · [API and code examples](#api-and-code-examples) · [Reports and export formats](#reports-and-export-formats) · [Test cases and results](#test-cases-and-results) · [Run tests locally](#run-tests-locally) · [Architecture and roadmap](#architecture-and-roadmap) · [Migration and license](#migration-and-license)

## Overview

Flutter Profiler measures synchronous and asynchronous task durations in Flutter applications. It keeps a bounded history, builds reports and percentiles, exports JSON or CSV, and provides a live development overlay. It requires Flutter 3.16 or later and Dart 3.2 or later; because it depends on Flutter, it is not a standalone Dart package.

| Area | Support |
| --- | --- |
| Runtime | Dart 3.2 or later and Flutter 3.16 or later |
| Measurements | Synchronous, asynchronous, manual, and concurrent tasks |
| Clock | Monotonic Stopwatch; durations stored in microseconds |
| History | Bounded ring buffer with 1,000 completed entries by default |
| Diagnostics | One Dart DevTools TimelineTask per measurement |
| Output | Live reports, percentiles, JSON, and CSV |
| Interface | Flutter overlay with SafeArea, scrolling, and large text support |

## FAQ

### Does this package measure FPS or GPU time?

No. It measures task duration, including wait time for asynchronous measurements. Widget-construction time is not the complete rendering duration. Use Flutter DevTools in profile mode for frame, raster, and UI-thread analysis.

### Does “Slow” mean that a frame was dropped?

No. The default 16 ms threshold is a simple indication of a long-running task, not proof of frame jank. The p95 and average also describe only retained task measurements.

### Do reports grow without bounds?

No. Reports, p50/p95 percentiles, and overlay rows are calculated from the same retained entries. Older completions are evicted in completion order; there is no second unbounded statistics list.

### What happens when a measured operation fails?

`trace` and `traceFuture` record the failure, finish the measurement, then rethrow the original error with its stack trace. With `begin`, the application must close the handle in its error path using `stop(failed: true)`.

### Is recording enabled in release builds?

No. Recording is disabled by default in release builds, but callbacks still execute and errors propagate normally. Explicit activation is possible and should be considered carefully because of measurement overhead and potentially sensitive task names.

## Quick start

```dart
import 'package:flutter_profiler/flutter_profiler.dart';

FlutterProfiler.configure(
  enabled: true,
  maxEntries: 1000,
  slowThreshold: const Duration(milliseconds: 16),
);

final result = FlutterProfiler.trace('Calculation', () => 6 * 7);
final user = await FlutterProfiler.traceFuture('API', () => loadUser());
final settings = await loadSettings().profiled('Settings');
```

## Installation

The package is published on [pub.dev](https://pub.dev/packages/flutter_profiler) and can be added with:

```sh
flutter pub add flutter_profiler
```

Alternatively, add the dependency to `pubspec.yaml` manually:

```yaml
dependencies:
  flutter_profiler: ^1.2.1
```

Unreleased changes can be used from GitHub. For reproducible builds, point `ref` to a reviewed commit or a tag such as `v1.2.1`:

```yaml
dependencies:
  flutter_profiler:
    git:
      url: https://github.com/jonasermert/Flutter-Profiler.git
      ref: v1.2.1
```

The web demo uses a local path dependency. Its current web bootstrap requires Flutter 3.22 or later and Dart 3.4 or later:

```sh
cd example
flutter pub get
flutter run -d chrome --target flutter_profiler_example.dart
```

From the `example` directory, build the web demo with `flutter build web --target flutter_profiler_example.dart`.

## API and code examples

| API | Description |
| --- | --- |
| `trace(key, action)` | Measures a synchronous callback and preserves its value or error. |
| `traceFuture(key, action)` | Measures a Future including wait time and records failures automatically. |
| `future.profiled(key)` | Extension method that profiles an existing Future through `traceFuture`. |
| `start(key)` and `stop(key)` | Legacy API for a named manual measurement. |
| `begin(key)` | Starts an independent measurement and returns a stoppable handle. |
| `entries` and `getTimeline()` | Return immutable snapshots of retained entries. |
| `getReport()` | Returns average durations in milliseconds to three decimal places and sample counts. |
| `getStatistics()` and `statisticsFor(key)` | Return min, max, average, p50, p95, total duration, and failure count. |
| `exportTimelineJson()` and `exportCsv()` | Export the retained history as JSON or CSV. |
| `configure(...)` and `clear()` | Configure and clear history and running measurements. |

Use `traceFuture` for asynchronous work so the complete wait duration is measured. The callback passed to `trace` is intended to be synchronous and should not return a Future.

```dart
final profile = FlutterProfiler.trace('Calculation', () => 6 * 7);

final response = await FlutterProfiler.traceFuture(
  'Load user',
  () => api.loadUser(),
);

final preferences = await api.loadPreferences().profiled('Preferences');
```

The Future extension preserves the result and propagates errors. `ProfiledFuture<T>` is available through `package:flutter_profiler/flutter_profiler.dart`.

Concurrent calls with the same name are recorded independently:

```dart
await Future.wait<void>([
  FlutterProfiler.traceFuture('Request', () => loadUser()),
  FlutterProfiler.traceFuture('Request', () => loadSettings()),
]);
```

The legacy API does not start a second task when `start` is called again with the same name. `stop` for an unknown or already completed name does nothing. Empty names and names containing only whitespace throw `ArgumentError`.

```dart
FlutterProfiler.start('Loading');
try {
  await loadData();
} finally {
  FlutterProfiler.stop('Loading');
}
```

For manually managed concurrency, each `begin` call returns an independent handle. Calling `stop` on a handle is idempotent. The application must also stop it on errors:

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

Place the overlay inside a `MaterialApp`. Its visibility is independent from recording: the widget's `enabled` property controls only visibility, while `FlutterProfiler.configure` controls measurements.

```dart
MaterialApp(
  builder: (context, child) => ProfilerOverlay(child: child!),
  home: const MyHomePage(),
);
```

The overlay is visible by default in debug and profile builds and hidden in release builds. It updates in response to history changes without a periodic timer, respects SafeArea and larger system text, and scrolls when space is limited. Each task row shows the existing report, p95, and failure count. Tasks exceeding the threshold are highlighted in orange and marked as slow. The reset action clears history and active measurements.

JSON export copies data to the clipboard by default and reports success or a retryable failure. A synchronous callback can provide a custom export destination. Callback errors are reported through `FlutterError` and shown in the panel; the application must handle later asynchronous errors from external storage or download processes.

```dart
ProfilerOverlay(
  onExport: (json) => shareJson(json),
  child: const MyHomePage(),
);
```

## Configuration and retention limits

```dart
FlutterProfiler.configure(
  enabled: true,
  maxEntries: 500,
  slowThreshold: const Duration(milliseconds: 20),
);
```

By default, the last 1,000 completed tasks are retained. Older entries are removed in completion order. `maxEntries` must be positive and `slowThreshold` must not be negative. `configure` validates all supplied values first, then discards existing history and running measurements. Omitted settings keep their current values. `clear` also clears history and running measurements. Later completions of discarded tasks do not alter the new history. Concurrent tasks are not capped; manually started measurements must be stopped. State is isolated per Dart isolate.

## Reports and export formats

```dart
final report = FlutterProfiler.getReport();
final summaryByTask = FlutterProfiler.getStatistics();
final apiSummary = FlutterProfiler.statisticsFor('API');
final entries = FlutterProfiler.entries;
final timeline = FlutterProfiler.getTimeline();
final json = FlutterProfiler.exportTimelineJson();
final csv = FlutterProfiler.exportCsv();
```

`entries` contains immutable `ProfileEntry` objects with `elapsed`, a UTC timestamp, `key`, and `failed`. `getTimeline()` returns an immutable list of immutable maps. `getReport()` returns average durations in milliseconds with three decimal places and a sample count, such as `12.345ms (x3)`. `getStatistics()` returns an immutable map from task names to `ProfileStatistics`; `statisticsFor(key)` returns `null` for unknown names. Percentiles use nearest-rank over sorted microsecond values. The average is truncated to whole microseconds. All metrics describe only retained entries. Returned snapshots cannot mutate internal state.

JSON schema version 3 retains `export_date`, `statistics`, and `raw_timeline`. `detailed_statistics` adds a per-task summary. Timeline `duration` remains an integer number of milliseconds; `duration_us` provides microsecond precision, and `failed` marks failed tasks. `max_entries` documents the retention limit, and `slow_threshold_us` stores the configured threshold. Statistics contain `count`, `failures`, `min_us`, `max_us`, `average_us`, `p50_us`, `p95_us`, and `total_us`.

```json
{
  "schema_version": 3,
  "export_date": "2026-10-09T10:00:00.000Z",
  "max_entries": 1000,
  "slow_threshold_us": 16000,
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

CSV uses the header `key,duration_us,timestamp,failed`. Task names containing commas, quotation marks, or line breaks are quoted according to CSV rules, and embedded quotation marks are doubled.

```csv
key,duration_us,timestamp,failed
API,20125,2026-10-09T09:59:59.000Z,false
"Import, part 1",58200,2026-10-09T09:59:58.000Z,true
```

## Test cases and results

| Area | Coverage | Expected result |
| --- | --- | --- |
| Measurement logic | Synchronous and asynchronous results, errors, and stack traces | Values are preserved, failures are recorded, and original errors are rethrown |
| Concurrency | Identical names, nested calls, and independent handles | Every task completes independently |
| History | Ring buffer, clear, configure, and late completions | Only the bounded current history affects reports |
| Statistics | Empty history, failure count, average, min/max, and nearest-rank p50/p95 | Metrics use only retained microsecond samples |
| Snapshots | Lists, maps, and statistics | Mutating returned values cannot change internal state |
| JSON and CSV | Additive JSON fields and CSV comma/quotation escaping | Schema 3 remains additive and CSV fields are quoted correctly |
| Future extension | Success value and error identity from `.profiled(key)` | Results and errors are preserved and both measurements are retained |
| Overlay | Updates, p95, failure count, collapse/expand, export, reset, and small views | Content stays current, usable, and free from layout overflow |

## Run tests locally

From the repository root, install dependencies and run the checks:

```sh
flutter pub get
dart format --output=none --set-exit-if-changed lib test example/flutter_profiler_example.dart
flutter analyze
flutter test --coverage
```

GitHub Actions runs formatting, static analysis, and tests for pull requests, archives the coverage report, and also checks analysis and the demo web build. Start the example with `cd example`, `flutter pub get`, and `flutter run -d chrome --target flutter_profiler_example.dart`.

## Architecture and roadmap

`FlutterProfiler` manages the bounded per-isolate history and delegates completed measurements to independent `ProfileMeasurement` handles. `ProfileEntry` is an immutable stored measurement. `ProfileStatistics` derives metrics from retained entries. `ProfilerOverlay` observes changes, displays reports and statistics, and provides export and reset controls.

```mermaid
classDiagram
  class FlutterProfiler {
    +configure(enabled, maxEntries, slowThreshold)
    +trace(key, action)
    +traceFuture(key, action)
    +begin(key) ProfileMeasurement
    +getReport() Map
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
    +key String
    +count int
    +failures int
    +min Duration
    +max Duration
    +average Duration
    +p50 Duration
    +p95 Duration
    +total Duration
    +toJson() Map
  }
  class ProfilerOverlay {
    +enabled bool
    +onExport callback
  }
  FlutterProfiler "1" o-- "0..*" ProfileMeasurement : active
  FlutterProfiler "1" o-- "0..*" ProfileEntry : bounded history
  FlutterProfiler ..> ProfileStatistics : aggregates
  ProfilerOverlay ..> FlutterProfiler : observes and exports
```

```mermaid
sequenceDiagram
  participant App
  participant Profiler as FlutterProfiler
  participant Handle as ProfileMeasurement
  participant History as Bounded history
  App->>Profiler: traceFuture(key, action)
  Profiler->>Handle: begin independent measurement
  Profiler->>App: execute and await action
  alt action succeeds
    App-->>Profiler: result
    Profiler->>Handle: stop(failed: false)
    Handle->>History: append ProfileEntry
    Profiler-->>App: return result
  else action fails
    App-->>Profiler: original error and stacktrace
    Profiler->>Handle: stop(failed: true)
    Handle->>History: append failed ProfileEntry
    Profiler-->>App: rethrow original error
  end
```

The roadmap is non-binding. Possible future work includes additional export destinations and automated pub.dev publishing through GitHub Actions. Frame, GPU, and memory profiling remain outside this package's scope.

## Migration and license

The public methods from 1.0.0 and 1.1.0 remain available. `getTimeline()` is available through the same public class; the historical `src/flutter_profiler_base.dart` import forwards to the implementation. New applications should use `package:flutter_profiler/flutter_profiler.dart`. Reports use three decimal places, history is limited to 1,000 entries by default, and `configure` and `clear` discard running tasks. Recording is enabled by default in debug and profile builds and disabled in release. JSON parsers should tolerate additional fields and use `duration_us` for precise analysis. Schema 3 adds `detailed_statistics` while preserving existing JSON fields.

The package is released under the MIT License. See [LICENSE](LICENSE) for details.
