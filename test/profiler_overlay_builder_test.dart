// The README documents MaterialApp.builder, so this suite uses it on purpose.
// package:material_ui is no option while Flutter 3.16 is supported.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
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

      await tester.tap(find.text('Zurücksetzen'));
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
}
