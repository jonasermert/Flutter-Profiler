import 'package:flutter/foundation.dart';
import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

int _parse(int value) => FlutterProfiler.trace('Parse', () {
      FlutterProfiler.begin('Outer', tags: {'n': '$value'})
        ..trace('Inner', () {})
        ..stop();
      return value;
    });

int _fail(int value) => throw StateError('bad $value');

int _plain(int value) => value + 1;

ProfileEntry _entry(String key, int id, [int? parentId]) => ProfileEntry(
      key: key,
      elapsed: const Duration(milliseconds: 1),
      timestamp: DateTime.utc(2026),
      failed: false,
      id: id,
      parentId: parentId,
    );

void main() {
  late Profiler profiler;
  setUp(() => profiler = Profiler(enabled: true));

  group('traceCompute', () {
    test('should add tasks of the isolate as parts', () async {
      final received = <String>[];
      profiler.addSink((entry) => received.add(entry.key));
      expect(await profiler.traceCompute('Import', _parse, 7), 7);

      final byKey = {for (final entry in profiler.entries) entry.key: entry};
      expect(byKey.keys, ['Inner', 'Outer', 'Parse', 'Import']);
      expect(byKey['Parse']!.parentId, byKey['Import']!.id);
      expect(byKey['Outer']!.parentId, byKey['Import']!.id);
      expect(byKey['Inner']!.parentId, byKey['Outer']!.id);
      expect(byKey['Inner']!.id, greaterThan(byKey['Outer']!.id));
      expect(byKey['Outer']!.id, greaterThan(byKey['Import']!.id));
      expect(byKey['Outer']!.tags, {'n': '7'});
      expect(byKey['Import']!.elapsed >= byKey['Parse']!.elapsed, isTrue);
      expect(received, byKey.keys);
      expect(FlutterProfiler.entries, isEmpty);
    }, skip: kIsWeb);

    test('should pass on errors and record the failure', () async {
      await expectLater(
        profiler.traceCompute('Import', _fail, 3),
        throwsA(isA<StateError>().having((e) => e.message, 'text', 'bad 3')),
      );
      expect(profiler.entries.single.failed, isTrue);
    });

    test('should support nesting and disabled recording', () async {
      final outer = profiler.begin('Outer');
      await outer.traceCompute('Part', _plain, 1, tags: {'a': 'b'});
      expect(profiler.entries.single.parentId, isNotNull);
      expect(profiler.entries.single.tags, {'a': 'b'});
      outer.stop();

      final off = Profiler(enabled: false);
      expect(await off.traceCompute('Import', _parse, 7), 7);
      expect(off.entries, isEmpty);
    });

    test('should drop results of a cleared measurement', () async {
      final result = profiler.traceCompute('Import', _parse, 7);
      profiler.clear();
      expect(await result, 7);
      expect(profiler.entries, isEmpty);
    });
  });

  group('addEntries', () {
    test('should assign new IDs and keep the nesting', () {
      profiler.trace('own', () {});
      // Parts complete before their parent.
      profiler.addEntries([_entry('part', 2, 1), _entry('task', 1)]);
      profiler.addEntries([_entry('orphan', 9, 4), _entry('manual', 0)]);
      expect([
        for (final entry in profiler.entries)
          (entry.key, entry.id, entry.parentId)
      ], [
        ('own', 1, null),
        ('part', 3, 2),
        ('task', 2, null),
        ('orphan', 4, null),
        ('manual', 5, null),
      ]);
    });

    test('should respect limits, notify once and ignore late parts', () async {
      profiler.configure(maxEntriesPerTask: 2);
      await pumpEventQueue();
      var changes = 0;
      final subscription = profiler.changes.listen((_) => changes++);
      profiler.addEntries([for (var i = 1; i < 6; i++) _entry('a', i)]);
      profiler.addEntries(const []);
      await pumpEventQueue();
      expect(changes, 1);
      expect(profiler.entries, hasLength(2));

      final task = profiler.begin('task')..stop();
      task.addEntries([_entry('late', 1)]);
      expect(profiler.statisticsFor('late'), isNull);
      profiler.configure(enabled: false);
      profiler.addEntries([_entry('off', 1)]);
      expect(profiler.statisticsFor('off'), isNull);
      await subscription.cancel();
    });
  });

  test('FlutterProfiler should forward the new members', () async {
    addTearDown(FlutterProfiler.clear);
    FlutterProfiler.configure(enabled: true);
    expect(await FlutterProfiler.traceCompute('Import', _plain, 1), 2);
    FlutterProfiler.addEntries([_entry('added', 1)]);
    expect(FlutterProfiler.compareWith(Profiler()), hasLength(2));
  });
}
