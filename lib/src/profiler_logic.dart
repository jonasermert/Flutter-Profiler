import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:developer' as dev;

import 'package:flutter/foundation.dart';

import 'profile_entry.dart';
import 'profile_statistics.dart';

/// Measures tasks independently and retains a bounded completion history.
///
/// State is local to the current isolate. Profiling is disabled in release
/// builds by default. Reports describe the retained history, not all-time data.
class FlutterProfiler {
  FlutterProfiler._();

  static final _manual = <String, ProfileMeasurement>{};
  static final _active = <ProfileMeasurement>{};
  static final _entries = Queue<ProfileEntry>();
  static final _tasks = <String, _TaskHistory>{};
  static final _asyncTraceWarnings = <String>{};
  static final _changes = StreamController<void>.broadcast();
  static bool _enabled = !kReleaseMode;
  static int _maxEntries = 1000;
  static Duration _slowThreshold = const Duration(milliseconds: 16);
  static Map<String, Duration> _slowThresholds = const {};

  /// Legacy 60 Hz heuristic; task duration is not a frame-jank measurement.
  static const int kPerformanceThreshold = 16;

  /// Asynchronous notifications after history or configuration changes.
  static Stream<void> get changes => _changes.stream;

  /// Whether new measurements are recorded.
  static bool get enabled => _enabled;

  /// The maximum number of retained completed measurements.
  static int get maxEntries => _maxEntries;

  /// The default threshold used by [isSlow] for tasks without their own.
  static Duration get slowThreshold => _slowThreshold;

  /// An unmodifiable view of the thresholds set for individual tasks.
  static Map<String, Duration> get slowThresholds => _slowThresholds;

  /// The threshold that applies to [key].
  static Duration thresholdFor(String key) =>
      _slowThresholds[key] ?? _slowThreshold;

  /// The number of measurements awaiting completion in this isolate.
  static int get activeCount => _active.length;

  /// Configures profiling and clears history and running measurements.
  ///
  /// [slowThresholds] sets thresholds for individual task names and replaces
  /// all previous ones; other tasks use [slowThreshold].
  ///
  /// Throws [ArgumentError] for a nonpositive capacity, a negative threshold or
  /// a blank task name. Omitted settings keep their current values.
  static void configure({
    bool? enabled,
    int? maxEntries,
    Duration? slowThreshold,
    Map<String, Duration>? slowThresholds,
  }) {
    if (maxEntries != null && maxEntries <= 0) {
      throw ArgumentError.value(maxEntries, 'maxEntries', 'Must be positive');
    }
    if (slowThreshold != null && slowThreshold.isNegative) {
      throw ArgumentError.value(slowThreshold, 'slowThreshold');
    }
    slowThresholds?.forEach((key, threshold) {
      _validateKey(key);
      if (threshold.isNegative) {
        throw ArgumentError.value(threshold, 'slowThresholds[$key]');
      }
    });
    clear();
    _enabled = enabled ?? _enabled;
    _maxEntries = maxEntries ?? _maxEntries;
    _slowThreshold = slowThreshold ?? _slowThreshold;
    if (slowThresholds != null) {
      _slowThresholds = Map.unmodifiable(slowThresholds);
    }
    _changes.add(null);
  }

  /// Starts a legacy named task; duplicate starts leave the original running.
  static void start(String key) {
    _validateKey(key);
    if (!_enabled || _manual.containsKey(key)) return;
    _manual[key] = begin(key);
  }

  /// Completes a named task; unknown names are harmless no-ops.
  static void stop(String key) => _manual.remove(key)?.stop();

  /// Starts an independent task, including concurrent tasks with the same key.
  ///
  /// Prefer [trace] and [traceFuture] to ensure completion on exceptions.
  static ProfileMeasurement begin(String key) {
    _validateKey(key);
    final measurement = ProfileMeasurement._(key, _enabled);
    if (_enabled) _active.add(measurement);
    return measurement;
  }

  /// Measures synchronous work, preserving its return value and exceptions.
  ///
  /// Use [traceFuture] for asynchronous work. If [action] returns a [Future],
  /// only the time until it returns is measured, and debug builds print a
  /// warning once per task.
  static T trace<T>(String key, T Function() action) {
    final measurement = begin(key);
    var failed = true;
    try {
      final result = action();
      failed = false;
      assert(() {
        if (_enabled && result is Future && _asyncTraceWarnings.add(key)) {
          debugPrint(
            'flutter_profiler: trace("$key") returned a Future, so its waiting '
            'time and later errors are not measured. Use traceFuture instead.',
          );
        }
        return true;
      }());
      return result;
    } finally {
      measurement.stop(failed: failed);
    }
  }

  /// Measures asynchronous work without collisions between concurrent calls.
  ///
  /// The original error and stack trace propagate unchanged.
  static Future<T> traceFuture<T>(
      String key, Future<T> Function() action) async {
    final measurement = begin(key);
    var failed = true;
    try {
      final result = await action();
      failed = false;
      return result;
    } finally {
      measurement.stop(failed: failed);
    }
  }

  /// An immutable snapshot of completed measurements in completion order.
  static List<ProfileEntry> get entries => List.unmodifiable(_entries);

  /// An immutable legacy timeline snapshot, including immutable maps.
  static List<Map<String, dynamic>> getTimeline() => List.unmodifiable(
        _entries
            .map((entry) => Map<String, dynamic>.unmodifiable(entry.toJson())),
      );

  /// Average milliseconds and sample counts in the retained history.
  static Map<String, String> getReport() => Map.unmodifiable({
        for (final MapEntry(:key, value: task) in _tasks.entries)
          key: '${_averageMilliseconds(task.statistics)}ms '
              '(x${task.statistics.count})',
      });

