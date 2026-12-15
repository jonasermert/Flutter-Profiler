/// Immutable summary statistics for one task in the retained history.
final class ProfileStatistics {
  /// Creates a summary of completed measurements for [key].
  const ProfileStatistics({
    required this.key,
    required this.count,
    required this.failures,
    required this.min,
    required this.max,
    required this.average,
    required this.p50,
    required this.p95,
    required this.total,
  });

  /// The task name shared by the summarized measurements.
  final String key;

  /// The number of retained measurements for this task.
  final int count;

  /// The number of retained measurements that failed.
  final int failures;

  /// The shortest retained measurement.
  final Duration min;

  /// The longest retained measurement.
  final Duration max;

  /// The arithmetic mean, truncated to whole microseconds.
  final Duration average;

  /// The 50th percentile using the nearest-rank method.
  final Duration p50;

  /// The 95th percentile using the nearest-rank method.
  final Duration p95;

  /// The sum of retained measurement durations.
  final Duration total;

  /// Returns a fresh JSON-compatible snapshot with durations in microseconds.
  Map<String, Object> toJson() => {
        'key': key,
        'count': count,
        'failures': failures,
        'min_us': min.inMicroseconds,
        'max_us': max.inMicroseconds,
        'average_us': average.inMicroseconds,
        'p50_us': p50.inMicroseconds,
        'p95_us': p95.inMicroseconds,
        'total_us': total.inMicroseconds,
      };
}
