import 'package:flutter/foundation.dart' show ComputeCallback;

import '../integrations/devtools_service.dart';
import '../models/profile_budget.dart';
import '../models/profile_change.dart';
import '../models/profile_entry.dart';
import '../models/profile_statistics.dart';
import '../models/running_task.dart';
import 'profiler.dart';

/// Static access to one [Profiler] shared by the whole app.
///
/// Every method forwards to [instance].
class FlutterProfiler {
  FlutterProfiler._();

  /// The shared profiler used by this class and, by default, by the overlay.
  ///
  /// The DevTools extension of this package shows its history.
  static final Profiler instance = _createInstance();

  static Profiler _createInstance() {
    final profiler = Profiler();
    registerDevToolsService(profiler);
    return profiler;
  }

  /// Legacy 60 Hz heuristic; task duration is not a frame-jank measurement.
  static const int kPerformanceThreshold = 16;

  /// See [Profiler.changes].
  static Stream<void> get changes => instance.changes;

  /// See [Profiler.enabled].
  static bool get enabled => instance.enabled;

  /// See [Profiler.maxEntries].
  static int get maxEntries => instance.maxEntries;

  /// See [Profiler.maxEntriesPerTask].
  static int? get maxEntriesPerTask => instance.maxEntriesPerTask;

  /// See [Profiler.slowThreshold].
  static Duration get slowThreshold => instance.slowThreshold;

  /// See [Profiler.slowThresholds].
  static Map<String, Duration> get slowThresholds => instance.slowThresholds;

  /// See [Profiler.activeCount].
  static int get activeCount => instance.activeCount;

  /// See [Profiler.running].
  static List<RunningTask> get running => instance.running;

  /// See [Profiler.entries].
  static List<ProfileEntry> get entries => instance.entries;

  /// See [Profiler.thresholdFor].
  static Duration thresholdFor(String key) => instance.thresholdFor(key);

  /// See [Profiler.configure].
  static void configure({
    bool? enabled,
    int? maxEntries,
    int? maxEntriesPerTask,
    Duration? slowThreshold,
    Map<String, Duration>? slowThresholds,
  }) =>
      instance.configure(
        enabled: enabled,
        maxEntries: maxEntries,
        maxEntriesPerTask: maxEntriesPerTask,
        slowThreshold: slowThreshold,
        slowThresholds: slowThresholds,
      );

  /// See [Profiler.start].
  static void start(String key, {Map<String, String> tags = const {}}) =>
      instance.start(key, tags: tags);

  /// See [Profiler.stop].
  static void stop(String key) => instance.stop(key);

  /// See [Profiler.begin].
  static ProfileMeasurement begin(String key,
          {Map<String, String> tags = const {}}) =>
      instance.begin(key, tags: tags);

  /// See [Profiler.trace].
  static T trace<T>(String key, T Function() action,
          {Map<String, String> tags = const {}}) =>
      instance.trace(key, action, tags: tags);

  /// See [Profiler.traceFuture].
  static Future<T> traceFuture<T>(String key, Future<T> Function() action,
          {Map<String, String> tags = const {}}) =>
      instance.traceFuture(key, action, tags: tags);

  /// See [Profiler.traceCompute].
  static Future<R> traceCompute<M, R>(
          String key, ComputeCallback<M, R> callback, M message,
          {Map<String, String> tags = const {}}) =>
      instance.traceCompute(key, callback, message, tags: tags);

  /// See [Profiler.addEntries].
  static void addEntries(Iterable<ProfileEntry> entries) =>
      instance.addEntries(entries);

  /// See [Profiler.compareWith].
  static List<ProfileChange> compareWith(Profiler earlier) =>
      instance.compareWith(earlier);

  /// See [Profiler.getTimeline].
  static List<Map<String, dynamic>> getTimeline() => instance.getTimeline();

  /// See [Profiler.getReport].
  static Map<String, String> getReport() => instance.getReport();

  /// See [Profiler.getStatistics].
  static Map<String, ProfileStatistics> getStatistics() =>
      instance.getStatistics();

  /// See [Profiler.statisticsFor].
  static ProfileStatistics? statisticsFor(String key) =>
      instance.statisticsFor(key);

  /// See [Profiler.isSlow].
  static bool isSlow(String key) => instance.isSlow(key);

  /// See [Profiler.slowCountFor].
  static int slowCountFor(String key) => instance.slowCountFor(key);

  /// See [Profiler.checkBudgets].
  static List<BudgetViolation> checkBudgets(
          Map<String, ProfileBudget> budgets) =>
      instance.checkBudgets(budgets);

  /// See [Profiler.exportTimelineJson].
  static String exportTimelineJson() => instance.exportTimelineJson();

  /// See [Profiler.exportCsv].
  static String exportCsv() => instance.exportCsv();

  /// See [Profiler.addSink].
  static void addSink(ProfilerSink sink) => instance.addSink(sink);

  /// See [Profiler.removeSink].
  static void removeSink(ProfilerSink sink) => instance.removeSink(sink);

  /// See [Profiler.clear].
  static void clear() => instance.clear();
}
