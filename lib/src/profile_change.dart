import 'profile_entry.dart';
import 'profile_statistics.dart';

/// The difference between two histories for one task.
///
/// Created by `Profiler.compareWith`.
final class ProfileChange {
  /// Creates a comparison; at least one of the statistics must be given.
  const ProfileChange({
    required this.key,
    required this.before,
    required this.after,
  }) : assert(before != null || after != null);

  /// The task name.
  final String key;

  /// The earlier statistics, or `null` for a new task.
  final ProfileStatistics? before;

  /// The later statistics, or `null` for a task that no longer runs.
  final ProfileStatistics? after;

  /// How much the average grew; negative if the task became faster.
  Duration? get averageDifference => _difference((task) => task.average);

  /// How much the 50th percentile grew; negative if the task became faster.
  Duration? get p50Difference => _difference((task) => task.p50);

  /// How much the 95th percentile grew; negative if the task became faster.
  Duration? get p95Difference => _difference((task) => task.p95);

  Duration? _difference(Duration Function(ProfileStatistics task) value) =>
      switch ((before, after)) {
        (final before?, final after?) => value(after) - value(before),
        _ => null,
      };

  /// One readable line, such as
  /// `API: p50 80.000ms → 60.000ms (-25%) · p95 … · x10 → x12`.
  @override
  String toString() {
    final before = this.before, after = this.after;
    if (before == null) return '$key: new · ${_describe(after!)}';
    if (after == null) return '$key: missing · before ${_describe(before)}';
    return [
      '$key: p50 ${_change(before.p50, after.p50)}',
      'p95 ${_change(before.p95, after.p95)}',
      'x${before.count} → x${after.count}',
      if (before.failures > 0 || after.failures > 0)
        'failures ${before.failures} → ${after.failures}',
    ].join(' · ');
  }

  static String _describe(ProfileStatistics task) =>
      'p50 ${formatMilliseconds(task.p50)} · '
      'p95 ${formatMilliseconds(task.p95)} · x${task.count}';

  static String _change(Duration before, Duration after) {
    final text = '${formatMilliseconds(before)} → ${formatMilliseconds(after)}';
    if (before == Duration.zero) return text;
    final percent =
        ((after - before).inMicroseconds / before.inMicroseconds * 100).round();
    return '$text (${percent > 0 ? '+' : ''}$percent%)';
  }
}
