/// An immutable completed measurement with microsecond precision.
final class ProfileEntry {
  /// Creates a completed measurement snapshot.
  const ProfileEntry({
    required this.key,
    required this.elapsed,
    required this.timestamp,
    required this.failed,
    this.id = 0,
    this.parentId,
    this.tags = const {},
  });

  /// The user-supplied task name.
  final String key;

  /// Monotonic elapsed time, at the precision supported by the runtime.
  final Duration elapsed;

  /// The completion time, recorded in UTC by the profiler.
  final DateTime timestamp;

  /// Whether the action threw or the handle was explicitly marked failed.
  final bool failed;

  /// Identifies this measurement within its profiler, starting at 1.
  ///
  /// Entries created by hand use 0 unless they set another value.
  final int id;

  /// The [id] of the task this measurement is part of, or `null`.
  ///
  /// The parent may be missing from the history if it is still running or was
  /// already removed.
  final int? parentId;

  /// Details supplied by the application, such as an HTTP method.
  final Map<String, String> tags;

  /// A fresh JSON-compatible snapshot; duration retains the legacy ms unit.
  Map<String, Object> toJson() => {
        'key': key,
        'duration': elapsed.inMilliseconds,
        'duration_us': elapsed.inMicroseconds,
        'timestamp': timestamp.toIso8601String(),
        'failed': failed,
        'id': id,
        if (parentId case final parentId?) 'parent_id': parentId,
        if (tags.isNotEmpty) 'tags': tags,
      };

  /// One readable line, such as `API: 12.300ms · failed · method: GET`.
  @override
  String toString() => [
        '$key: ${formatMilliseconds(elapsed)}',
        if (failed) 'failed',
        for (final tag in tags.entries) '${tag.key}: ${tag.value}',
      ].join(' · ');
}

/// Formats [duration] in milliseconds with microsecond precision.
String formatMilliseconds(Duration duration) =>
    '${(duration.inMicroseconds / 1000).toStringAsFixed(3)}ms';
