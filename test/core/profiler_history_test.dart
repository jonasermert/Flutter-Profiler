import 'dart:convert';

import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Profiler profiler;
  setUp(() => profiler = Profiler(enabled: true));
  tearDown(() => profiler.dispose());

  void busy(String key, int microseconds) => profiler.trace(key, () {
        final watch = Stopwatch()..start();
        while (watch.elapsedMicroseconds < microseconds) {}
      });

  group('maxEntriesPerTask', () {
    test('should keep rare tasks beside frequent ones', () {
      profiler.configure(maxEntries: 100, maxEntriesPerTask: 10);
      profiler.trace('App start', () {});
      for (var i = 0; i < 1000; i++) {
        profiler.trace('Build row', () {});
      }
      expect(profiler.statisticsFor('App start')!.count, 1);
      expect(profiler.statisticsFor('Build row')!.count, 10);
      expect(profiler.entries, hasLength(11));
      expect(profiler.entries.first.key, 'App start');
      expect(profiler.entries.last.id, 1001);
    });

    test('should be off by default', () {
      expect(profiler.maxEntriesPerTask, isNull);
      expect(profiler.exportTimelineJson(), isNot(contains('per_task')));
      for (var i = 0; i < 1001; i++) {
        profiler.trace('a', () {});
      }
      expect(profiler.statisticsFor('a')!.count, 1000);
    });

    test('should shorten the history when lowered', () {
      for (var i = 0; i < 6; i++) {
        profiler.trace('a', () {});
        profiler.trace('b', () {});
      }
      profiler.configure(maxEntriesPerTask: 2);
      expect([for (final entry in profiler.entries) entry.id], [9, 10, 11, 12]);
      profiler.configure(slowThreshold: Duration.zero);
      expect(profiler.maxEntriesPerTask, 2);
      final json = jsonDecode(profiler.exportTimelineJson()) as Map;
      expect(json['max_entries_per_task'], 2);
    });

    test('should agree with the history when both limits apply', () {
      profiler.configure(maxEntries: 7, maxEntriesPerTask: 3);
      for (var i = 0; i < 60; i++) {
        profiler.trace('task${i * i % 7}', () {});
        final entries = profiler.entries;
        expect(entries.length, lessThanOrEqualTo(7));
        final statistics = profiler.getStatistics();
        expect(statistics.keys.toSet(), entries.map((e) => e.key).toSet());
        for (final MapEntry(:key, :value) in statistics.entries) {
          expect(value.count, entries.where((e) => e.key == key).length);
          expect(value.count, lessThanOrEqualTo(3));
        }
      }
    });

    test('should reject invalid limits without changing settings', () {
      expect(
        () => profiler.configure(maxEntries: 5, maxEntriesPerTask: 0),
        throwsArgumentError,
      );
      expect(profiler.maxEntries, 1000);
      expect(() => Profiler(maxEntriesPerTask: -1), throwsArgumentError);
    });
  });

  group('slowCountFor', () {
    test('should count all retained slow runs', () {
      profiler.configure(slowThreshold: const Duration(milliseconds: 5));
      busy('a', 6000);
      profiler.trace('a', () {});
      expect(profiler.isSlow('a'), isFalse);
      expect(profiler.slowCountFor('a'), 1);
      busy('a', 6000);
      expect(profiler.slowCountFor('a'), 2);
      expect(profiler.slowCountFor('unknown'), 0);
    });

    test('should follow changed thresholds and removed runs', () {
      busy('a', 100);
      expect(profiler.slowCountFor('a'), 0);
      profiler.configure(slowThresholds: {'a': Duration.zero});
      expect(profiler.slowCountFor('a'), 1);
      busy('a', 100);
      profiler.configure(maxEntriesPerTask: 1);
      expect(profiler.slowCountFor('a'), 1);
    });
  });

  group('running', () {
    test('should sample all active tasks at the same instant', () {
      final outer = profiler.begin('outer');
      final inner = outer.begin('inner');
      final peer = profiler.begin('peer');

      final before = profiler.running;
      final after = profiler.running;
      expect(before.map((task) => task.key), ['outer', 'inner', 'peer']);
      final advance = after.first.elapsed - before.first.elapsed;
      expect(advance, greaterThanOrEqualTo(Duration.zero));
      for (var i = 1; i < before.length; i++) {
        expect(after[i].elapsed - before[i].elapsed, advance);
      }

      peer.stop();
      inner.stop();
      outer.stop();
      for (final task in after) {
        final entry = profiler.entries.singleWhere((e) => e.id == task.id);
        expect(entry.elapsed, greaterThanOrEqualTo(task.elapsed));
      }
    });

    test('should list unfinished measurements by start', () {
      final outer = profiler.begin('outer', tags: {'a': '1'});
      final inner = outer.begin('inner');
      final running = profiler.running;
      expect([for (final task in running) task.key], ['outer', 'inner']);
      expect(running.first.elapsed >= running.last.elapsed, isTrue);
      expect(running.first.tags, {'a': '1'});
      expect(running.last.parentId, running.first.id);
      expect(() => running.clear(), throwsUnsupportedError);

      inner.stop();
      expect(profiler.entries.single.id, running.last.id);
      expect(profiler.running.single.key, 'outer');
      profiler.clear();
      expect(profiler.running, isEmpty);
      outer.stop();
      expect(profiler.entries, isEmpty);
    });
  });

  test('FlutterProfiler should forward the new members', () {
    addTearDown(() {
      FlutterProfiler.clear();
      FlutterProfiler.configure(maxEntriesPerTask: 1000);
    });
    FlutterProfiler.configure(enabled: true, maxEntriesPerTask: 3);
    expect(FlutterProfiler.maxEntriesPerTask, 3);
    final task = FlutterProfiler.begin('a');
    expect(FlutterProfiler.running.single.key, 'a');
    task.stop();
    expect(FlutterProfiler.slowCountFor('a'), 0);
  });
}
