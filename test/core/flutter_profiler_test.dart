import 'dart:async';
import 'dart:convert';

import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FlutterProfiler', () {
    setUp(() => FlutterProfiler.configure(
          enabled: true,
          maxEntries: 1000,
          slowThreshold: const Duration(milliseconds: 16),
        ));
    tearDown(FlutterProfiler.clear);

    test('should preserve legacy manual tasks and ignore duplicate starts', () {
      FlutterProfiler.start('task');
      FlutterProfiler.start('task');
      expect(FlutterProfiler.activeCount, 1);
      FlutterProfiler.stop('unknown');
      FlutterProfiler.stop('task');
      FlutterProfiler.stop('task');
      expect(FlutterProfiler.entries, hasLength(1));
      expect(FlutterProfiler.activeCount, 0);
      expect(FlutterProfiler.getTimeline().single['duration'], isA<int>());
    });

    test('should retain sync results and record original errors', () {
      expect(FlutterProfiler.trace('result', () => 42), 42);
      final error = StateError('original');
      expect(() => FlutterProfiler.trace('failure', () => throw error),
          throwsA(same(error)));
      expect(FlutterProfiler.entries.last.failed, isTrue);
      expect(FlutterProfiler.entries.first.failed, isFalse);
      expect(FlutterProfiler.activeCount, 0);
    });

    test('should measure concurrent identical keys independently', () async {
      final first = Completer<int>();
      final second = Completer<int>();
      final a = FlutterProfiler.traceFuture('same', () => first.future);
      final b = FlutterProfiler.traceFuture('same', () => second.future);
      expect(FlutterProfiler.activeCount, 2);
      second.complete(2);
      expect(await b, 2);
      expect(FlutterProfiler.activeCount, 1);
      expect(FlutterProfiler.entries, hasLength(1));
      first.complete(1);
      expect(await a, 1);
      expect(FlutterProfiler.getReport()['same'], endsWith('(x2)'));
      expect(FlutterProfiler.activeCount, 0);
    });

    test('should isolate nested traces from a manually running identical key',
        () {
      FlutterProfiler.start('same');
      expect(
          FlutterProfiler.trace(
              'same', () => FlutterProfiler.trace('same', () => 42)),
          42);
      expect(FlutterProfiler.activeCount, 1);
      expect(FlutterProfiler.entries, hasLength(2));
      FlutterProfiler.stop('same');
      expect(FlutterProfiler.entries, hasLength(3));
    });

    test('should preserve asynchronous and immediate callback failures',
        () async {
      final error = StateError('failure');
      final stack = StackTrace.current;
      try {
        await FlutterProfiler.traceFuture<int>(
            'async', () => Future<int>.error(error, stack));
        fail('Expected original failure');
      } catch (caught, caughtStack) {
        expect(caught, same(error));
        expect(caughtStack.toString(), stack.toString());
      }
      await expectLater(
          FlutterProfiler.traceFuture<int>('immediate', () => throw error),
          throwsA(same(error)));
      expect(FlutterProfiler.entries.every((entry) => entry.failed), isTrue);
      expect(FlutterProfiler.activeCount, 0);
    });

    test('should profile futures while preserving values and errors', () async {
      expect(await Future<int>.value(42).profiled('extension'), 42);
      final error = StateError('extension failure');
      await expectLater(
        Future<int>.error(error).profiled('extension failure'),
        throwsA(same(error)),
      );
      expect(FlutterProfiler.entries, hasLength(2));
      expect(FlutterProfiler.entries.first.failed, isFalse);
      expect(FlutterProfiler.entries.last.failed, isTrue);
    });

    test('should discard running measurements after clear', () async {
      final pending = Completer<int>();
      final old = FlutterProfiler.traceFuture('same', () => pending.future);
      FlutterProfiler.clear();
      FlutterProfiler.start('same');
      pending.complete(7);
      expect(await old, 7);
      expect(FlutterProfiler.entries, isEmpty);
      expect(FlutterProfiler.activeCount, 1);
      FlutterProfiler.stop('same');
      expect(FlutterProfiler.entries, hasLength(1));
    });

    test('should bound history and reports including unique task names', () {
      FlutterProfiler.configure(maxEntries: 2);
      FlutterProfiler.trace('old', () => 1);
      FlutterProfiler.trace('new', () => 2);
      FlutterProfiler.trace('new', () => 3);
      expect(FlutterProfiler.entries, hasLength(2));
      expect(FlutterProfiler.getReport().keys, ['new']);
      final data = jsonDecode(FlutterProfiler.exportTimelineJson())
          as Map<String, dynamic>;
      expect(data['schema_version'], 3);
      expect(data['max_entries'], 2);
      expect(data['raw_timeline'], hasLength(2));
      expect(data['detailed_statistics'], contains('new'));
      final entry = FlutterProfiler.entries.last;
      expect(entry.toJson()['duration_us'], entry.elapsed.inMicroseconds);
      expect(entry.timestamp.isUtc, isTrue);
      expect(FlutterProfiler.getReport()['new'],
          '${(FlutterProfiler.entries.fold<int>(0, (sum, e) => sum + e.elapsed.inMicroseconds) / 2 / 1000).toStringAsFixed(3)}ms (x2)');
    });

    test('should calculate nearest-rank statistics from retained samples', () {
      for (var index = 1; index <= 25; index++) {
        FlutterProfiler.trace('sample', () {
          var result = 0;
          for (var iteration = 0; iteration < index * 100; iteration++) {
            result += iteration;
          }
          return result;
        });
      }
      expect(
        () => FlutterProfiler.trace('sample', () => throw StateError('failed')),
        throwsA(isA<StateError>()),
      );

      final samples = FlutterProfiler.entries
          .where((entry) => entry.key == 'sample')
          .map((entry) => entry.elapsed.inMicroseconds)
          .toList()
        ..sort();
      final statistics = FlutterProfiler.statisticsFor('sample')!;

      expect(statistics.key, 'sample');
      expect(statistics.count, 26);
      expect(statistics.failures, 1);
      expect(statistics.min.inMicroseconds, samples.first);
      expect(statistics.max.inMicroseconds, samples.last);
      expect(statistics.total.inMicroseconds,
          samples.fold<int>(0, (total, sample) => total + sample));
      expect(statistics.average.inMicroseconds,
          statistics.total.inMicroseconds ~/ statistics.count);
      expect(statistics.p50.inMicroseconds, samples[(26 * 50 + 99) ~/ 100 - 1]);
      expect(statistics.p95.inMicroseconds, samples[(26 * 95 + 99) ~/ 100 - 1]);
      expect(statistics.toJson()['count'], 26);
      expect(
          FlutterProfiler.getStatistics()['sample']!.count, statistics.count);
    });

    test('should return empty statistics for empty history and unknown keys',
        () {
      expect(FlutterProfiler.getStatistics(), isEmpty);
      expect(FlutterProfiler.statisticsFor('unknown'), isNull);
    });

    test('should calculate statistics from the bounded retained history', () {
      FlutterProfiler.configure(maxEntries: 3);
      for (var index = 0; index < 5; index++) {
        FlutterProfiler.trace(index.isEven ? 'even' : 'odd', () => index);
      }

      final statistics = FlutterProfiler.getStatistics();
      expect(FlutterProfiler.entries, hasLength(3));
      expect(statistics.keys, containsAll(['even', 'odd']));
      expect(statistics['even']!.count, 2);
      expect(statistics['odd']!.count, 1);
      expect(
          statistics['odd']!.total,
          FlutterProfiler.entries
              .firstWhere((entry) => entry.key == 'odd')
              .elapsed);
      expect(() => statistics.clear(), throwsUnsupportedError);
    });

    test('should protect snapshots against caller mutation', () {
      FlutterProfiler.trace('task', () => null);
      final timeline = FlutterProfiler.getTimeline();
      expect(() => timeline.clear(), throwsUnsupportedError);
      expect(() => timeline.single['key'] = 'changed', throwsUnsupportedError);
      expect(() => FlutterProfiler.entries.clear(), throwsUnsupportedError);
      expect(() => FlutterProfiler.getReport().clear(), throwsUnsupportedError);
      expect(FlutterProfiler.entries.single.key, 'task');
    });

    test('should export CSV with escaped task names', () {
      FlutterProfiler.trace('task, "quoted"', () => null);

      final csv = FlutterProfiler.exportCsv();
      final rows = csv.split('\n');
      expect(rows.first, 'key,duration_us,timestamp,failed,id,parent_id,tags');
      expect(rows[1], startsWith('"task, ""quoted""",'));
      expect(
          rows[1], endsWith(',false,${FlutterProfiler.entries.single.id},,'));
      expect(rows, hasLength(3));
      expect(FlutterProfiler.exportCsv(), contains('duration_us'));
    });

    test('should validate settings before applying them', () {
      FlutterProfiler.trace('task', () => null);
      expect(
          () => FlutterProfiler.configure(maxEntries: 0), throwsArgumentError);
      expect(
          () => FlutterProfiler.configure(
              slowThreshold: const Duration(microseconds: -1)),
          throwsArgumentError);
      expect(() => FlutterProfiler.begin('  '), throwsArgumentError);
      expect(FlutterProfiler.entries, hasLength(1));
    });

    test('should execute actions without recording when disabled', () async {
      FlutterProfiler.configure(enabled: false);
      FlutterProfiler.start('manual');
      expect(FlutterProfiler.trace('sync', () => 4), 4);
      expect(await FlutterProfiler.traceFuture('async', () async => 5), 5);
      final error = StateError('disabled failure');
      expect(() => FlutterProfiler.trace('error', () => throw error),
          throwsA(same(error)));
      expect(FlutterProfiler.entries, isEmpty);
      expect(FlutterProfiler.activeCount, 0);
    });

    test('should stop handles once and classify the latest duration', () {
      FlutterProfiler.configure(slowThreshold: Duration.zero);
      final handle = FlutterProfiler.begin('slow');
      // Real stopwatch time advances without relying on sleep durations.
      final watch = Stopwatch()..start();
      while (watch.elapsedMicroseconds < 100) {}
      handle.stop();
      handle.stop(failed: true);
      expect(FlutterProfiler.entries, hasLength(1));
      expect(FlutterProfiler.entries.single.failed, isFalse);
      expect(FlutterProfiler.isSlow('slow'), isTrue);
      expect(FlutterProfiler.isSlow('missing'), isFalse);
    });

    test('should emit asynchronous history notifications', () async {
      // Flush configuration events before subscribing.
      await Future<void>.delayed(Duration.zero);
      final notification = FlutterProfiler.changes.first;
      FlutterProfiler.trace('event', () => null);
      await notification;
      expect(FlutterProfiler.entries.single.key, 'event');
    });
  });
}