  /// Statistics grouped by task name over the retained history.
  ///
  /// Results are cached until a task's retained measurements change.
  static Map<String, ProfileStatistics> getStatistics() => Map.unmodifiable({
        for (final MapEntry(:key, value: task) in _tasks.entries)
          key: task.statistics,
      });

  /// Statistics for [key], or `null` when it has no retained measurements.
  static ProfileStatistics? statisticsFor(String key) =>
      _tasks[key]?.statistics;

  /// Whether the latest retained sample strictly exceeds [thresholdFor] [key].
  static bool isSlow(String key) {
    final task = _tasks[key];
    return task != null && task.latest.elapsed > thresholdFor(key);
  }

  /// Exports legacy fields with precise timeline and detailed statistics.
  static String exportTimelineJson() => jsonEncode({
        'schema_version': 3,
        'export_date': DateTime.now().toUtc().toIso8601String(),
        'max_entries': _maxEntries,
        'slow_threshold_us': _slowThreshold.inMicroseconds,
        'slow_thresholds_us': {
          for (final item in _slowThresholds.entries)
            item.key: item.value.inMicroseconds,
        },
        'statistics': getReport(),
        'detailed_statistics': {
          for (final item in getStatistics().entries)
            item.key: item.value.toJson(),
        },
        'raw_timeline': _entries.map((entry) => entry.toJson()).toList(),
      });

  /// Exports the retained timeline as CSV with a header row.
  static String exportCsv() {
    final buffer = StringBuffer('key,duration_us,timestamp,failed\n');
    for (final entry in _entries) {
      buffer
        ..write(_escapeCsv(entry.key))
        ..write(',${entry.elapsed.inMicroseconds},')
        ..write(_escapeCsv(entry.timestamp.toIso8601String()))
        ..write(',${entry.failed}\n');
    }
    return buffer.toString();
  }

  /// Discards history and cancels active measurements without late results.
  static void clear() {
    for (final measurement in _active.toList()) {
      measurement._cancel();
    }
    _active.clear();
    _manual.clear();
    _entries.clear();
    _tasks.clear();
    _asyncTraceWarnings.clear();
    _changes.add(null);
  }

  static void _validateKey(String key) {
    if (key.trim().isEmpty) {
      throw ArgumentError.value(key, 'key', 'Must not be blank');
    }
  }

  static void _complete(ProfileMeasurement measurement, bool failed) {
    if (!_active.remove(measurement)) return;
    final entry = ProfileEntry(
      key: measurement.key,
      elapsed: measurement._watch.elapsed,
      timestamp: DateTime.now().toUtc(),
      failed: failed,
    );
    _entries.add(entry);
    _tasks.putIfAbsent(entry.key, () => _TaskHistory(entry.key)).add(entry);
    while (_entries.length > _maxEntries) {
      final key = _entries.removeFirst().key;
      final task = _tasks[key]!..removeOldest();
      if (task.isEmpty) _tasks.remove(key);
    }
    _changes.add(null);
  }
}

/// The retained measurements of one task with lazily calculated statistics.
class _TaskHistory {
  _TaskHistory(this._key);

  final String _key;
  final _entries = Queue<ProfileEntry>();
  ProfileStatistics? _statistics;

  bool get isEmpty => _entries.isEmpty;

  ProfileEntry get latest => _entries.last;

  ProfileStatistics get statistics =>
      _statistics ??= _calculateStatistics(_key, _entries);

  void add(ProfileEntry entry) {
    _entries.add(entry);
    _statistics = null;
  }

  void removeOldest() {
    _entries.removeFirst();
    _statistics = null;
  }
}

String _averageMilliseconds(ProfileStatistics statistics) =>
    (statistics.total.inMicroseconds / statistics.count / 1000)
        .toStringAsFixed(3);

String _escapeCsv(String value) {
  if (!value.contains(RegExp('[,"\r\n]'))) return value;
  return '"${value.replaceAll('"', '""')}"';
}

ProfileStatistics _calculateStatistics(
    String key, Iterable<ProfileEntry> entries) {
  final durations =
      entries.map((entry) => entry.elapsed.inMicroseconds).toList()..sort();
  final total = durations.fold<int>(0, (sum, duration) => sum + duration);
  final count = durations.length;
  final p50Rank = (count * 50 + 99) ~/ 100;
  final p95Rank = (count * 95 + 99) ~/ 100;

  return ProfileStatistics(
    key: key,
    count: count,
    failures: entries.where((entry) => entry.failed).length,
    min: Duration(microseconds: durations.first),
    max: Duration(microseconds: durations.last),
    average: Duration(microseconds: total ~/ count),
    p50: Duration(microseconds: durations[p50Rank - 1]),
    p95: Duration(microseconds: durations[p95Rank - 1]),
    total: Duration(microseconds: total),
  );
}

/// An independent measurement handle; [stop] is idempotent.
final class ProfileMeasurement {
  ProfileMeasurement._(this.key, bool enabled) {
    if (enabled) {
      _timeline = dev.TimelineTask()..start(key);
      _watch.start();
    }
  }

  /// The task name assigned when this handle was created.
  final String key;
  final Stopwatch _watch = Stopwatch();
  dev.TimelineTask? _timeline;
  bool _finished = false;

  /// Finishes this task once, optionally marking an application failure.
  void stop({bool failed = false}) {
    if (_finished) return;
    _cancel();
    FlutterProfiler._complete(this, failed);
  }

  void _cancel() {
    _finished = true;
    _watch.stop();
    _timeline?.finish();
    _timeline = null;
  }
}
