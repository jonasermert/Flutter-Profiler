import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Profiler profiler;
  setUp(() => profiler =
      Profiler(enabled: true, slowThreshold: const Duration(seconds: 5)));
  tearDown(() => profiler.dispose());

  group('Task details in the panel', () {
    Future<void> pumpOverlay(
      WidgetTester tester, {
      ProfilerLabels labels = const ProfilerLabels(),
      ProfilerSort sort = ProfilerSort.recorded,
    }) =>
        tester.pumpWidget(WidgetsApp(
          color: const Color(0xFF000000),
          builder: (context, child) => ProfilerOverlay(
            profiler: profiler,
            labels: labels,
            initialSort: sort,
            child: const SizedBox(),
          ),
        ));

    Finder row(String task) => find.textContaining('$task: ').first;

    testWidgets('should show and hide tags and failures of recent runs',
        (tester) async {
      profiler.begin('API', tags: {'method': 'GET'}).stop(
          failed: true, tags: {'status': '500'});
      await pumpOverlay(tester);
      expect(find.text('Recent runs'), findsNothing);
      await tester.tap(row('API'));
      await tester.pump();
      expect(find.text('Recent runs'), findsOneWidget);
      expect(find.textContaining('ms · Failed · method: GET · status: 500'),
          findsOneWidget);
      await tester.tap(row('API'));
      await tester.pump();
      expect(find.text('Recent runs'), findsNothing);
    });

    testWidgets('should list the latest three runs first and keep up',
        (tester) async {
      void run(int i) => profiler.trace('API', () {}, tags: {'run': '$i'});
      for (var i = 1; i <= 4; i++) {
        run(i);
      }
      await pumpOverlay(tester);
      await tester.tap(row('API'));
      await tester.pump();
      double top(int i) => tester.getTopLeft(find.textContaining('run: $i')).dy;
      expect(find.textContaining('run: 1'), findsNothing);
      expect(top(4), lessThan(top(3)));
      expect(top(3), lessThan(top(2)));

      run(5);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('run: 2'), findsNothing);
      expect(top(5), lessThan(top(4)));
    });

    testWidgets('should nest parts in the order in which they started',
        (tester) async {
      final checkout = profiler.begin('Checkout');
      final pay = checkout.begin('Pay');
      final sign = pay.begin('Sign', tags: {'key': 'test'});
      checkout.trace('Log', () {});
      sign.stop();
      pay.stop(failed: true);
      checkout.stop();
      await pumpOverlay(tester);
      await tester.tap(row('Checkout'));
      await tester.pump();
      // The first match is a task row, the last one belongs to the details.
      Offset part(RegExp text) =>
          tester.getTopLeft(find.textContaining(text).last);
      final positions = [
        part(RegExp(r'^Pay: .* · Failed$')),
        part(RegExp(r'^Sign: .* · key: test$')),
        part(RegExp(r'^Log: ')),
      ];
      expect(positions[0].dy, lessThan(positions[1].dy));
      expect(positions[1].dy, lessThan(positions[2].dy));
      expect(positions[1].dx, greaterThan(positions[0].dx));
      expect(positions[2].dx, positions[0].dx);
    });

    testWidgets('should name the parent only while it is retained',
        (tester) async {
      final checkout = profiler.begin('Checkout');
      checkout.trace('Pay', () {});
      await pumpOverlay(tester);
      await tester.tap(row('Pay'));
      await tester.pump();
      expect(find.textContaining('Part of'), findsNothing);
      checkout.stop();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Part of Checkout'), findsOneWidget);
    });

    testWidgets('should limit the number of parts', (tester) async {
      final parent = profiler.begin('Import');
      for (var i = 0; i < 14; i++) {
        parent.trace('Row', () {});
      }
      parent.stop();
      await pumpOverlay(tester);
      await tester.tap(row('Import'));
      await tester.pump();
      // Ten parts and the row of the task itself.
      expect(find.textContaining('Row: '), findsNWidgets(11));
      expect(find.text('+ 4 more'), findsOneWidget);
    });

    testWidgets('should show very deep nesting without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(240, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final handles = [profiler.begin('Root')];
      for (var i = 0; i < 30; i++) {
        handles.add(handles.last
            .begin('A long name for a part', tags: {'text': 'x' * 200}));
      }
      for (final handle in handles.reversed) {
        handle.stop();
      }
      await pumpOverlay(tester);
      await tester.ensureVisible(row('Root'));
      await tester.tap(row('Root'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('+ 20 more'), findsOneWidget);
    });

    testWidgets('should open one task at a time and close on reset',
        (tester) async {
      profiler.trace('A', () {}, tags: {'from': 'a'});
      profiler.trace('B', () {}, tags: {'from': 'b'});
      await pumpOverlay(tester);
      await tester.tap(row('A'));
      await tester.pump();
      await tester.tap(row('B'));
      await tester.pump();
      expect(find.textContaining('from: a'), findsNothing);
      expect(find.textContaining('from: b'), findsOneWidget);
      await tester.tap(find.text('Reset'));
      await tester.pump();
      profiler.trace('B', () {});
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(row('B'), findsOneWidget);
      expect(find.text('Recent runs'), findsNothing);
    });

    testWidgets('should work with a keyboard and screen readers',
        (tester) async {
      final semantics = tester.ensureSemantics();
      profiler.trace('API', () {});
      await pumpOverlay(tester);
      expect(tester.getSemantics(row('API')).tooltip, 'Show recent runs');
      Focus.of(tester.element(row('API'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.text('Recent runs'), findsOneWidget);
      expect(tester.getSemantics(row('API')).tooltip, 'Hide recent runs');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('should use the given labels', (tester) async {
      profiler.begin('API').stop(failed: true);
      await pumpOverlay(tester, labels: const ProfilerLabels.german());
      await tester.tap(row('API'));
      await tester.pump();
      expect(find.text('Letzte Messungen'), findsOneWidget);
      expect(find.textContaining('ms · Fehlgeschlagen'), findsOneWidget);
    });
  });

  group('profileLogSink', () {
    test('should write readable lines for accepted measurements', () {
      final lines = <String>[];
      final sink =
          profileLogSink(where: (entry) => entry.failed, output: lines.add);
      profiler.addSink(sink);
      profiler.trace('fine', () {});
      profiler.begin('API', tags: {'method': 'GET'}).stop(failed: true);
      profiler.removeSink(sink);
      profiler.begin('later').stop(failed: true);
      expect(lines, [
        matches(RegExp(r'^API: \d+\.\d{3}ms · failed · method: GET$')),
      ]);
    });

    test('should write to the developer log by default', () {
      profiler.addSink(profileLogSink());
      expect(() => profiler.trace('API', () {}), returnsNormally);
    });
  });
}
