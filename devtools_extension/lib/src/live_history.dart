import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_profiler/flutter_profiler.dart';

/// Calls a service extension of the app, such as `history` or `clear`.
typedef CallApp =
    Future<Map<String, dynamic>> Function(
      String method, [
      Map<String, String> arguments,
    ]);

/// Thrown while no app is connected that uses flutter_profiler.
class ProfilerUnavailable implements Exception {
  const ProfilerUnavailable();
}

/// The history of the connected app, updated once per second.
class LiveHistory extends ChangeNotifier {
  LiveHistory(this._call);

  final CallApp _call;
  Timer? _timer;
  bool _busy = false;
  bool _disposed = false;
  String? _revision;

  /// The latest history, or `null` before the first answer.
  Profiler? profiler;

  /// The tasks that had not finished at the last update, longest first.
  List<RunningTask> running = const [];

  /// Whether the app records new measurements.
  bool recording = true;

  /// Whether an app with flutter_profiler answered the last request.
  bool available = false;

  /// Describes an unexpected failure of the last request.
  String? error;

  /// Whether updates are stopped to look at the results.
  bool get paused => _timer == null;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => update());
    unawaited(update());
    notifyListeners();
  }

  void pause() {
    _timer?.cancel();
    _timer = null;
    notifyListeners();
  }

  /// Requests the current state; the history is sent only if it changed.
  Future<void> update() async {
    if (_busy) return;
    _busy = true;
    try {
      final answer = await _call('history', {'revision': ?_revision});
      // An answer that arrives after a pause must not replace the results.
      if (_disposed || paused && profiler != null) return;
      final history = answer['history'];
      if (history != null) {
        profiler = Profiler.fromTimelineJson(jsonEncode(history));
      }
      _revision = answer['revision'] as String?;
      recording = answer['enabled'] == true;
      running = [
        for (final task
            in (answer['running'] as List<dynamic>? ?? const [])
                .cast<Map<String, dynamic>>())
          RunningTask(
            key: task['key'] as String,
            elapsed: Duration(microseconds: task['elapsed_us'] as int),
            id: task['id'] as int,
            parentId: task['parent_id'] as int?,
            tags: (task['tags'] as Map<String, dynamic>? ?? const {})
                .cast<String, String>(),
          ),
      ];
      available = true;
      error = null;
    } on ProfilerUnavailable {
      // Keep the last results, for example after the app was closed.
      available = false;
      running = const [];
      error = null;
    } catch (failure) {
      available = false;
      running = const [];
      error = '$failure';
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Clears the history of the app.
  Future<void> clear() async {
    try {
      await _call('clear');
    } on Object catch (failure) {
      if (_disposed) return;
      error = failure is ProfilerUnavailable ? null : '$failure';
      notifyListeners();
      return;
    }
    if (_disposed) return;
    profiler = null;
    await update();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
