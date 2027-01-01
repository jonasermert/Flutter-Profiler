import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

ProfileStatistics _statistics({int count = 10, int failures = 0}) =>
    ProfileStatistics(
      key: 'API',
      count: count,
      failures: failures,
      min: const Duration(milliseconds: 10),
      max: const Duration(milliseconds: 400),
      average: const Duration(milliseconds: 100),
      p50: const Duration(milliseconds: 90),
      p95: const Duration(milliseconds: 250),
      total: const Duration(seconds: 1),
    );

void main() {
  late Profiler profiler;
  setUp(() => profiler = Profiler(enabled: true));
  tearDown(() {
    profiler.dispose();
    FlutterProfiler.clear();
  });

  group('Profiler instances', () {
    test('should keep settings and history separate', () async {
      final other = Profiler(enabled: true, maxEntries: 1);
      addTearDown(other.dispose);
      profiler.trace('a', () {});
      other.trace('b', () {});
      other.trace('b', () {});
      await Future<void>.value().profiled('c', profiler: profiler);
      expect(profiler.entries.map((e) => e.key), ['a', 'c']);
      expect(other.entries, hasLength(1));
      expect(FlutterProfiler.entries, isEmpty);
    });

    test('should back the static API with the shared instance', () {
      FlutterProfiler.trace('shared', () {});
      expect(FlutterProfiler.instance.entries.single.key, 'shared');
    });

    test('should validate constructor arguments', () {
      expect(() => Profiler(maxEntries: 0), throwsArgumentError);
    });

    test('should stop recording but keep running callbacks after dispose',
        () async {
      final running = profiler.begin('running');
      final closed = expectLater(profiler.changes, emitsThrough(emitsDone));
      profiler.dispose();
      profiler.dispose();
      running.stop();
      expect(profiler.trace('late', () => 3), 3);
      expect(profiler.enabled, isFalse);
      profiler.configure(enabled: true);
      expect(profiler.enabled, isFalse);
      profiler.start('manual');
      profiler.stop('manual');
      expect(profiler.entries, isEmpty);
      expect(profiler.activeCount, 0);
      await closed;
    });
  });

  group('configure', () {
    test('should keep history and running measurements', () {
      profiler.trace('done', () {});
      final running = profiler.begin('running');
      profiler.configure(slowThreshold: Duration.zero, enabled: false);
      running.stop();
      profiler.trace('ignored', () {});
      expect(profiler.entries.map((e) => e.key), ['done', 'running']);
    });

    test('should remove the oldest entries when the limit is lowered', () {
      for (final key in ['a', 'b', 'c']) {
        profiler.trace(key, () {});
      }
      profiler.configure(maxEntries: 2);
      expect(profiler.entries.map((e) => e.key), ['b', 'c']);
      expect(profiler.getStatistics().keys, ['b', 'c']);
    });
  });

  group('Tags and nested tasks', () {
    test('should link nested measurements to their parent', () async {
      final checkout = profiler.begin('Checkout');
      expect(checkout.trace('Validate', () => 1), 1);
      expect(await checkout.traceFuture('Pay', () async => 2), 2);
      final ship = checkout.begin('Ship');
      ship.trace('Label', () {});
      ship.stop();
      checkout.stop();

      final byKey = {for (final e in profiler.entries) e.key: e};
      final root = byKey['Checkout']!;
      expect(root.parentId, isNull);
      expect(byKey['Validate']!.parentId, root.id);
      expect(byKey['Pay']!.parentId, root.id);
      expect(byKey['Ship']!.parentId, root.id);
      expect(byKey['Label']!.parentId, byKey['Ship']!.id);
      expect(profiler.entries.map((e) => e.id).toSet(), hasLength(5));
    });

    test('should record failures of nested tasks', () async {
      final parent = profiler.begin('parent');
      final error = StateError('nested');
      await expectLater(
          parent.traceFuture<void>('child', () async => throw error),
          throwsA(same(error)));
      parent.stop();
      expect(profiler.entries.first.failed, isTrue);
      expect(profiler.entries.last.failed, isFalse);
    });

    test('should merge, copy and protect tags', () {
      final tags = {'method': 'GET', 'status': 'pending'};
      final request = profiler.begin('API', tags: tags);
      tags.clear();
      request.stop(tags: {'status': '200'});
      final entry = profiler.entries.single;
      expect(entry.tags, {'method': 'GET', 'status': '200'});
      expect(() => entry.tags.clear(), throwsUnsupportedError);
    });

    test('should export ids, parents and tags', () {
      final parent = profiler.begin('parent');
      parent.trace('child', () {}, tags: {'note': 'a, "b"'});
      parent.stop();
      final [child, root] = profiler.entries;
      final timeline = (jsonDecode(profiler.exportTimelineJson())
          as Map<String, dynamic>)['raw_timeline'] as List<dynamic>;
      expect(timeline.first, containsPair('parent_id', root.id));
      expect(timeline.first, containsPair('tags', {'note': 'a, "b"'}));
      expect(timeline.last, isNot(contains('parent_id')));
      expect(timeline.last, isNot(contains('tags')));

      final rows = const LineSplitter().convert(profiler.exportCsv());
      expect(
          rows[1],
          endsWith(',false,${child.id},${root.id},'
              r'"{""note"":""a, \""b\""""}"'));
      expect(rows[2], endsWith(',false,${root.id},,'));
    });

    test('should accept nested calls on handles that are not recorded', () {
      profiler.configure(enabled: false);
      final handle = profiler.begin('off');
      profiler.configure(enabled: true);
      expect(handle.trace('child', () => 5), 5);
      handle.stop(tags: {'ignored': 'yes'});
      expect(profiler.entries.single.key, 'child');
      expect(profiler.entries.single.parentId, isNull);
    });
  });

  group('Sinks', () {
    test('should receive every completed measurement until removed', () {
      final keys = <String>[];
      void sink(ProfileEntry entry) => keys.add(entry.key);
      profiler.configure(maxEntries: 1);
      profiler.addSink(sink);
      profiler.trace('a', () {});
      profiler.trace('b', () {});
      profiler.begin('discarded');
      profiler.clear();
      profiler.removeSink(sink);
      profiler.trace('c', () {});
      expect(keys, ['a', 'b']);
    });

    test('should isolate sink errors from the measured code', () {
      final errors = <Object>[];
      final original = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details.exception);
      addTearDown(() => FlutterError.onError = original);
      final received = <String>[];
      profiler
        ..addSink((_) => throw StateError('sink'))
        ..addSink((entry) => received.add(entry.key));
      expect(profiler.trace('task', () => 1), 1);
      expect(errors.single, isA<StateError>());
      expect(received, ['task']);
    });

    test('should not loop when a sink measures itself', () {
      var calls = 0;
      profiler.addSink((_) {
        calls++;
        profiler.trace('inside sink', () {});
      });
      profiler.trace('task', () {});
      expect(calls, 1);
      expect(profiler.entries, hasLength(2));
    });
  });

  group('Budgets', () {
    test('should accept values up to and including the limit', () {
      const budget = ProfileBudget(
        average: Duration(milliseconds: 100),
        p50: Duration(milliseconds: 90),
        p95: Duration(milliseconds: 250),
        max: Duration(milliseconds: 400),
        maxFailures: 1,
        minCount: 10,
      );
      expect(budget.check('API', _statistics(failures: 1)), isEmpty);
    });

    test('should describe every exceeded limit', () {
      const budget = ProfileBudget(
        average: Duration(milliseconds: 99),
        p50: Duration(milliseconds: 89),
        p95: Duration(milliseconds: 200),
        max: Duration(milliseconds: 399),
        maxFailures: 0,
        minCount: 20,
      );
      final violations = budget.check('API', _statistics(failures: 2));
      expect(violations.map((v) => '$v'), [
        'API: 10 measurements, at least 20 required',
        'API: average 100.000ms exceeds 99.000ms',
        'API: p50 90.000ms exceeds 89.000ms',
        'API: p95 250.000ms exceeds 200.000ms',
        'API: max 400.000ms exceeds 399.000ms',
        'API: 2 failures exceed 0',
      ]);
    });

    test('should check recorded tasks and report missing ones', () {
      profiler.trace('fast', () {});
      final violations = profiler.checkBudgets(const {
        'fast': ProfileBudget(p95: Duration(minutes: 1), maxFailures: 0),
        'missing': ProfileBudget(),
      });
      expect(violations.single.key, 'missing');
      expect(violations.single.message, '0 measurements, at least 1 required');
    });
  });

  group('ProfilerOverlay with an instance', () {
    Widget app(Profiler? shown) => WidgetsApp(
          color: const Color(0xFF000000),
          builder: (context, child) =>
              ProfilerOverlay(profiler: shown, child: const SizedBox()),
        );

    testWidgets('should show and reset only the given profiler',
        (tester) async {
      FlutterProfiler.trace('shared', () {});
      profiler.trace('own', () {});
      await tester.pumpWidget(app(profiler));
      expect(find.textContaining('own:'), findsOneWidget);
      expect(find.textContaining('shared:'), findsNothing);
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(profiler.entries, isEmpty);
      expect(FlutterProfiler.entries, hasLength(1));
    });

    testWidgets('should show that a disposed profiler does not record',
        (tester) async {
      profiler.dispose();
      await tester.pumpWidget(app(profiler));
      expect(find.text('Recording is disabled.'), findsOneWidget);
    });

    testWidgets('should follow a changed profiler', (tester) async {
      await tester.pumpWidget(app(null));
      await tester.pumpWidget(app(profiler));
      profiler.trace('late', () {});
      await tester.pumpAndSettle();
      expect(find.textContaining('late:'), findsOneWidget);
    });
  });
}
