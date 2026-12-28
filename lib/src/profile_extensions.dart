import 'profiler.dart';
import 'profiler_logic.dart';

/// Adds a convenience method for profiling the completion of a future.
extension ProfiledFuture<T> on Future<T> {
  /// Measures this future's completion while preserving its result or error.
  ///
  /// Records with [profiler], or with [FlutterProfiler.instance] by default.
  Future<T> profiled(
    String key, {
    Map<String, String> tags = const {},
    Profiler? profiler,
  }) =>
      (profiler ?? FlutterProfiler.instance)
          .traceFuture(key, () => this, tags: tags);
}
