import 'profile_statistics.dart';

/// Limits for one task, checked with `checkBudgets`.
///
/// Limits that are `null` are not checked. A value equal to its limit is fine.
final class ProfileBudget {
  /// Creates limits for a task.
  const ProfileBudget({
    this.average,
    this.p50,
    this.p95,
    this.max,
    this.maxFailures,
    this.minCount = 1,
  });

  /// The highest allowed mean duration.
  final Duration? average;

  /// The highest allowed 50th percentile.
  final Duration? p50;

  /// The highest allowed 95th percentile.
  final Duration? p95;

  /// The highest allowed single duration.
  final Duration? max;

  /// The highest allowed number of failed measurements.
  final int? maxFailures;

  /// The number of measurements needed for a meaningful result.
  final int minCount;

  /// Compares [statistics] of the task [key] with these limits.
  ///
  /// Pass `null` for a task without measurements.
  List<BudgetViolation> check(String key, ProfileStatistics? statistics) {
    final count = statistics?.count ?? 0;
    final violations = <BudgetViolation>[];
    if (count < minCount) {
      violations.add(BudgetViolation._(
          key, '$count measurements, at least $minCount required'));
    }
    if (statistics == null) return violations;

    void checkDuration(String name, Duration actual, Duration? limit) {
      if (limit == null || actual <= limit) return;
      violations.add(BudgetViolation._(
          key, '$name ${_format(actual)} exceeds ${_format(limit)}'));
    }

    checkDuration('average', statistics.average, average);
    checkDuration('p50', statistics.p50, p50);
    checkDuration('p95', statistics.p95, p95);
    checkDuration('max', statistics.max, max);
    if (maxFailures case final limit? when statistics.failures > limit) {
      violations.add(BudgetViolation._(
          key, '${statistics.failures} failures exceed $limit'));
    }
    return violations;
  }
}

/// A limit of a [ProfileBudget] that a task did not meet.
final class BudgetViolation {
  const BudgetViolation._(this.key, this.message);

  /// The task name.
  final String key;

  /// Describes the measured value and its limit.
  final String message;

  @override
  String toString() => '$key: $message';
}

String _format(Duration duration) =>
    '${(duration.inMicroseconds / 1000).toStringAsFixed(3)}ms';
