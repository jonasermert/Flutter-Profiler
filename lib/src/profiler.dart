import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:developer' as dev;

import 'package:flutter/foundation.dart';

import 'profile_budget.dart';
import 'profile_entry.dart';
import 'profile_statistics.dart';
import 'running_task.dart';

/// Receives every completed measurement, for example to forward it to a log.
///
/// It runs synchronously, so keep it short. Errors it throws are reported
/// through [FlutterError] and never reach the measured code.
typedef ProfilerSink = void Function(ProfileEntry entry);

/// Measures tasks independently and retains a bounded completion history.
///
/// Every instance has its own settings, history and running measurements. Most
/// apps use the shared instance behind `FlutterProfiler`; create your own to
/// isolate a test or a module.
///
/// State is local to the current isolate. Profiling is disabled in release
/// builds by default. Reports describe the retained history, not all-time data.
class Profiler {
  /// Creates a profiler with its own history.
  ///
  /// Throws [ArgumentError] for the same values as [configure].
  Profiler({
    bool enabled = !kReleaseMode,
    int maxEntries = 1000,
    int? maxEntriesPerTask,
    Duration slowThreshold = const Duration(milliseconds: 16),
    Map<String, Duration> slowThresholds = const {},
  }) {
    configure(
      enabled: enabled,
      maxEntries: maxEntries,
      maxEntriesPerTask: maxEntriesPerTask,
      slowThreshold: slowThreshold,
      slowThresholds: slowThresholds,
    );
  }

  final _manual = <String, ProfileMeasurement>{};
  final _active = <ProfileMeasurement>{};
  final _history = LinkedList<_Retained>();
  final _tasks = <String, _TaskHistory>{};
  final _asyncTraceWarnings = <String>{};
  final _sinks = <ProfilerSink>[];
  final _changes = StreamController<void>.broadcast();
  bool _enabled = !kReleaseMode;
  bool _notifyingSinks = false;
  bool _disposed = false;
  int _lastId = 0;
  int _maxEntries = 1000;
  int? _maxEntriesPerTask;
  Duration _slowThreshold = const Duration(milliseconds: 16);
  Map<String, Duration> _slowThresholds = const {};

  /// Asynchronous notifications after history or configuration changes.
  Stream<void> get changes => _changes.stream;

  /// Whether new measurements are recorded.
  ///
  /// Always false after [dispose].
  bool get enabled => _enabled && !_disposed;

  /// The maximum number of retained completed measurements.
  int get maxEntries => _maxEntries;

  /// The maximum number of retained measurements of one task, or `null`.
  ///
  /// Without this limit, frequent tasks can push rare ones out of the history.
  int? get maxEntriesPerTask => _maxEntriesPerTask;

  /// The default threshold used by [isSlow] for tasks without their own.
  Duration get slowThreshold => _slowThreshold;

  /// An unmodifiable view of the thresholds set for individual tasks.
  Map<String, Duration> get slowThresholds => _slowThresholds;

  /// The threshold that applies to [key].
  Duration thresholdFor(String key) => _slowThresholds[key] ?? _slowThreshold;

  /// The number of measurements awaiting completion in this isolate.
  int get activeCount => _active.length;

  /// A snapshot of the measurements awaiting completion, longest first.
  List<RunningTask> get running => List.unmodifiable([
        for (final measurement in _active)
          RunningTask(
            key: measurement.key,
            elapsed: measurement._watch.elapsed,
            id: measurement._id!,
            parentId: measurement._parentId,
            tags: Map.unmodifiable(measurement._tags),
          ),
      ]);

