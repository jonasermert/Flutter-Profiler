// The README documents MaterialApp.builder, so this suite uses it on purpose.
// package:material_ui is no option while Flutter 3.16 is supported.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProfilerOverlay in an app builder', () {
    setUp(() => FlutterProfiler.configure(enabled: true, maxEntries: 1000));
    tearDown(FlutterProfiler.clear);

    // An app builder sits above the Navigator and therefore has no Overlay.
    Future<void> verifyPanel(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      FlutterProfiler.trace('request', () => 1);
      await tester.pumpAndSettle();
      expect(find.textContaining('request:'), findsOneWidget);

      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(FlutterProfiler.entries, isEmpty);
      expect(tester.takeException(), isNull);
    }

    testWidgets('should work in MaterialApp.builder', (tester) async {
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => ProfilerOverlay(child: child!),
        home: const Scaffold(body: Text('Application')),
      ));
      await verifyPanel(tester);
    });

    testWidgets('should work in WidgetsApp.builder without Material',
        (tester) async {
      await tester.pumpWidget(WidgetsApp(
        color: const Color(0xFF000000),
        builder: (context, child) =>
            const ProfilerOverlay(child: Text('Application')),
      ));
      await verifyPanel(tester);
    });
  });

  group('Tab key', () {
    setUp(() => FlutterProfiler.configure(enabled: true, maxEntries: 1000));
    tearDown(FlutterProfiler.clear);

    const panel = ['Profiler', 'Export JSON', 'Export CSV', 'Reset'];

    /// The text of the focused button.
    String? focused() {
      String? text;
      void visit(Element element) {
        final widget = element.widget;
        if (text == null && widget is Text) text = widget.data;
        if (text == null) element.visitChildElements(visit);
      }

      final context = primaryFocus?.context;
      if (primaryFocus is! FocusScopeNode) context?.visitChildElements(visit);
      return text;
    }

    Future<List<String?>> press(WidgetTester tester, int times,
        {bool backwards = false}) async {
      final result = <String?>[];
      if (backwards) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      for (var i = 0; i < times; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        result.add(focused());
      }
      if (backwards) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      return result;
    }

    Widget button(String label, [VoidCallback? onPressed]) =>
        TextButton(onPressed: onPressed ?? () {}, child: Text(label));

    Widget inBuilder(Widget page) => MaterialApp(
          builder: (context, child) => ProfilerOverlay(child: child!),
          home: Scaffold(body: page),
        );

    testWidgets('should move from the app through the panel and back',
        (tester) async {
      await tester.pumpWidget(
          inBuilder(Column(children: [button('First'), button('Second')])));
      await tester.pump();
      expect(await press(tester, 8),
          ['First', 'Second', ...panel, 'First', 'Second']);
      expect(await press(tester, 7, backwards: true),
          ['First', ...panel.reversed, 'Second', 'First']);
    });

    testWidgets('should operate the panel in an app builder', (tester) async {
      await tester.pumpWidget(inBuilder(button('Only')));
      await tester.pump();
      expect((await press(tester, 2)).last, 'Profiler');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Export JSON'), findsNothing);
      expect(await press(tester, 2), ['Only', 'Profiler']);
    });

    testWidgets('should reach the panel from a page without focusable widgets',
        (tester) async {
      await tester.pumpWidget(inBuilder(const Text('Empty')));
      await tester.pump();
      expect(await press(tester, 5), [...panel, 'Profiler']);
    });

    testWidgets('should return to an open dialog and survive its removal',
        (tester) async {
      await tester.pumpWidget(inBuilder(Builder(
        builder: (context) => button(
          'Open',
          () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(actions: [
              button('Close', () => Navigator.pop(context)),
            ]),
          ),
        ),
      )));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(await press(tester, 6), ['Close', ...panel, 'Close']);
      expect((await press(tester, 1)).last, 'Profiler');
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(await press(tester, 8), contains('Open'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('should keep the regular order below home', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ProfilerOverlay(child: Scaffold(body: button('Only'))),
      ));
      await tester.pump();
      expect(await press(tester, 6), ['Only', ...panel, 'Only']);
    });

    testWidgets('should scroll focused buttons into view', (tester) async {
      tester.view.physicalSize = const Size(320, 300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (var i = 0; i < 20; i++) {
        FlutterProfiler.trace('Task $i', () {});
      }
      await tester.pumpWidget(inBuilder(const Text('Empty')));
      await tester.pump();
      expect(await press(tester, 1, backwards: true), ['Reset']);
      await tester.pumpAndSettle();
      expect(find.text('Reset').hitTestable(), findsOneWidget);
    });
  });
}
