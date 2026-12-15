import 'profiler_logic.dart';

/// Adds a convenience method for profiling the completion of a future.
extension ProfiledFuture<T> on Future<T> {
  /// Measures this future's completion while preserving its result or error.
  Future<T> profiled(String key) =>
      FlutterProfiler.traceFuture(key, () => this);
}
