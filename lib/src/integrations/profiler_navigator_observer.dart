import 'package:flutter/widgets.dart';

import '../core/profiler.dart';
import '../core/profiler_logic.dart';

/// Measures how long it takes to open a page.
///
/// Add it to `navigatorObservers` of your app, or to `observers` of a nested
/// navigator or a router. Each navigator needs its own observer.
///
/// A measurement starts when a page is pushed or replaces another one. It ends
/// after its first frame has been built, laid out and painted. The transition
/// and data that loads later are not included.
class ProfilerNavigatorObserver extends NavigatorObserver {
  /// Creates an observer that records with [profiler], or with
  /// [FlutterProfiler.instance] by default.
  ProfilerNavigatorObserver({
    Profiler? profiler,
    this.nameOf = defaultName,
  }) : _profiler = profiler;

  final Profiler? _profiler;

  /// Returns the task name for a route, or `null` to skip it.
  ///
  /// Uses [defaultName] by default. Pass your own function if route names
  /// contain IDs or personal data, because task names end up in exports.
  final String? Function(Route<dynamic> route) nameOf;

  /// Names pages such as `Open /settings`, and skips dialogs and menus.
  static String? defaultName(Route<dynamic> route) => route is PageRoute
      ? 'Open ${route.settings.name ?? 'unnamed page'}'
      : null;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _measure(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (newRoute != null) _measure(newRoute);
  }

  void _measure(Route<dynamic> route) {
    final name = nameOf(route);
    if (name == null) return;
    final task = (_profiler ?? FlutterProfiler.instance).begin(name);
    WidgetsBinding.instance.addPostFrameCallback((_) => task.stop());
  }
}
