# Changelog

## Unreleased

- Sample all running tasks at the same instant so a nested task cannot appear to have run longer than its parent.

## 3.0.0

- Add an extension for Dart DevTools: a timeline with nested and overlapping tasks, statistics, details of every run, filters, pause and export. It works without additional code for everything recorded with `FlutterProfiler`.
- No breaking changes. The package download grows to about 4 MB, because it contains the extension. The size of your app does not change.

## 2.3.0

- Load a JSON export with `Profiler.fromTimelineJson` and compare two histories with `compareWith`. `ProfileEntry.fromJson` reads single measurements.
- Measure work in a background isolate with `traceCompute`. Tasks measured there become parts. `addEntries` accepts measurements from isolates you manage yourself.
- Measure how long pages take to open with `ProfilerNavigatorObserver`.

## 2.2.0

- Add `maxEntriesPerTask`, so that frequent tasks no longer push rare ones out of the history. It is off by default.
- Show tasks in the panel that have been running for at least one second. `running` returns all unfinished measurements.
- Show how many retained runs of a task were slow, not only whether the latest one was. `slowCountFor` returns the number.
- Filter the panel by task name, or show only tasks with slow or failed runs.
- Panel text: a slow task now reads `Slow 3` instead of `Slow`. Adjust tests that look for the old text. With six or more tasks, the panel contains a second `Scrollable`.

## 2.1.1

- Show the diagrams of the README as images. pub.dev displayed their source code before.
- Add topics for the search on pub.dev.
- Add a contribution guide.

The code of the package is unchanged.

## 2.1.0

- Tap a task in the panel to see its last three runs with their tags, failures and parts. A run that is part of another task names it.
- Add `profileLogSink` to write measurements to the logging view of Dart DevTools or to your own output.
- `ProfileEntry.toString` returns a readable line with duration, failure and tags.
- Add texts for the new details to `ProfilerLabels`.

## 2.0.0

**Breaking changes**

- `FlutterProfiler.configure` keeps the history and running measurements. Call `FlutterProfiler.clear()` as well if you relied on the reset. Lowering `maxEntries` removes the oldest entries.
- CSV exports have three more columns at the end: `id`, `parent_id` and `tags`.

**New**

- Add `Profiler` for separate instances with their own settings and history. `FlutterProfiler` forwards to the shared `FlutterProfiler.instance`. `ProfilerOverlay` and `Future.profiled` accept a `profiler`.
- Add `begin`, `trace` and `traceFuture` to `ProfileMeasurement` to measure parts of a task. Entries have an `id` and a `parentId`, and Dart DevTools receives the same nesting.
- Add `tags` to measurements, entries, exports and the DevTools timeline.
- Add `addSink` and `removeSink` to forward completed measurements.
- Add `ProfileBudget` and `checkBudgets` to check durations and failures in tests.

JSON exports contain the additional fields `id`, `parent_id` and `tags`; the schema version stays 3.

## 1.3.0

The panel is now in English by default. Pass `labels: ProfilerLabels.german()` to keep the German texts, or `ProfilerLabels(...)` to change individual ones.

- Add `initiallyExpanded`, `alignment` and `initialSort` to `ProfilerOverlay`, and a button that orders tasks by p95 or total time.
- Add a CSV export to the panel with an optional `onExportCsv` callback.
- Wait for futures returned by `onExport` before reporting success, and report their errors.
- Add `slowThresholds` for individual tasks to `FlutterProfiler.configure`, along with `thresholdFor`. JSON exports list them in the additional field `slow_thresholds_us`; the schema version stays 3.
- Make the panel reachable with Tab when it is used in an app `builder`. Previously the focus stayed within the current page.
- Print a warning in debug builds when `trace` receives an asynchronous callback.
- Cache statistics per task, update the panel at most every 100 ms and skip its calculations while it is collapsed.

Reports and statistics now list tasks in the order in which they were first recorded, even after their oldest measurements were removed.

## 1.2.2

Fix `ProfilerOverlay` crashing with "No Overlay widget found" when used in `MaterialApp.builder`, the setup shown in the README and the example. The panel no longer depends on Material, so it also works in `CupertinoApp` and `WidgetsApp`. This removes the deprecated `package:flutter/material.dart` import while Flutter 3.16 stays supported. Measurements, exports and the public API are unchanged. The collapse button keeps its description for screen readers but no longer shows a visual tooltip.

## 1.2.1

Make the README English-only and update installation instructions for the pub.dev release.

## 1.2.0

Per-Task-Statistiken ergänzen Anzahl, Fehler, Minimum, Maximum, Mittelwert, p50, p95 und Gesamtzeit aus der begrenzten Historie. JSON-Exporte verwenden Schema 3 und ergänzen `detailed_statistics`, ohne die bisherigen Felder zu entfernen. Ein CSV-Export mit korrekt maskierten Tasknamen und die Future-Erweiterung `.profiled(key)` erweitern die öffentliche API.

Das Live-Overlay zeigt p95 und Fehleranzahl pro Task. Das Beispiel demonstriert eine profiled Future und eine fehlschlagende Anfrage. Die README wurde zweisprachig neu strukturiert und beschreibt Installation, API, Exporte, Tests und Architektur. Das Package steht unter der MIT-Lizenz und wird erstmals auf pub.dev veröffentlicht.

## 1.1.0

Die Profiler-Implementierungen wurden zusammengeführt. Unabhängige TimelineTask-Messungen unterstützen parallele und verschachtelte Aufgaben mit identischen Namen. trace ergänzt synchrones Profiling, begin liefert unabhängig abschließbare Handles, und traceFuture bewahrt Rückgabewerte sowie ursprüngliche Fehler und Stacktraces. Fehlgeschlagene Aufgaben werden im Export gekennzeichnet.

Die Messdaten behalten Mikrosekundenpräzision. entries und getTimeline liefern unveränderliche Snapshots. Eine konfigurierbare, standardmäßig auf 1000 Abschlüsse begrenzte Historie ersetzt unbegrenzt wachsende Statistiklisten. Berichte beziehen sich auf diese Historie und zeigen drei Nachkommastellen. clear und configure verwerfen laufende Aufgaben zuverlässig. Release-Aufzeichnung ist standardmäßig deaktiviert.

Das Live-Overlay aktualisiert sich ereignisgesteuert, unterstützt Tastaturbedienung, große Schrift und kleine Ansichten, zeigt einen Leerzustand und erlaubt Reset sowie Zwischenablage-Export mit Rückmeldung und Fehlerbehandlung. Es ist auch im Profile-Modus verfügbar und lässt sich ausdrücklich ausblenden.

Die defekten Platzhaltertests und Beispiele wurden durch Regressionstests und eine startbare Web-Demo ersetzt. Flutter-Lints, korrekte Repository-Metadaten, deutsche API-Dokumentation und GitHub Actions für Analyse, Tests, Formatierung und Demo-Build wurden ergänzt. Die unterstützte Untergrenze ist Flutter 3.16 mit Dart 3.2.

## 1.0.0

Erste Version.