  /// Changes settings and keeps the history and running measurements.
  ///
  /// Lowering a limit removes the oldest entries. Turning recording off
  /// affects new measurements; running ones are still recorded when they stop.
  /// Call [clear] to discard history.
  ///
  /// [maxEntriesPerTask] keeps frequent tasks from pushing rare ones out of the
  /// history. [maxEntries] still limits all tasks together, so pass at least
  /// that value to lift the limit per task again.
  ///
  /// [slowThresholds] sets thresholds for individual task names and replaces
  /// all previous ones; other tasks use [slowThreshold].
  ///
  /// Throws [ArgumentError] for a nonpositive capacity, a negative threshold or
  /// a blank task name. Omitted settings keep their current values.
  void configure({
    bool? enabled,
    int? maxEntries,
    int? maxEntriesPerTask,
    Duration? slowThreshold,
    Map<String, Duration>? slowThresholds,
  }) {
    if (maxEntries != null && maxEntries <= 0) {
      throw ArgumentError.value(maxEntries, 'maxEntries', 'Must be positive');
    }
    if (maxEntriesPerTask != null && maxEntriesPerTask <= 0) {
      throw ArgumentError.value(
          maxEntriesPerTask, 'maxEntriesPerTask', 'Must be positive');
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
    _enabled = enabled ?? _enabled;
    _maxEntries = maxEntries ?? _maxEntries;
    _maxEntriesPerTask = maxEntriesPerTask ?? _maxEntriesPerTask;
    _slowThreshold = slowThreshold ?? _slowThreshold;
    if (slowThresholds != null) {
      _slowThresholds = Map.unmodifiable(slowThresholds);
    }
    _tasks.values.forEach(_limitTask);
    _limitHistory();
    _notifyChanges();
  }

  /// Starts a legacy named task; duplicate starts leave the original running.
  void start(String key, {Map<String, String> tags = const {}}) {
    _validateKey(key);
    if (!enabled || _manual.containsKey(key)) return;
    _manual[key] = begin(key, tags: tags);
  }

  /// Completes a named task; unknown names are harmless no-ops.
  void stop(String key) => _manual.remove(key)?.stop();

  /// Starts an independent task, including concurrent tasks with the same key.
  ///
  /// Prefer [trace] and [traceFuture] to ensure completion on exceptions. Use
  /// the methods of the returned handle to measure parts of the task.
  ProfileMeasurement begin(String key, {Map<String, String> tags = const {}}) =>
      _begin(key, tags, null);

  ProfileMeasurement _begin(
    String key,
    Map<String, String> tags,
    ProfileMeasurement? parent,
  ) {
    _validateKey(key);
    if (!enabled) {
      return ProfileMeasurement._(this, key, null, null, const {});
    }
    final measurement =
        ProfileMeasurement._(this, key, ++_lastId, parent, {...tags});
    _active.add(measurement);
    return measurement;
  }

  /// Measures synchronous work, preserving its return value and exceptions.
  ///
  /// Use [traceFuture] for asynchronous work. If [action] returns a [Future],
  /// only the time until it returns is measured, and debug builds print a
  /// warning once per task.
  T trace<T>(
    String key,
    T Function() action, {
    Map<String, String> tags = const {},
  }) =>
      _trace(begin(key, tags: tags), action);

  T _trace<T>(ProfileMeasurement measurement, T Function() action) {
    var failed = true;
    try {
      final result = action();
      failed = false;
      assert(() {
        if (_enabled &&
            result is Future &&
            _asyncTraceWarnings.add(measurement.key)) {
          debugPrint(
            'flutter_profiler: trace("${measurement.key}") returned a Future, so '
            'its waiting time and later errors are not measured. '
            'Use traceFuture instead.',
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
  Future<T> traceFuture<T>(
    String key,
    Future<T> Function() action, {
    Map<String, String> tags = const {},
  }) async =>
      _traceFuture(begin(key, tags: tags), action);

  Future<T> _traceFuture<T>(
    ProfileMeasurement measurement,
    Future<T> Function() action,
  ) async {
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
  List<ProfileEntry> get entries => List.unmodifiable(_retained);

  Iterable<ProfileEntry> get _retained => _history.map((item) => item.entry);

  /// An immutable legacy timeline snapshot, including immutable maps.
  List<Map<String, dynamic>> getTimeline() => List.unmodifiable(
        _retained
            .map((entry) => Map<String, dynamic>.unmodifiable(entry.toJson())),
      );

  /// Average milliseconds and sample counts in the retained history.
  Map<String, String> getReport() => Map.unmodifiable({
        for (final MapEntry(:key, value: task) in _tasks.entries)
          key: '${_averageMilliseconds(task.statistics)}ms '
              '(x${task.statistics.count})',
      });

  /// Statistics grouped by task name over the retained history.
  ///
  /// Results are cached until a task's retained measurements change.
  Map<String, ProfileStatistics> getStatistics() => Map.unmodifiable({
        for (final MapEntry(:key, value: task) in _tasks.entries)
          key: task.statistics,
      });

  /// Statistics for [key], or `null` when it has no retained measurements.
  ProfileStatistics? statisticsFor(String key) => _tasks[key]?.statistics;

  /// Whether the latest retained sample strictly exceeds [thresholdFor] [key].
  bool isSlow(String key) {
    final task = _tasks[key];
    return task != null && task.latest.elapsed > thresholdFor(key);
  }

  /// The number of retained samples that strictly exceed [thresholdFor] [key].
  int slowCountFor(String key) =>
      _tasks[key]?.countAbove(thresholdFor(key)) ?? 0;

  /// Compares the retained history with [budgets] by task name.
  ///
  /// Returns one violation per exceeded limit, and none if all are met. A task
  /// with fewer measurements than [ProfileBudget.minCount] is a violation too.
  List<BudgetViolation> checkBudgets(Map<String, ProfileBudget> budgets) => [
        for (final MapEntry(:key, value: budget) in budgets.entries)
          ...budget.check(key, statisticsFor(key)),
      ];

  /// Exports legacy fields with precise timeline and detailed statistics.
  String exportTimelineJson() => jsonEncode({
        'schema_version': 3,
        'export_date': DateTime.now().toUtc().toIso8601String(),
        'max_entries': _maxEntries,
        if (_maxEntriesPerTask case final limit?) 'max_entries_per_task': limit,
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
        'raw_timeline': _retained.map((entry) => entry.toJson()).toList(),
      });

  /// Exports the retained timeline as CSV with a header row.
  ///
  /// Tags are written as a JSON object, or left empty.
  String exportCsv() {
    final buffer =
        StringBuffer('key,duration_us,timestamp,failed,id,parent_id,tags\n');
    for (final entry in _retained) {
      buffer
        ..write(_escapeCsv(entry.key))
        ..write(',${entry.elapsed.inMicroseconds},')
        ..write(_escapeCsv(entry.timestamp.toIso8601String()))
        ..write(',${entry.failed},${entry.id},${entry.parentId ?? ''},')
        ..write(entry.tags.isEmpty ? '' : _escapeCsv(jsonEncode(entry.tags)))
        ..write('\n');
    }
    return buffer.toString();
  }

  /// Discards history and cancels active measurements without late results.
  void clear() {
    for (final measurement in _active.toList()) {
      measurement._cancel();
    }
    _active.clear();
    _manual.clear();
    _history.clear();
    _tasks.clear();
    _asyncTraceWarnings.clear();
    _notifyChanges();
  }

  /// Calls [sink] for every measurement completed from now on.
  ///
  /// Measurements that a sink itself records synchronously with this profiler
  /// are kept in the history but not passed to sinks, which avoids endless
  /// loops. Do not measure asynchronous work of a sink with the same profiler.
  void addSink(ProfilerSink sink) => _sinks.add(sink);

  /// Stops calling [sink]; unknown sinks are ignored.
  void removeSink(ProfilerSink sink) => _sinks.remove(sink);

  /// Discards all data and stops recording permanently.
  ///
  /// Measured callbacks still run afterwards.
  void dispose() {
    if (_disposed) return;
    clear();
    _disposed = true;
    _sinks.clear();
    unawaited(_changes.close());
  }

  void _notifyChanges() {
    if (!_disposed) _changes.add(null);
  }

  void _notifySinks(ProfileEntry entry) {
    if (_sinks.isEmpty || _notifyingSinks) return;
    _notifyingSinks = true;
    try {
      for (final sink in List.of(_sinks)) {
        try {
          sink(entry);
        } catch (error, stackTrace) {
          FlutterError.reportError(FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'flutter_profiler',
            context: ErrorDescription('while passing a measurement to a sink'),
          ));
        }
      }
    } finally {
      _notifyingSinks = false;
    }
  }

  void _limitTask(_TaskHistory task) {
    final limit = _maxEntriesPerTask;
    while (limit != null && task.length > limit) {
      task.removeOldest();
    }
  }

  void _limitHistory() {
    while (_history.length > _maxEntries) {
      // The oldest entry of all is also the oldest one of its task.
      final key = _history.first.entry.key;
      final task = _tasks[key]!..removeOldest();
      if (task.length == 0) _tasks.remove(key);
    }
  }

  static void _validateKey(String key) {
    if (key.trim().isEmpty) {
      throw ArgumentError.value(key, 'key', 'Must not be blank');
    }
  }

  void _complete(ProfileMeasurement measurement, bool failed) {
    if (!_active.remove(measurement)) return;
    final entry = ProfileEntry(
      key: measurement.key,
      elapsed: measurement._watch.elapsed,
      timestamp: DateTime.now().toUtc(),
      failed: failed,
      id: measurement._id!,
      parentId: measurement._parentId,
      tags: Map.unmodifiable(measurement._tags),
    );
    final retained = _Retained(entry);
    _history.add(retained);
    final task = _tasks.putIfAbsent(entry.key, () => _TaskHistory(entry.key))
      ..add(retained);
    _limitTask(task);
    _limitHistory();
    _notifyChanges();
    _notifySinks(entry);
  }
}

/// A history item that can be removed from the middle at constant cost.
final class _Retained extends LinkedListEntry<_Retained> {
  _Retained(this.entry);

  final ProfileEntry entry;
}

/// The retained measurements of one task with lazily calculated statistics.
class _TaskHistory {
  _TaskHistory(this._key);

  final String _key;
  final _items = Queue<_Retained>();
  ProfileStatistics? _statistics;
  (Duration, int)? _slow;

  int get length => _items.length;

  ProfileEntry get latest => _items.last.entry;

  ProfileStatistics get statistics => _statistics ??=
      _calculateStatistics(_key, _items.map((item) => item.entry));

  int countAbove(Duration threshold) {
    if (_slow case (final previous, final count) when previous == threshold) {
      return count;
    }
    final count = _items.where((item) => item.entry.elapsed > threshold).length;
    _slow = (threshold, count);
    return count;
  }

  void add(_Retained item) {
    _items.add(item);
    _discardResults();
  }

  /// Removes the oldest measurement here and from the whole history.
  void removeOldest() {
    _items.removeFirst().unlink();
    _discardResults();
  }

  void _discardResults() {
    _statistics = null;
    _slow = null;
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
///
/// [begin], [trace] and [traceFuture] measure parts of this task. Their entries
/// refer to it through [ProfileEntry.parentId], and Dart DevTools shows them
/// nested while this task is running.
final class ProfileMeasurement {
  ProfileMeasurement._(
    this._profiler,
    this.key,
    this._id,
    ProfileMeasurement? parent,
    this._tags,
  ) : _parentId = parent?._id {
    if (_id != null) {
      _timeline = dev.TimelineTask(parent: parent?._timeline)
        ..start(key, arguments: _tags.isEmpty ? null : {..._tags});
      _watch.start();
    }
  }

  final Profiler _profiler;

  /// The task name assigned when this handle was created.
  final String key;

  /// Identifies the recorded entry; null when recording was off.
  final int? _id;
  final int? _parentId;
  final Map<String, String> _tags;
  final Stopwatch _watch = Stopwatch();
  dev.TimelineTask? _timeline;
  bool _finished = false;

  /// Starts an independent part of this task, as in [Profiler.begin].
  ProfileMeasurement begin(String key, {Map<String, String> tags = const {}}) =>
      _profiler._begin(key, tags, this);

  /// Measures a synchronous part of this task, as in [Profiler.trace].
  T trace<T>(
    String key,
    T Function() action, {
    Map<String, String> tags = const {},
  }) =>
      _profiler._trace(begin(key, tags: tags), action);

  /// Measures an asynchronous part of this task, as in [Profiler.traceFuture].
  Future<T> traceFuture<T>(
    String key,
    Future<T> Function() action, {
    Map<String, String> tags = const {},
  }) async =>
      _profiler._traceFuture(begin(key, tags: tags), action);

  /// Finishes this task once, optionally marking an application failure.
  ///
  /// [tags] adds details known only at the end and replaces equal names.
  void stop({bool failed = false, Map<String, String> tags = const {}}) {
    if (_finished) return;
    if (_id != null) _tags.addAll(tags);
    _cancel(tags);
    _profiler._complete(this, failed);
  }

  void _cancel([Map<String, String> tags = const {}]) {
    _finished = true;
    _watch.stop();
    _timeline?.finish(arguments: tags.isEmpty ? null : {...tags});
    _timeline = null;
  }
}
