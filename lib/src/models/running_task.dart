/// An immutable snapshot of a measurement that has not finished yet.
final class RunningTask {
  /// Creates a snapshot of a running measurement.
  const RunningTask({
    required this.key,
    required this.elapsed,
    required this.id,
    this.parentId,
    this.tags = const {},
  });

  /// The task name.
  final String key;

  /// The time since the start, when this snapshot was taken.
  final Duration elapsed;

  /// Identifies the measurement; its later entry has the same ID.
  final int id;

  /// The [id] of the task this measurement is part of, or `null`.
  final int? parentId;

  /// Details supplied when the measurement started.
  final Map<String, String> tags;
}
