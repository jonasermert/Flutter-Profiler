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
   - [Parts of a task](#parts-of-a-task)
   - [Background isolates](#background-isolates)
   - [Opening pages](#opening-pages)
   - [Tags](#tags)
   - [Configuration](#configuration)
   - [Separate profilers](#separate-profilers)

3. **Read the results**
   - [Live overlay](#live-overlay)
     - [The panel in use](#the-panel-in-use)
     - [Recent runs](#recent-runs)
     - [Position, order and labels](#position-order-and-labels)
     - [Send exports elsewhere](#send-exports-elsewhere)
   - [DevTools extension](#devtools-extension)
   - [Statistics](#statistics)
   - [JSON and CSV export](#json-and-csv-export)
   - [Compare two exports](#compare-two-exports)
   - [Forward measurements](#forward-measurements)
   - [Budgets in tests](#budgets-in-tests)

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

<a href="doc/videos/flutter-profiler-en.mp4"><img src="doc/videos/flutter-profiler-en.gif" width="640" alt="Video: Set up Flutter Profiler, find slow tasks and set budgets, 1 minute 42 seconds"></a>

*Plays automatically · 1:42 · sample data. [Open with player controls and music](doc/videos/flutter-profiler-en.mp4), 2 MB.*

The video adds the package, measures the checkout of a sample shop and finds its slow tasks in the panel. It also shows how to measure parts of a task and set budgets in tests.

![Example app with the profiler panel listing seven tasks. Checkout is open and shows its tag and two parts.](doc/screenshots/overlay.png)

*The [example app](example/flutter_profiler_example.dart) after one run, with the details of the checkout open. Tasks above their threshold are orange.*

**From a task to a result**

![Diagram: a task is measured with trace, traceFuture or begin. The measurement goes into the bounded history, to your sinks and to the DevTools timeline. The history feeds the live overlay, statistics and exports.](doc/diagrams/flow.png)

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
  flutter_profiler: ^2.0.0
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

The demo measures a calculation, a checkout with parts, parallel requests, a profiled future and a failing request. Its web setup requires Flutter 3.22 and Dart 3.4 or later.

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
| Parts of a larger task | [the handle from `begin`](#parts-of-a-task) | as above |
| Work in a background isolate | [`traceCompute`](#background-isolates) | recorded automatically |
| How long pages take to open | [`ProfilerNavigatorObserver`](#opening-pages) | not applicable |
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

### Parts of a task

A handle from `begin` can measure parts of its task. Each part appears as a task of its own and refers to its parent through `parentId`.

```dart
final checkout = FlutterProfiler.begin('Checkout');
try {
  checkout.trace('Validate cart', () => validateCart());
  await checkout.traceFuture('Pay', () => pay());
  checkout.stop();
} catch (_) {
  checkout.stop(failed: true);
  rethrow;
}
```

Parts can be nested further with `checkout.begin`. Dart DevTools receives the same nesting while the parent is running.

### Background isolates

Every isolate has its own memory, so tasks measured there do not reach your app by themselves. `traceCompute` works like Flutter's `compute` and brings them back as parts.

```dart
final products = await FlutterProfiler.traceCompute(
  'Import products',
  parseProducts,
  response,
);
```

If `parseProducts` measures its steps with `FlutterProfiler.trace`, they appear below `Import products`. The function, its argument and its result must be sendable to another isolate, as for `compute`. If the function fails, you get its error, but not the parts measured until then. On the web there are no isolates. The function then runs in place, and its steps are recorded without a parent.

For isolates you manage yourself, send `FlutterProfiler.entries` through your port and pass them to `addEntries` in the app. Pass each entry only once.

### Opening pages

```dart
MaterialApp(
  navigatorObservers: [ProfilerNavigatorObserver()],
  builder: (context, child) => ProfilerOverlay(child: child!),
  home: const HomePage(),
);
```

Each opened page appears as a task such as `Open /settings`. The time runs from the navigation until the first frame of the page is built and painted. The transition and data that loads later are not included.

Dialogs and menus are skipped. Pages without a route name share the task `Open unnamed page`. If your route names contain IDs or personal data, choose the task names yourself:

```dart
ProfilerNavigatorObserver(
  nameOf: (route) => switch (route.settings.name) {
    final name? when name.startsWith('/user/') => 'Open user',
    final name? => 'Open $name',
    null => null, // Skips the page.
  },
);
```

Every navigator needs its own observer. Routers such as `go_router` accept it in their `observers`.

### Tags

Tags add details to a single measurement. They appear in `entries`, in exports and in Dart DevTools, but do not split the statistics.

```dart
final request = FlutterProfiler.begin('API', tags: {'method': 'GET'});
await loadUser();
request.stop(tags: {'status': '200'});
```

`trace`, `traceFuture`, `traceCompute`, `start` and `profiled` accept `tags` too. Do not put personal data into tags or task names, because both end up in exports.

### Configuration

```dart
FlutterProfiler.configure(
  enabled: true,
  maxEntries: 500,
  maxEntriesPerTask: 50,
  slowThreshold: const Duration(milliseconds: 20),
  slowThresholds: {'Load user': const Duration(milliseconds: 500)},
);
```

| Setting | Default | Meaning |
| --- | --- | --- |
| `enabled` | on in debug and profile, off in release | Whether new measurements are recorded |
| `maxEntries` | 1,000 | Completed measurements to keep. The oldest are removed first. |
| `maxEntriesPerTask` | none | Measurements to keep for each task. Keeps frequent tasks from pushing rare ones, such as the app start, out of the history. |
| `slowThreshold` | 16 ms | Durations above this count as slow |
| `slowThresholds` | none | Thresholds for individual tasks, replacing `slowThreshold` for them. Passing a new map replaces the previous one. |

Omitted settings keep their value, and `configure` keeps the history. Lowering a limit removes the oldest entries. `maxEntries` still applies to all tasks together, so set `maxEntriesPerTask` to at least that value to lift the limit per task again. If you turn recording off, running measurements are still recorded when they stop. To discard the history and running measurements, call `clear`.

### Separate profilers

`FlutterProfiler` uses one profiler for the whole app, available as `FlutterProfiler.instance`. Create your own to keep a module or a test separate. It has the same methods.

```dart
final sync = Profiler(maxEntries: 200);

await sync.traceFuture('Upload', () => importData());
await loadSettings().profiled('Download', profiler: sync);

final panel = ProfilerOverlay(profiler: sync, child: const HomePage());
```

Call `dispose` when you no longer need it. Your callbacks still run afterwards, but nothing is recorded.

## Live overlay

The panel updates when a measurement completes, at most every 100 ms. Tasks that are still running are checked once per second. While collapsed it calculates nothing. It respects the safe area and large system text, scrolls when space is tight and works with a keyboard. Tab moves from the last control of a page into the panel and from there back to the page.

![Wireframe of the panel with seven numbered parts: collapse, sort, show, slow task, task, export and reset](doc/mockups/wireframe-panel.png)

| Element | What it does |
| --- | --- |
| **Profiler** | Collapses or expands the panel |
| **Sort** | Switches between recorded order, p95 and total time. Appears with two or more tasks. |
| **Show** | Switches between all tasks and those with slow or failed runs. Appears with two or more tasks. |
| **Filter by name** | Shows only tasks whose name contains the text. Appears with six or more tasks. |
| **Running** | Lists tasks that have been running for at least one second, so you can spot one that hangs |
| Task row | Shows the average, number of samples, p95, failures and the number of slow runs. It is orange if the latest run was slow. Tap it to see the [recent runs](#recent-runs). |
| **Export JSON** · **Export CSV** | Copies the [export](#json-and-csv-export) to the clipboard |
| **Reset** | Clears the history and discards running measurements |

`ProfilerOverlay.enabled` controls only whether the panel is visible. Recording is controlled by [`configure`](#configuration). In release builds both are off by default.

### The panel in use

Keep the panel collapsed while you use your app. Open it to find slow tasks, then copy the results.

![Wireframe of four steps: use your app, open the panel, find slow tasks, share the results](doc/mockups/wireframe-flow.png)

The mockups show the real panel in sample apps. The tasks are simulated, their durations are measured.

![Three phones with a sample shop: the collapsed panel, tasks sorted by p95 with a slow and failed order, and tasks sorted by total time after copying CSV](doc/mockups/mockup-phone.png)

### Recent runs

Tap a task to open its last three runs, newest first. Each run shows its duration, whether it failed, its [tags](#tags) and up to ten [parts](#parts-of-a-task), indented below it. If the run itself is part of another task, the panel names that task. Runs above the threshold are orange.

The parent of a part appears once it has finished and as long as it is in the history.

### Position, order and labels

![Desktop app with the panel at the bottom right. An open task shows its last three runs with tags and parts.](doc/mockups/mockup-desktop.png)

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

## DevTools extension

The package brings its own tab for Dart DevTools. It shows when tasks ran, which of them overlapped and which parts they consisted of.

![DevTools with the flutter_profiler tab: a checkout on the timeline with its parts below it, a table with the statistics of all tasks and the details of the selected run](doc/screenshots/devtools.jpg)

1. Run your app in debug or profile mode and open DevTools.
2. Choose the **flutter_profiler** tab. With many tabs it is behind the arrows at the end of the bar.
3. Select **Enable**. DevTools asks once per project and saves the answer in `devtools_options.yaml`.

- Scroll to zoom, and drag to move. Select a task in the table to jump to its latest run.
- Filter by name, or highlight only slow and failed runs.
- **Pause** keeps the current results while the app continues to record.
- **Clear** empties the history in the app and discards running measurements, like `FlutterProfiler.clear()`.

You do not need to add code: the tab shows everything recorded with `FlutterProfiler`. [Separate profilers](#separate-profilers) do not appear. The extension does not become part of your app, and release builds do not offer the connection.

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
| `slowCountFor(key)` | Number of retained measurements above the task's threshold |
| `thresholdFor(key)` | The threshold that applies to a task |
| `activeCount` | Number of running measurements |
| `running` | Running measurements as `RunningTask` objects with name, time so far and tags |
| `changes` | Stream that fires after history or configuration changes |

`ProfileStatistics` contains `count`, `failures`, `min`, `max`, `average`, `p50`, `p95` and `total`. Percentiles use the nearest-rank method. All values describe only the retained history. Returned lists and maps cannot be modified.

## JSON and CSV export

```dart
final json = FlutterProfiler.exportTimelineJson();
final csv = FlutterProfiler.exportCsv();
```

```csv
key,duration_us,timestamp,failed,id,parent_id,tags
API,20125,2026-10-09T09:59:59.000Z,false,2,1,"{""method"":""GET""}"
"Import, part 1",58200,2026-10-09T10:00:00.000Z,true,1,,
```

Task names with commas, quotation marks or line breaks are quoted. Tags are a JSON object. Timestamps are in UTC and mark the end of a measurement.

<details>
<summary><strong>JSON schema 3 with an example</strong></summary>

| Field | Content |
| --- | --- |
| `max_entries`, `slow_threshold_us`, `slow_thresholds_us` | Settings at the time of the export. `max_entries_per_task` appears only if it is set. |
| `statistics` | Text report per task |
| `detailed_statistics` | Statistics per task in microseconds |
| `raw_timeline` | Every retained measurement. `duration` is in whole milliseconds, `duration_us` in microseconds. `parent_id` and `tags` appear only if they are set. |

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
      "failed": false,
      "id": 1,
      "tags": {"method": "GET"}
    }
  ]
}
```

Use `duration_us` for analysis and let parsers ignore unknown fields.

</details>

### Compare two exports

Load an earlier JSON export to see what a change in your code achieved.

```dart
final before = Profiler.fromTimelineJson(savedJson);

for (final change in FlutterProfiler.compareWith(before)) {
  debugPrint('$change');
}
```

```text
Load image: p50 40.100ms → 52.300ms (+30%) · p95 61.000ms → 70.200ms (+15%) · x40 → x40
Load user: p50 120.400ms → 80.200ms (-33%) · p95 180.000ms → 95.100ms (-47%) · x20 → x20
```

Tasks that became slower come first. New tasks and tasks that no longer run follow at the end. Compare runs from the same device and build mode, with a similar number of measurements.

The loaded profiler contains the settings and the history of the export but does not record. You can also check [budgets](#budgets-in-tests) with it or show it in a `ProfilerOverlay`. Content that is not an export throws a `FormatException`.

### Forward measurements

A sink receives every completed measurement, for example to write it to your log.

```dart
final slowTasks = profileLogSink(
  where: (entry) => entry.elapsed > FlutterProfiler.thresholdFor(entry.key),
);

FlutterProfiler.addSink(slowTasks);
```

`profileLogSink` writes lines such as `API: 312.400ms · method: GET` to the logging view of Dart DevTools. Pass `output: debugPrint` to print them, or your own function. Without `where` it writes every measurement. Any other function that takes a `ProfileEntry` works as a sink too, for example to send values to a monitoring service.

`removeSink` stops it. Sinks run synchronously, so keep them short. Errors they throw go to `FlutterError` and do not affect the measured code. Handle errors of asynchronous work inside a sink yourself.

### Budgets in tests

A budget sets limits for a task. `checkBudgets` returns one entry per exceeded limit.

```dart
test('loading the user stays within its budget', () async {
  final profiler = Profiler(enabled: true);
  for (var i = 0; i < 20; i++) {
    await profiler.traceFuture('Load user', () => loadUser());
  }
  expect(
    profiler.checkBudgets({
      'Load user': const ProfileBudget(
        p95: Duration(milliseconds: 200),
        maxFailures: 0,
        minCount: 20,
      ),
    }),
    isEmpty,
  );
});
```

A failed test names the task and the value, such as `Load user: p95 250.000ms exceeds 200.000ms`. Durations vary between machines, so leave some room in the limits.

## Architecture

| Type | Role |
| --- | --- |
| [`Profiler`](lib/src/profiler.dart) | Records measurements and keeps the bounded history |
| [`FlutterProfiler`](lib/src/profiler_logic.dart) | Static access to one shared `Profiler` |
| [`ProfileMeasurement`](lib/src/profiler.dart) | Handle for one running measurement and its parts |
| [`ProfileEntry`](lib/src/profile_entry.dart) | One completed measurement |
| [`ProfileStatistics`](lib/src/profile_statistics.dart) | Summary of one task |
| [`ProfileBudget`](lib/src/profile_budget.dart) | Limits for one task |
| [`ProfileChange`](lib/src/profile_change.dart) | Difference between two histories for one task |
| [`ProfilerNavigatorObserver`](lib/src/profiler_navigator_observer.dart) | Measures how long pages take to open |
| [`profileLogSink`](lib/src/profile_log_sink.dart) | Writes measurements to a log |
| [`ProfilerOverlay`](lib/src/profiler_overlay.dart) | Live panel with export and reset |
| [`ProfilerLabels`](lib/src/profiler_labels.dart) | Texts of the panel |
| [DevTools service](lib/src/devtools_service.dart) | Sends the shared history to the [extension](devtools_extension/) on request |

**What happens during `traceFuture`**

![Sequence diagram of traceFuture: the profiler begins a measurement, awaits the action, stops the measurement, adds an entry to the history and passes on the result or the same error](doc/diagrams/trace-future.png)

<details>
<summary><strong>Class diagram</strong></summary>

![Class diagram: FlutterProfiler shares one Profiler, which holds measurements and entries and calculates statistics. ProfilerOverlay observes the profiler.](doc/diagrams/classes.png)

</details>

All diagrams are also available [as text](doc/diagrams/README.md).

## Known limits

- The history exists only in memory and separately for each isolate. [`traceCompute` and `addEntries`](#background-isolates) bring measurements together.
- The panel groups tasks by name and shows tags and parts only for the last three runs. Exports contain all of them.
- The number of running measurements is not limited. Stop every handle you begin.
- The DevTools extension shows only the shared profiler and asks for changes once per second.
- The panel can cover controls of your app. [Move it or start it collapsed](#position-order-and-labels).

## FAQ

**Does it measure FPS or GPU time?** No. It measures task durations. Use Flutter DevTools in profile mode for frames, rasterization and memory.

**Does "slow" mean that a frame was dropped?** No. The 16 ms threshold is a hint that a task took long. Asynchronous work can take much longer without blocking a frame.

**Do measurements appear in DevTools?** Yes. The [extension](#devtools-extension) shows them in a tab of its own. Each measurement also creates a `TimelineTask` with the same name for the Performance tab.

**Does it run in release builds?** Your callbacks still run, but nothing is recorded and the panel is hidden. If you turn recording on, consider that task names may end up in exports.

## Troubleshooting

| Problem | Solution |
| --- | --- |
| "No Overlay widget found" | Update to 1.2.2 or later. On older versions, wrap the widget passed to `home` instead of using `builder`. |
| The panel is missing | Check that the app does not run in release mode and that `ProfilerOverlay.enabled` is not `false`. |
| "No Directionality widget found" | Place `ProfilerOverlay` inside the app widget, not around it. |
| The panel says "Recording is disabled." | Recording is off. Call `FlutterProfiler.configure(enabled: true)`. |
| An asynchronous task shows almost 0 ms | Replace `trace` with `traceFuture`. |
| Measurements disappear | `clear` empties the history, and entries beyond `maxEntries` are removed. If a frequent task fills the history, set [`maxEntriesPerTask`](#configuration). Before 2.0.0, `configure` emptied it too. |

## Development and tests

The [contribution guide](CONTRIBUTING.md) explains how to report a problem or propose a change. Run these commands from the repository root:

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
| [Instances and new features](test/profiler_instance_test.dart) | Separate profilers, nesting, tags, sinks, budgets |
| [Limit per task and running tasks](test/profiler_history_test.dart) | Rare tasks stay in the history, slow runs, snapshots of running tasks |
| [Filters](test/profiler_filter_test.dart) | Name, slow or failed runs, keyboard, screen readers, long-running tasks |
| [Compare exports](test/profiler_compare_test.dart) | Restored history, early and invalid exports, order and text of changes |
| [Isolates](test/profiler_isolate_test.dart) | Nesting, errors, discarded results, new IDs, limits |
| [Opening pages](test/profiler_navigator_test.dart) | Pushed and replaced pages, dialogs, own names |
| [Export](test/flutter_profiler_test.dart) | CSV quoting |
| [Recent runs and log sink](test/profiler_details_test.dart) | Tags, nesting, limits, keyboard, screen readers, log lines |
| [Overlay](test/profiler_overlay_test.dart) | Updates, keyboard, screen readers, JSON export, reset, small screens and large text |
| [Overlay options](test/profiler_overlay_options_test.dart) | Position, order, labels, limited updates, asynchronous and CSV exports |
| [App builder](test/profiler_overlay_builder_test.dart) | Use in `MaterialApp.builder` and `WidgetsApp.builder`, moving between app and panel with Tab |
| [DevTools service](test/devtools_service_test.dart) | History only after changes, running tasks, restarts |
| [DevTools extension](devtools_extension/test/) | Rows of the timeline, filters, sorting, pause, lost connections, narrow windows |

## Migration

### From 2.x to 3.0.0

Nothing to change. The new major version marks the DevTools extension. The download grows from about 0.1 MB to 4 MB, your app does not.

### From 1.x to 2.0.0

| Change | What to do |
| --- | --- |
| `configure` no longer clears the history | Call `FlutterProfiler.clear()` where you relied on it, for example in the `setUp` of tests |
| CSV has the additional columns `id`, `parent_id` and `tags` at the end | Read columns by name, or ignore the last three |

All other calls stay the same.

### Older versions

Code written for 1.0.0 and 1.1.0 continues to work, apart from the changes above. Since 1.1.0 the history is limited to 1,000 entries and recording is off in release builds. JSON schema 3 in 1.2.0 added `detailed_statistics` and kept the existing fields. Since 1.3.0 the panel is in English. Pass `labels: ProfilerLabels.german()` to keep the German texts. Import `package:flutter_profiler/flutter_profiler.dart` instead of files under `src`.

## Roadmap

Possible next steps, without a fixed date:

- A filter for tags in the panel

Sinks for specific services stay out of the package, because each would add a dependency. Frame, GPU and memory profiling stay out of scope.

## License

Flutter Profiler is available under the [MIT License](LICENSE).

[Back to top](#flutter-profiler)
