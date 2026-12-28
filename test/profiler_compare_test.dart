import 'dart:convert';

import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Adds runs with exact durations instead of measuring them.
  Profiler withRuns(Map<String, List<int>> tasks, {int failures = 0}) {
    final profiler = Profiler(enabled: true);
    for (final MapEntry(:key, :value) in tasks.entries) {
      profiler.addEntries([
        for (final (index, milliseconds) in value.indexed)
          ProfileEntry(
            key: key,
            elapsed: Duration(milliseconds: milliseconds),
            timestamp: DateTime.utc(2026),
            failed: index < failures,
          ),
      ]);
    }
    return profiler;
  }

  group('Profiler.fromTimelineJson', () {
    test('should restore history, nesting, tags and settings', () {
      final original = Profiler(
        enabled: true,
        maxEntries: 50,
        maxEntriesPerTask: 20,
        slowThreshold: const Duration(milliseconds: 7),
        slowThresholds: {'a': const Duration(seconds: 1)},
      );
      final parent = original.begin('a', tags: {'x': '1'});
      parent.begin('b').stop(failed: true);
      parent.stop();

      final copy = Profiler.fromTimelineJson(original.exportTimelineJson());
      expect(copy.enabled, isFalse);
      expect(copy.maxEntries, 50);
      expect(copy.maxEntriesPerTask, 20);
      expect(copy.slowThreshold, const Duration(milliseconds: 7));
      expect(copy.slowThresholds, original.slowThresholds);
      expect([for (final entry in copy.entries) entry.toJson()],
          [for (final entry in original.entries) entry.toJson()]);
      expect(copy.statisticsFor('a')!.toJson(),
          original.statisticsFor('a')!.toJson());

      copy.configure(enabled: true);
      copy.trace('c', () {});
      expect(copy.entries.last.id, 3);
    });

    test('should read early exports and keep all their entries', () {
      final copy = Profiler.fromTimelineJson(jsonEncode({
        'raw_timeline': [
          for (var i = 0; i < 1200; i++)
            {'key': 'a', 'duration': 5, 'timestamp': '2026-01-01T00:00:00Z'},
        ],
      }));
      expect(copy.entries, hasLength(1200));
      expect(copy.statisticsFor('a')!.p50, const Duration(milliseconds: 5));
      expect(copy.slowThreshold, const Duration(milliseconds: 16));
    });

    test('should reject other content with a FormatException', () {
      const entry = '"key":"a","timestamp":"2026-01-01T00:00:00Z"';
      for (final json in [
        '',
        '[]',
        '{}',
        '{"raw_timeline":[1]}',
        '{"raw_timeline":[{$entry}]}',
        '{"raw_timeline":[{$entry,"duration_us":-1}]}',
        '{"raw_timeline":[{$entry,"duration_us":1,"tags":{"a":1}}]}',
        '{"raw_timeline":[{"key":"a","duration_us":1,"timestamp":"x"}]}',
        '{"raw_timeline":[{"key":" ","duration_us":1,'
            '"timestamp":"2026-01-01T00:00:00Z"}]}',
        '{"raw_timeline":[],"max_entries":"5"}',
        '{"raw_timeline":[],"max_entries_per_task":0}',
        '{"raw_timeline":[],"slow_threshold_us":-1}',
        '{"raw_timeline":[],"slow_thresholds_us":{"a":"b"}}',
        '{"raw_timeline":[],"slow_thresholds_us":[]}',
      ]) {
        expect(() => Profiler.fromTimelineJson(json), throwsFormatException,
            reason: json);
      }
    });
  });

  group('compareWith', () {
    test('should list slower tasks first, then new and missing ones', () {
      final before = withRuns({
        'faster': [100, 100],
        'gone': [5],
        'slower': [80, 80],
        'much slower': [10],
      });
      final after = withRuns({
        'new': [7],
        'faster': [60, 60, 90],
        'slower': [100, 100],
        'much slower': [90],
      }, failures: 1);
      final changes = after.compareWith(before);
      expect([for (final change in changes) change.key],
          ['much slower', 'slower', 'faster', 'new', 'gone']);
      final faster = changes[2];
      expect(faster.p50Difference, const Duration(milliseconds: -40));
      expect(faster.p95Difference, const Duration(milliseconds: -10));
      expect(faster.averageDifference, const Duration(milliseconds: -30));
      expect(
        '$faster',
        'faster: p50 100.000ms → 60.000ms (-40%) · '
            'p95 100.000ms → 90.000ms (-10%) · x2 → x3 · failures 0 → 1',
      );
      expect('${changes[3]}', 'new: new · p50 7.000ms · p95 7.000ms · x1');
      expect(changes[3].p50Difference, isNull);
      expect('${changes[4]}', startsWith('gone: missing · before p50 5.000ms'));
    });

    test('should handle zero durations and empty histories', () {
      final zero = withRuns({
        'a': [0]
      });
      final one = withRuns({
        'a': [1]
      });
      expect('${one.compareWith(zero).single}',
          contains('p50 0.000ms → 1.000ms · '));
      expect(Profiler().compareWith(Profiler()), isEmpty);
    });
  });
}
