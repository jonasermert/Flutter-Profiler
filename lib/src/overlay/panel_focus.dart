import 'package:flutter/widgets.dart';

/// Lets Tab move between the application and the profiler panel.
///
/// Every route keeps the focus within its own scope. A panel in an app builder
/// lies outside of all routes, so Tab would never reach it. This widget moves
/// the focus to the panel after the last widget of a route, and back after the
/// last button of the panel. Panels in the same scope as the application, for
/// example below `home`, keep the regular order.
class PanelFocus extends StatefulWidget {
  /// Connects the application with a panel that [builder] passes to
  /// [PanelFocusState.wrapPanel].
  const PanelFocus({super.key, required this.builder});

  /// Builds the application together with the panel.
  final Widget Function(BuildContext context, PanelFocusState focus) builder;

  @override
  State<PanelFocus> createState() => PanelFocusState();
}

/// Holds the panel's focus node and the scope to return to.
class PanelFocusState extends State<PanelFocus> {
  final _panelNode = FocusNode(
    debugLabel: 'Profiler panel',
    canRequestFocus: false,
    skipTraversal: true,
  );
  FocusScopeNode? _appScope;

  @override
  void dispose() {
    _panelNode.dispose();
    super.dispose();
  }

  /// Marks [panel] as the profiler panel.
  Widget wrapPanel(Widget panel) => Focus(
        focusNode: _panelNode,
        includeSemantics: false,
        child: panel,
      );

  @override
  Widget build(BuildContext context) => Actions(
        actions: {
          NextFocusIntent: _NextAction(this),
          PreviousFocusIntent: _PreviousAction(this),
        },
        child: widget.builder(context, this),
      );

  /// Crosses the border between application and panel if [forward] leads there.
  bool _cross({required bool forward}) {
    final target = _findTarget(forward: forward);
    if (target == null) return false;
    target.requestFocus();
    if (target.context case final context?) {
      // The target can lie beyond either edge; each call acts on one of them.
      for (final policy in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(context, alignmentPolicy: policy);
      }
    }
    return true;
  }

  /// The node to focus, or `null` to keep the regular order.
  FocusNode? _findTarget({required bool forward}) {
    final current = primaryFocus;
    final currentScope = current?.nearestScope;
    if (current == null || currentScope == null) return null;
    final panel = _panelNode.traversalDescendants.toList()
      ..sort((a, b) {
        final vertical = a.rect.top.compareTo(b.rect.top);
        return vertical != 0 ? vertical : a.rect.left.compareTo(b.rect.left);
      });
    if (panel.isEmpty) return null;

    final index = panel.indexOf(current);
    if (index >= 0) {
      final next = index + (forward ? 1 : -1);
      final appScope = _appScope;
      if (appScope?.context?.mounted != true) return null;
      if (next >= 0 && next < panel.length) return panel[next];
      return _edgeOf(appScope!, first: forward) ??
          (forward ? panel.first : panel.last);
    }

    if (currentScope == _panelNode.nearestScope) return null;
    final edge = _edgeOf(currentScope, first: !forward);
    if (edge != null && edge != current) return null;
    _appScope = currentScope;
    return forward ? panel.first : panel.last;
  }

  /// The first or last widget that Tab reaches in [scope].
  FocusNode? _edgeOf(FocusScopeNode scope, {required bool first}) {
    if (scope.traversalDescendants.isEmpty) return null;
    final policy =
        FocusTraversalGroup.maybeOfNode(scope) ?? ReadingOrderTraversalPolicy();
    return first
        ? policy.findFirstFocus(scope, ignoreCurrentFocus: true)
        : policy.findLastFocus(scope, ignoreCurrentFocus: true);
  }
}

class _NextAction extends NextFocusAction {
  _NextAction(this._focus);

  final PanelFocusState _focus;

  @override
  bool invoke(NextFocusIntent intent) =>
      _focus._cross(forward: true) || _invokeOuter(_focus.context, intent);
}

class _PreviousAction extends PreviousFocusAction {
  _PreviousAction(this._focus);

  final PanelFocusState _focus;

  @override
  bool invoke(PreviousFocusIntent intent) =>
      _focus._cross(forward: false) || _invokeOuter(_focus.context, intent);
}

/// Runs the action that would apply without the panel.
///
/// Only an explicit `false` lets the platform handle the key.
bool _invokeOuter<T extends Intent>(BuildContext context, T intent) =>
    Actions.maybeInvoke<T>(context, intent) != false;
