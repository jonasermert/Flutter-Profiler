import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProfilerOverlay options', () {
    setUp(() => FlutterProfiler.configure(enabled: true, maxEntries: 1000));
    tearDown(FlutterProfiler.clear);

    Future<void> pumpOverlay(WidgetTester tester, ProfilerOverlay overlay) =>
        tester.pumpWidget(WidgetsApp(
          color: const Color(0xFF000000),
          builder: (context, child) => overlay,
        ));

    void busy(String key, int microseconds) => FlutterProfiler.trace(key, () {
          final watch = Stopwatch()..start();
          while (watch.elapsedMicroseconds < microseconds) {}
        });

    testWidgets('should start collapsed and show current data when expanded',
        (tester) async {
      await pumpOverlay(tester,
          const ProfilerOverlay(initiallyExpanded: false, child: SizedBox()));
      expect(find.text('Export JSON'), findsNothing);
      FlutterProfiler.trace('hidden', () {});
      await tester.pump();
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.tap(find.text('Profiler'));
      await tester.pump();
      expect(find.textContaining('hidden:'), findsOneWidget);
    });

    testWidgets('should place the panel at the given alignment',
        (tester) async {
      await pumpOverlay(
          tester,
          const ProfilerOverlay(
            initiallyExpanded: false,
            alignment: Alignment.bottomLeft,
            child: SizedBox(),
          ));
      final center = tester.getCenter(find.text('Profiler'));
      expect(center.dx, lessThan(400));
      expect(center.dy, greaterThan(500));
    });

    testWidgets('should order tasks and cycle through the orders',
        (tester) async {
      busy('often', 2000);
      busy('often', 2000);
      busy('often', 2000);
      busy('once', 4000);
      await pumpOverlay(
          tester,
          const ProfilerOverlay(
              initialSort: ProfilerSort.p95, child: SizedBox()));
      bool isAbove(String a, String b) =>
          tester.getTopLeft(find.textContaining('$a:')).dy <
          tester.getTopLeft(find.textContaining('$b:')).dy;

      // Compare with the measured values, which vary with the machine load.
      final often = FlutterProfiler.statisticsFor('often')!;
      final once = FlutterProfiler.statisticsFor('once')!;
      expect(isAbove('once', 'often'), once.p95 > often.p95);
      await tester.tap(find.text('Sort: p95'));
      await tester.pump();
      expect(isAbove('often', 'once'), often.total >= once.total);
      expect(find.textContaining('Total '), findsNWidgets(3));
      await tester.tap(find.text('Sort: Total time'));
      await tester.pump();
      expect(isAbove('often', 'once'), isTrue);
      expect(find.text('Sort: Recorded'), findsOneWidget);
    });

    testWidgets('should limit updates and still show the latest values',
        (tester) async {
      await pumpOverlay(tester, const ProfilerOverlay(child: SizedBox()));
      FlutterProfiler.trace('task', () {});
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('(x1)'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        FlutterProfiler.trace('task', () {});
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(find.textContaining('(x1)'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.textContaining('(x6)'), findsOneWidget);
    });

    testWidgets('should wait for asynchronous exports', (tester) async {
      final done = Completer<void>();
      await pumpOverlay(
          tester,
          ProfilerOverlay(
              onExport: (_) => done.future, child: const SizedBox()));
      await tester.tap(find.text('Export JSON'));
      await tester.pump();
      expect(find.text('Exporting …'), findsOneWidget);
      expect(find.text('Export finished.'), findsNothing);
      done.complete();
      await tester.pumpAndSettle();
      expect(find.text('Export finished.'), findsOneWidget);
    });

    testWidgets('should report asynchronous export failures', (tester) async {
      await pumpOverlay(
          tester,
          ProfilerOverlay(
            onExport: (_) async => throw StateError('Upload failed'),
            child: const SizedBox(),
          ));
      await tester.tap(find.text('Export JSON'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isA<StateError>());
      expect(find.text('Export failed. Try again.'), findsOneWidget);
    });

    testWidgets('should export CSV through the callback or clipboard',
        (tester) async {
      FlutterProfiler.trace('task', () {});
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied =
                (call.arguments as Map<dynamic, dynamic>)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpOverlay(tester, const ProfilerOverlay(child: SizedBox()));
      await tester.tap(find.text('Export CSV'));
      await tester.pumpAndSettle();
      expect(copied, FlutterProfiler.exportCsv());

      String? exported;
      await pumpOverlay(
          tester,
          ProfilerOverlay(
              onExportCsv: (csv) => exported = csv, child: const SizedBox()));
      await tester.tap(find.text('Export CSV'));
      await tester.pumpAndSettle();
      expect(exported, FlutterProfiler.exportCsv());
    });

    testWidgets('should support German and custom labels', (tester) async {
      await pumpOverlay(
          tester,
          const ProfilerOverlay(
              labels: ProfilerLabels.german(), child: SizedBox()));
      expect(find.text('Zurücksetzen'), findsOneWidget);
      await pumpOverlay(
          tester,
          const ProfilerOverlay(
              labels: ProfilerLabels(reset: 'Start over'), child: SizedBox()));
      expect(find.text('Start over'), findsOneWidget);
      expect(find.text('Export JSON'), findsOneWidget);
    });
  });
}
