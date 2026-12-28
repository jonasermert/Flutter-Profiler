// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Profiler profiler;
  setUp(() => profiler = Profiler(enabled: true));
  List<String> keys() => [for (final entry in profiler.entries) entry.key];

  Future<NavigatorState> pumpApp(
    WidgetTester tester,
    ProfilerNavigatorObserver observer,
  ) async {
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [observer],
      routes: {
        '/': (_) => const Text('home'),
        '/details': (_) => Builder(builder: (_) {
              final watch = Stopwatch()..start();
              while (watch.elapsedMilliseconds < 5) {}
              return const Text('details');
            }),
      },
    ));
    return tester.state<NavigatorState>(find.byType(Navigator));
  }

  testWidgets('should measure opened and replaced pages', (tester) async {
    final navigator =
        await pumpApp(tester, ProfilerNavigatorObserver(profiler: profiler));
    expect(keys(), ['Open /']);

    navigator.pushNamed('/details');
    expect(profiler.running.single.key, 'Open /details');
    await tester.pump();
    // The first frame is enough; the transition is still running.
    expect(keys(), ['Open /', 'Open /details']);
    expect(profiler.entries.last.elapsed,
        greaterThanOrEqualTo(const Duration(milliseconds: 5)));
    await tester.pumpAndSettle();

    navigator.pushReplacementNamed('/');
    await tester.pumpAndSettle();
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Text('x')));
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    expect(keys(), ['Open /', 'Open /details', 'Open /', 'Open unnamed page']);
    expect(profiler.activeCount, 0);
  });

  testWidgets('should skip dialogs unless they are named', (tester) async {
    await pumpApp(tester, ProfilerNavigatorObserver(profiler: profiler));
    showDialog<void>(
        context: tester.element(find.text('home')),
        builder: (_) => const Text('dialog'));
    await tester.pumpAndSettle();
    expect(keys(), ['Open /']);
  });

  testWidgets('should use custom names', (tester) async {
    final navigator = await pumpApp(
      tester,
      ProfilerNavigatorObserver(
        profiler: profiler,
        nameOf: (route) =>
            route.settings.name == '/' ? null : 'Page ${route.settings.name}',
      ),
    );
    navigator.pushNamed('/details');
    await tester.pumpAndSettle();
    expect(keys(), ['Page /details']);
  });

  testWidgets('should record with the shared profiler by default',
      (tester) async {
    addTearDown(FlutterProfiler.clear);
    FlutterProfiler.configure(enabled: true);
    FlutterProfiler.clear();
    await pumpApp(tester, ProfilerNavigatorObserver());
    expect(FlutterProfiler.entries.single.key, 'Open /');
  });
}
