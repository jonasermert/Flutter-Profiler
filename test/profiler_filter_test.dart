// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Profiler profiler;
  setUp(() => profiler = Profiler(
        enabled: true,
        slowThreshold: const Duration(milliseconds: 100),
      ));

  Future<void> pumpOverlay(
    WidgetTester tester, {
    ProfilerLabels labels = const ProfilerLabels(),
    AlignmentGeometry alignment = Alignment.topRight,
    bool enabled = true,
  }) =>
      tester.pumpWidget(WidgetsApp(
        color: const Color(0xFF000000),
        builder: (context, child) => ProfilerOverlay(
          profiler: profiler,
          labels: labels,
          alignment: alignment,
          enabled: enabled,
          child: const SizedBox(),
        ),
      ));

  void addTasks(int count) {
    for (var i = 0; i < count; i++) {
      profiler.trace('Task $i', () {});
    }
  }

  final field = find.byType(EditableText);

  group('Filter by name', () {
    testWidgets('should appear from six tasks', (tester) async {
      addTasks(5);
      await pumpOverlay(tester);
      expect(field, findsNothing);
      profiler.trace('Load user', () {});
      await tester.pump();
      await tester.pump();
      expect(field, findsOneWidget);
      expect(find.text('Filter by name'), findsOneWidget);
    });

    testWidgets('should work without Material and ignore case', (tester) async {
      addTasks(6);
      profiler.trace('Load user', () {});
      await pumpOverlay(tester);
      await tester.tap(field);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(field, ' load ');
      await tester.pump();
      expect(find.textContaining('Load user:'), findsOneWidget);
      expect(find.textContaining('Task '), findsNWidgets(1)); // The note.
      expect(find.text('Filter by name'), findsNothing);

      await tester.enterText(field, 'xyz');
      await tester.pump();
      expect(find.text('No matching tasks.'), findsOneWidget);

      await tester.tap(find.byWidgetPredicate((widget) =>
          widget is Semantics && widget.properties.tooltip == 'Clear filter'));
      await tester.pump();
      expect(find.textContaining('Load user:'), findsOneWidget);
      expect(find.textContaining('Task 3:'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('should keep the input connection while the list changes',
        (tester) async {
      addTasks(6);
      profiler.begin('Sync');
      await tester
          .runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await pumpOverlay(tester);
      expect(find.text('Running'), findsOneWidget);
      await tester.showKeyboard(field);
      final state = tester.state(field);
      for (final text in ['t', 'task 1', 'xyz', '']) {
        tester.testTextInput.enterText(text);
        await tester.pump();
        expect(tester.state(field), same(state), reason: '"$text"');
        expect(tester.testTextInput.hasAnyClients, isTrue);
      }
    });

    testWidgets('should stay while it is in use', (tester) async {
      addTasks(6);
      await pumpOverlay(tester);
      await tester.enterText(field, 'task');
      profiler.clear();
      await tester.pump();
      await tester.pump();
      expect(field, findsOneWidget);
      expect(find.text('No completed measurements yet.'), findsOneWidget);
    });

    testWidgets('should be labeled for assistive technology', (tester) async {
      final semantics = tester.ensureSemantics();
      addTasks(6);
      await pumpOverlay(tester);
      expect(
        tester.getSemantics(field),
        containsSemantics(label: 'Filter by name', isTextField: true),
      );
      semantics.dispose();
    });

    testWidgets('should be reachable with Tab and leave it again',
        (tester) async {
      addTasks(6);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) =>
            ProfilerOverlay(profiler: profiler, child: child!),
        home: Scaffold(
          body: TextButton(
            autofocus: true,
            onPressed: () {},
            child: const Text('App'),
          ),
        ),
      ));
      await tester.pump();
      bool focused() =>
          tester.widget<EditableText>(field).focusNode.hasPrimaryFocus;
      // Heading, order, choice, field.
      for (var i = 0; i < 4; i++) {
        expect(focused(), isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(focused(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focused(), isFalse);
    });

    testWidgets('should make room for the keyboard only while typing',
        (tester) async {
      addTasks(6);
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      addTearDown(tester.view.reset);
      await pumpOverlay(tester, alignment: Alignment.bottomRight);
      final panel = find.byType(SingleChildScrollView);
      final before = tester.getBottomLeft(panel).dy;
      await tester.showKeyboard(field);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(panel).dy, before - 200);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('should show only tasks with slow or failed runs',
      (tester) async {
    addTasks(2);
    profiler.begin('Broken').stop(failed: true);
    profiler.configure(slowThresholds: {'Heavy': Duration.zero});
    for (var i = 0; i < 2; i++) {
      profiler.trace('Heavy', () {
        final watch = Stopwatch()..start();
        while (watch.elapsedMicroseconds < 100) {}
      });
    }
    await pumpOverlay(tester);
    expect(find.textContaining('Slow 2'), findsOneWidget);
    await tester.tap(find.text('Show: All'));
    await tester.pump();
    expect(find.textContaining('Task 0:'), findsNothing);
    expect(find.textContaining('Heavy:'), findsOneWidget);
    expect(find.textContaining('Broken:'), findsOneWidget);

    profiler.clear();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.tap(find.text('Show: Slow or failed'));
    await tester.pump();
    expect(find.textContaining('Show:'), findsNothing);
  });

  testWidgets('should show German texts', (tester) async {
    addTasks(6);
    await pumpOverlay(tester, labels: const ProfilerLabels.german());
    await tester.tap(find.text('Anzeige: Alle'));
    await tester.pump();
    expect(find.text('Anzeige: Langsam oder fehlerhaft'), findsOneWidget);
    expect(find.text('Keine passenden Aufgaben.'), findsOneWidget);
    expect(find.text('Nach Name filtern'), findsOneWidget);
  });

  testWidgets('should show tasks that keep running', (tester) async {
    final hanging = [profiler.begin('Sync'), profiler.begin('Sync')];
    for (var i = 0; i < 6; i++) {
      profiler.begin('Job $i');
    }
    await pumpOverlay(tester);
    expect(find.text('Running'), findsNothing);
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    // Nothing completes, so only the timer can update the panel.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Running'), findsOneWidget);
    expect(find.text('Sync: 1 s (x2)'), findsOneWidget);
    expect(find.text('+ 2 more'), findsOneWidget);

    hanging.first.stop();
    await tester.pump();
    await tester.pump();
    expect(find.text('Sync: 1 s'), findsOneWidget);
    profiler.clear();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('Running'), findsNothing);
  });

  testWidgets('should not update a collapsed or hidden panel', (tester) async {
    profiler.begin('Sync');
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await pumpOverlay(tester);
    expect(find.text('Running'), findsOneWidget);
    await tester.tap(find.text('Profiler'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(find.text('Profiler'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(find.text('Running'), findsOneWidget);
    await pumpOverlay(tester, enabled: false);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(find.text('Running'), findsNothing);
  });
}
