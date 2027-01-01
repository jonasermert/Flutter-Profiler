import 'dart:developer' as dev;

import '../core/profiler.dart';
import '../models/profile_entry.dart';

/// Creates a sink that writes one line per measurement to a log.
///
/// Register it with [Profiler.addSink] or `FlutterProfiler.addSink`, and keep
/// the returned function to remove it again. Only measurements accepted by
/// [where] are written, or all of them by default.
///
/// Lines go to the logging view of Dart DevTools under [name]. Pass [output] to
/// send them elsewhere, for example `debugPrint` or your own logger.
ProfilerSink profileLogSink({
  String name = 'flutter_profiler',
  bool Function(ProfileEntry entry)? where,
  void Function(String line)? output,
}) =>
    (entry) {
      if (where != null && !where(entry)) return;
      if (output != null) {
        output('$entry');
      } else {
        dev.log('$entry', name: name, time: entry.timestamp);
      }
    };
