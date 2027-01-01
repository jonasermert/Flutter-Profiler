import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void reset() => FlutterProfiler.configure(
        enabled: true,
        maxEntries: 1000,
        slowThreshold: const Duration(milliseconds: 16),
        slowThresholds: const {},
      );
  setUp(reset);
  tearDown(() {
    FlutterProfiler.clear();
    reset();
  });

  group('Task thresholds', () {
    test('should override the default threshold only for named tasks', () {
      FlutterProfiler.configure(
        slowThreshold: const Duration(days: 1),
        slowThresholds: {'strict': Duration.zero},
      );
      for (final key in ['strict', 'other']) {
        FlutterProfiler.trace(key, () {
          final watch = Stopwatch()..start();
          while (watch.elapsedMicroseconds < 50) {}
        });
      }
      expect(FlutterProfiler.isSlow('strict'), isTrue);
      expect(FlutterProfiler.isSlow('other'), isFalse);
      expect(FlutterProfiler.thresholdFor('strict'), Duration.zero);
      expect(FlutterProfiler.thresholdFor('other'), const Duration(days: 1));
    });

    test('should keep thresholds when omitted and copy the supplied map', () {
      final thresholds = {'API': const Duration(seconds: 1)};
      FlutterProfiler.configure(slowThresholds: thresholds);
      thresholds.clear();
      FlutterProfiler.configure(maxEntries: 10);
      expect(
          FlutterProfiler.slowThresholds, {'API': const Duration(seconds: 1)});
      expect(
          () => FlutterProfiler.slowThresholds.clear(), throwsUnsupportedError);
      final json = jsonDecode(FlutterProfiler.exportTimelineJson())
          as Map<String, dynamic>;
      expect(json['slow_thresholds_us'], {'API': 1000000});
      expect(json['schema_version'], 3);
    });

    test('should reject invalid thresholds', () {
      FlutterProfiler.trace('kept', () {});
      expect(
        () => FlutterProfiler.configure(
            slowThresholds: {'API': const Duration(microseconds: -1)}),
        throwsArgumentError,
      );
      expect(
        () => FlutterProfiler.configure(slowThresholds: {' ': Duration.zero}),
        throwsArgumentError,
      );
      expect(FlutterProfiler.entries, hasLength(1));
    });
  });

  group('Cached statistics', () {
    test('should reuse results until the task changes', () {
      FlutterProfiler.trace('a', () {});
      FlutterProfiler.trace('b', () {});
      final a = FlutterProfiler.statisticsFor('a');
      expect(FlutterProfiler.getStatistics()['a'], same(a));
      FlutterProfiler.trace('b', () {});
      expect(FlutterProfiler.statisticsFor('a'), same(a));
      expect(FlutterProfiler.statisticsFor('b')!.count, 2);
      FlutterProfiler.trace('a', () {});
      expect(FlutterProfiler.statisticsFor('a')!.count, 2);
    });

    test('should match the retained entries after eviction', () {
      FlutterProfiler.configure(maxEntries: 5);
      for (var i = 0; i < 23; i++) {
        FlutterProfiler.trace('task${i % 3}', () {});
        FlutterProfiler.getStatistics();
        final entries = FlutterProfiler.entries;
        final statistics = FlutterProfiler.getStatistics();
        expect(statistics.keys.toSet(), entries.map((e) => e.key).toSet());
        for (final MapEntry(:key, :value) in statistics.entries) {
          final own = entries.where((e) => e.key == key);
          expect(value.count, own.length);
          expect(value.total,
              own.fold(Duration.zero, (sum, e) => sum + e.elapsed));
        }
      }
      FlutterProfiler.trace('last', () {});
      for (var i = 0; i < 5; i++) {
        FlutterProfiler.trace('other', () {});
      }
      expect(FlutterProfiler.statisticsFor('last'), isNull);
      expect(FlutterProfiler.isSlow('last'), isFalse);
    });
  });

  group('trace with a Future', () {
    test('should warn once per task and keep the result', () async {
      final messages = <String?>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => messages.add(message);
      addTearDown(() => debugPrint = original);

      expect(await FlutterProfiler.trace('async', () async => 7), 7);
      await FlutterProfiler.trace('async', () async => 7);
      FlutterProfiler.trace('sync', () => 7);
      await FlutterProfiler.traceFuture('correct', () async => 7);
      expect(messages, hasLength(1));
      expect(messages.single, contains('trace("async")'));
      expect(messages.single, contains('traceFuture'));

      FlutterProfiler.configure(enabled: false);
      await FlutterProfiler.trace('async', () async => 7);
      expect(messages, hasLength(1));
    });
  });
}
