import 'dart:convert';

import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_profiler/src/integrations/devtools_service.dart';
import 'package:flutter_profiler_devtools_extension/src/live_history.dart';
import 'package:flutter_profiler_devtools_extension/src/profiler_view.dart';
import 'package:flutter_profiler_devtools_extension/src/timeline_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Profiler app;
  late LiveHistory history;
  late List<String> calls;
  Object? failure;
  final copied = <String>[];

  setUp(() {
    failure = null;
    copied.clear();
    calls = [];
    app = Profiler(enabled: true);
    // The real answers of the package, without a connection.
    final service = DevToolsService(app);
    history = LiveHistory((method, [arguments = const {}]) async {
      calls.add(method);
      if (failure case final failure?) throw failure;
      if (method == 'clear') {
        app.clear();
        return {};
      }
      return jsonDecode(service.history(arguments['revision']))
          as Map<String, dynamic>;
    });
  });

  void add(String key, int milliseconds, {bool failed = false}) =>
      app.addEntries([
        ProfileEntry(
          key: key,
          elapsed: Duration(milliseconds: milliseconds),
          timestamp: DateTime.utc(2026, 1, 1, 0, 0, app.entries.length),
          failed: failed,
          tags: {'run': '${app.entries.length}'},
        ),
      ]);

  Future<void> pumpView(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(history.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ProfilerView(history: history, onCopy: copied.add),
      ),
    );
    history.start();
    await tester.pump();
    await tester.pump();
  }

  Future<void> tick(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  testWidgets('should show tasks, details and live changes', (tester) async {
    add('Load', 30);
    add('Save', 2);
    await pumpView(tester);
    expect(find.text('Load'), findsOneWidget);
    expect(find.text('30.000 ms'), findsNWidgets(5));

    await tester.tap(find.text('Load'));
    await tester.pumpAndSettle();
    expect(find.text('Duration: 30.000 ms'), findsOneWidget);
    expect(find.text('Slow, above 16.000 ms'), findsOneWidget);
    expect(find.text('run: 0'), findsOneWidget);

    add('New', 5, failed: true);
    app.begin('Hanging');
    await tick(tester);
    expect(find.text('New'), findsOneWidget);
    expect(find.textContaining('Running: Hanging'), findsOneWidget);
    // The selection survives updates.
    expect(find.text('Duration: 30.000 ms'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('should follow parts and their task', (tester) async {
    final task = app.begin('Checkout');
    task.trace('Pay', () {});
    task.stop();
    await pumpView(tester);
    await tester.tap(find.text('Pay'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Part of Checkout'));
    await tester.pumpAndSettle();
    expect(find.text('Parts'), findsOneWidget);
    expect(find.textContaining('Pay: '), findsOneWidget);
  });

  testWidgets('should filter and sort tasks', (tester) async {
    add('Load', 3);
    add('Save', 40);
    add('Sync', 5, failed: true);
    await pumpView(tester);
    double y(String name) => tester.getCenter(find.text(name)).dy;
    await tester.tap(find.text('p95'));
    await tester.pumpAndSettle();
    expect(y('Save'), lessThan(y('Sync')));
    expect(y('Sync'), lessThan(y('Load')));

    await tester.tap(find.text('Slow or failed'));
    await tester.pumpAndSettle();
    expect(find.text('Load'), findsNothing);
    expect(find.text('Sync'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'sa');
    await tester.pumpAndSettle();
    expect(find.text('Sync'), findsNothing);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('should pause, copy and clear', (tester) async {
    add('Load', 3);
    await pumpView(tester);
    await tester.tap(find.text('Pause'));
    await tester.pump();
    final count = calls.length;
    add('Save', 3);
    await tick(tester);
    expect(calls, hasLength(count));
    expect(find.text('Save'), findsNothing);
    await tester.tap(find.text('Resume'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Save'), findsOneWidget);

    await tester.tap(find.text('Copy JSON'));
    expect(Profiler.fromTimelineJson(copied.single).entries, hasLength(2));
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(app.entries, isEmpty);
    expect(find.text('No completed measurements yet.'), findsOneWidget);
  });

  testWidgets('should explain missing connections and errors', (tester) async {
    failure = const ProfilerUnavailable();
    await pumpView(tester);
    expect(find.textContaining('Waiting for an app'), findsOneWidget);
    failure = null;
    add('Load', 3);
    await tick(tester);
    expect(find.text('Load'), findsOneWidget);
    failure = const ProfilerUnavailable();
    await tick(tester);
    expect(find.textContaining('These are the last results'), findsOneWidget);
    expect(find.text('Load'), findsOneWidget);
    failure = StateError('broken');
    await tick(tester);
    expect(find.textContaining('broken'), findsOneWidget);
    failure = null;
    app.configure(enabled: false);
    await tick(tester);
    expect(find.text('Recording is disabled in the app.'), findsOneWidget);
  });

  testWidgets('should fit into a narrow side panel', (tester) async {
    add('A task with a rather long name', 30);
    await pumpView(tester);
    tester.view.physicalSize = const Size(400, 600);
    await tester.pumpAndSettle();
    await tester.tap(find.text('A task with a rather long name'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('should keep names on bars readable', (tester) async {
    for (final brightness in Brightness.values) {
      late ProfileColors colors;
      await tester.pumpWidget(
        Theme(
          data: ThemeData(brightness: brightness),
          child: Builder(
            builder: (context) {
              colors = ProfileColors.of(context);
              return const SizedBox();
            },
          ),
        ),
      );
      for (final bar in [colors.normal, colors.slow, colors.failed]) {
        final light = [bar.computeLuminance(), colors.onBar.computeLuminance()]
          ..sort();
        expect((light[1] + 0.05) / (light[0] + 0.05), greaterThan(4.5));
      }
    }
  });

  testWidgets('should zoom, move and select on the timeline', (tester) async {
    add('Load', 900);
    await pumpView(tester);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump();
    final legend = tester.getTopLeft(find.text('Normal')).dy;
    await tester.dragFrom(Offset(700, legend - 100), const Offset(-80, 0));
    await tester.pump();
    await tester.tap(find.text('Show all'));
    await tester.pump();
    // The only bar fills the first row below the axis.
    final top = tester.getBottomLeft(find.byType(Divider).first).dy;
    await tester.tapAt(Offset(700, top + 24 + 11));
    await tester.pumpAndSettle();
    expect(find.text('Duration: 900.000 ms'), findsOneWidget);
    await tester.tapAt(Offset(700, legend - 60));
    await tester.pumpAndSettle();
    expect(find.textContaining('Select a bar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
