// package:material_ui is no option while Flutter 3.16 is supported.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_profiler/flutter_profiler.dart';

void main() {
  // Requests may take longer than the default threshold of 16 ms.
  FlutterProfiler.configure(
    slowThresholds: {'Request': const Duration(milliseconds: 200)},
  );
  runApp(const ProfilerExample());
}

/// Demonstrates concurrent requests, nested tasks, errors and the live overlay.
class ProfilerExample extends StatelessWidget {
  const ProfilerExample({super.key});

  Future<void> _runTasks() async {
    FlutterProfiler.trace('Calculate sum', () {
      var sum = 0;
      for (var i = 0; i < 100000; i++) {
        sum += i;
      }
      return sum;
    });
    // Tap "Checkout" in the panel to see its parts and tags.
    final checkout = FlutterProfiler.begin('Checkout', tags: {'items': '3'});
    checkout.trace('Validate cart', () {});
    await checkout.traceFuture(
      'Pay',
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
      tags: {'method': 'card'},
    );
    checkout.stop();
    await Future.wait([
      FlutterProfiler.traceFuture('Request', () async {
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }),
      FlutterProfiler.traceFuture('Request', () async {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }),
      Future<void>.delayed(const Duration(milliseconds: 100))
          .profiled('Profiled future'),
      FlutterProfiler.traceFuture<void>('Failing request', () async {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        throw StateError('Example request error');
      }).catchError((Object error) {}),
    ]);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Flutter Profiler Example',
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
        builder: (context, child) => ProfilerOverlay(child: child!),
        home: Scaffold(
          appBar: AppBar(title: const Text('Profiler Example')),
          body: Center(
            child: FilledButton(
              onPressed: _runTasks,
              child: const Text('Measure tasks'),
            ),
          ),
        ),
      );
}
