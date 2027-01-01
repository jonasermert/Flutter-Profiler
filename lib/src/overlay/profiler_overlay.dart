import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/profiler.dart';
import '../core/profiler_logic.dart';
import '../models/profile_entry.dart';
import '../models/profile_statistics.dart';
import 'panel_focus.dart';
import 'profiler_labels.dart';
import 'search_field.dart';
import 'task_details.dart';

const _panelColor = Color(0xF2222222);
const _textColor = Color(0xFFFFFFFF);
const _slowColor = Color(0xFFFFAB40);

/// The shortest time between two panel updates caused by new measurements.
const _updateInterval = Duration(milliseconds: 100);

/// Shorter running tasks are hidden, because they would only flicker.
const _minRunningTime = Duration(seconds: 1);

/// The most names of running tasks shown.
const _maxRunning = 5;

/// The number of tasks from which they can be filtered by name.
const _minTasksForSearch = 6;

/// The order of tasks in the profiler panel.
enum ProfilerSort {
  /// Tasks in the order in which they were first recorded.
  recorded,

  /// Tasks with the highest 95th percentile first.
  p95,

  /// Tasks with the highest total duration first.
  total,
}

/// A scrollable development panel above [child], hidden in release by default.
///
/// Place it in the `builder` of a `MaterialApp`, `CupertinoApp` or `WidgetsApp`,
/// or anywhere below one. The panel needs neither Material nor an [Overlay]
/// ancestor. [enabled] can explicitly show the panel in profile mode or hide
/// it in development.
class ProfilerOverlay extends StatefulWidget {
  /// Creates a panel above [child].
  const ProfilerOverlay({
    super.key,
    required this.child,
    this.profiler,
    this.enabled = !kReleaseMode,
    this.onExport,
    this.onExportCsv,
    this.initiallyExpanded = true,
    this.alignment = Alignment.topRight,
    this.initialSort = ProfilerSort.recorded,
    this.labels = const ProfilerLabels(),
  });

  /// The application content beneath the panel.
  final Widget child;

  /// The profiler to show, or [FlutterProfiler.instance] by default.
  final Profiler? profiler;

  /// Whether the panel is visible, independently of profiler recording.
  final bool enabled;

  /// Receives JSON instead of copying it to the system clipboard when supplied.
  ///
  /// The panel waits for a returned future before it reports success, and
  /// reports its error if it fails.
  final FutureOr<void> Function(String json)? onExport;

  /// Receives CSV instead of copying it to the system clipboard when supplied.
  ///
  /// Futures are handled as in [onExport].
  final FutureOr<void> Function(String csv)? onExportCsv;

  /// Whether the panel starts expanded.
  final bool initiallyExpanded;

  /// Where the panel is placed above [child].
  final AlignmentGeometry alignment;

  /// The order of tasks until it is changed in the panel.
  final ProfilerSort initialSort;

  /// The texts shown in the panel.
  final ProfilerLabels labels;

  @override
  State<ProfilerOverlay> createState() => _ProfilerOverlayState();
}

class _ProfilerOverlayState extends State<ProfilerOverlay> {
  late bool _expanded = widget.initiallyExpanded;
  late ProfilerSort _sort = widget.initialSort;
  late StreamSubscription<void> _subscription;
  Timer? _updateTimer;

  /// Shows tasks that keep running, since only finished ones cause updates.
  Timer? _runningTimer;
  bool _updatePending = false;
  bool _exporting = false;
  String? _feedback;

  final _search = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'Profiler filter');
  bool _onlyProblems = false;

  /// Reused like the rows, because text fields are expensive to rebuild.
  late SearchField _searchField = _createSearchField();

  /// The task whose latest runs are shown.
  String? _openTask;

  /// Unchanged rows are reused, so an update rebuilds only what it changes.
  final _rows = <String, _TaskRow>{};

  Profiler get _profiler => widget.profiler ?? FlutterProfiler.instance;

  @override
  void initState() {
    super.initState();
    _subscription = _profiler.changes.listen((_) => _scheduleUpdate());
    _search.addListener(_rebuild);
    _searchFocus.addListener(_rebuild);
    _watchRunningTasks();
  }

  @override
  void didUpdateWidget(ProfilerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _watchRunningTasks();
    if (oldWidget.labels.search != widget.labels.search) {
      _searchField = _createSearchField();
    }
    if (oldWidget.profiler == widget.profiler) return;
    unawaited(_subscription.cancel());
    _subscription = _profiler.changes.listen((_) => _scheduleUpdate());
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    _updateTimer?.cancel();
    _runningTimer?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  SearchField _createSearchField() => SearchField(
        controller: _search,
        focusNode: _searchFocus,
        label: widget.labels.search,
      );

  void _rebuild() => setState(() {});

  /// Checks for long-running tasks only while the panel can show them.
  void _watchRunningTasks() {
    if (!widget.enabled || !_expanded) {
      _runningTimer?.cancel();
      _runningTimer = null;
      return;
    }
    _runningTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (_profiler.activeCount > 0 && _longRunning().isNotEmpty) _rebuild();
    });
  }

  /// The longest time and the number of running tasks for each name.
  Map<String, (Duration, int)> _longRunning() {
    final tasks = <String, (Duration, int)>{};
    for (final task in _profiler.running) {
      if (task.elapsed < _minRunningTime || !_matchesSearch(task.key)) continue;
      // Running tasks are ordered by start, so the first one is the longest.
      final (elapsed, count) = tasks[task.key] ?? (task.elapsed, 0);
      tasks[task.key] = (elapsed, count + 1);
    }
    return tasks;
  }

  bool _matchesSearch(String key) =>
      key.toLowerCase().contains(_search.text.trim().toLowerCase());

  /// Updates at once, then at most once per [_updateInterval].
  void _scheduleUpdate() {
    if (!widget.enabled || !_expanded) return;
    if (_updateTimer != null) {
      _updatePending = true;
      return;
    }
    setState(() {});
    _updateTimer = Timer(_updateInterval, () {
      _updateTimer = null;
      if (!_updatePending) return;
      _updatePending = false;
      _scheduleUpdate();
    });
  }

  Future<void> _export(
    String Function() createExport,
    FutureOr<void> Function(String)? callback,
  ) async {
    setState(() {
      _exporting = true;
      _feedback = null;
    });
    String feedback;
    try {
      final data = createExport();
      if (callback != null) {
        await callback(data);
        feedback = widget.labels.exported;
      } else {
        await Clipboard.setData(ClipboardData(text: data));
        feedback = widget.labels.copied;
      }
    } catch (error, stackTrace) {
      feedback = widget.labels.exportFailed;
      FlutterError.reportError(FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'flutter_profiler',
        context: ErrorDescription('while exporting profiler history'),
      ));
    }
    if (!mounted) return;
    setState(() {
      _exporting = false;
      _feedback = feedback;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return PanelFocus(builder: _buildStack);
  }

  Widget _buildStack(BuildContext context, PanelFocusState focus) {
    // Only the filter needs room for the keyboard; typing in the application
    // must not move the panel.
    final keyboard =
        _searchFocus.hasFocus ? MediaQuery.viewInsetsOf(context).bottom : 0.0;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned.fill(
          child: SafeArea(
            minimum: EdgeInsets.fromLTRB(8, 8, 8, 8 + keyboard),
            child: LayoutBuilder(builder: (context, constraints) {
              return Align(
                alignment: widget.alignment,
                child: SizedBox(
                  width: math.min(320, constraints.maxWidth),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      color: _panelColor,
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x66000000),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: constraints.maxHeight,
                      ),
                      child: SingleChildScrollView(
                        primary: false,
                        padding: const EdgeInsets.all(12),
                        child: focus.wrapPanel(_buildPanel()),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  List<ProfileStatistics> _sortedStatistics() {
    final statistics = _profiler.getStatistics().values.toList();
    // mergeSort is stable, so equal tasks keep their recorded order.
    switch (_sort) {
      case ProfilerSort.recorded:
        break;
      case ProfilerSort.p95:
        mergeSort(statistics, compare: (a, b) => b.p95.compareTo(a.p95));
      case ProfilerSort.total:
        mergeSort(statistics, compare: (a, b) => b.total.compareTo(a.total));
    }
    return statistics;
  }

  Widget _buildTask(ProfileStatistics task) {
    final labels = widget.labels;
    final slow = _profiler.isSlow(task.key);
    final slowCount = _profiler.slowCountFor(task.key);
    final open = _openTask == task.key;
    final text = [
      '${task.key}: ${formatMilliseconds(task.average)} (x${task.count})',
      'p95 ${formatMilliseconds(task.p95)}',
      if (_sort == ProfilerSort.total)
        '${labels.total} ${formatMilliseconds(task.total)}',
      '${labels.failures} ${task.failures}',
      if (slowCount > 0) '${labels.slow} $slowCount',
    ].join(' · ');
    var row = _rows[task.key];
    if (row == null ||
        row.text != text ||
        row.slow != slow ||
        row.open != open ||
        row.tooltip != (open ? labels.hideDetails : labels.showDetails)) {
      row = _TaskRow(
        text: text,
        slow: slow,
        open: open,
        tooltip: open ? labels.hideDetails : labels.showDetails,
        onPressed: () => setState(() => _openTask = open ? null : task.key),
      );
      _rows[task.key] = row;
    }
    // The key keeps the focus on a task when the order changes.
    return Column(
      key: ValueKey(task.key),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        if (open)
          TaskDetails(
            task: task.key,
            entries: _profiler.entries,
            threshold: _profiler.thresholdFor(task.key),
            slowColor: _slowColor,
            labels: labels,
          ),
      ],
    );
  }

  Widget _buildRunning(Map<String, (Duration, int)> tasks) {
    final labels = widget.labels;
    final hidden = tasks.length - _maxRunning;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(labels.running, style: const TextStyle(fontSize: 12)),
          for (final MapEntry(:key, value: (elapsed, count))
              in tasks.entries.take(_maxRunning))
            Text(
                '$key: ${elapsed.inSeconds} s${count > 1 ? ' (x$count)' : ''}'),
          if (hidden > 0) Text('+ $hidden ${labels.more}'),
        ],
      ),
    );
  }

  Widget _buildChoices() {
    final labels = widget.labels;
    final sort = switch (_sort) {
      ProfilerSort.recorded => labels.sortRecorded,
      ProfilerSort.p95 => labels.sortP95,
      ProfilerSort.total => labels.sortTotal,
    };
    final show = _onlyProblems ? labels.showProblems : labels.showAll;
    return Row(children: [
      Expanded(
        child: _PanelButton(
          onPressed: () => setState(() => _sort = ProfilerSort
              .values[(_sort.index + 1) % ProfilerSort.values.length]),
          child: Text('${labels.sort}: $sort', textAlign: TextAlign.center),
        ),
      ),
      Expanded(
        child: _PanelButton(
          onPressed: () => setState(() => _onlyProblems = !_onlyProblems),
          child: Text('${labels.show}: $show', textAlign: TextAlign.center),
        ),
      ),
    ]);
  }

  Widget _buildSearch() => Padding(
        // Keeps the text input alive while tasks around the field change.
        key: const ValueKey(#search),
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
            child: _searchField,
          ),
          if (_search.text.isNotEmpty)
            _PanelButton(
              onPressed: _search.clear,
              tooltip: widget.labels.clearSearch,
              child: const CustomPaint(
                size: Size(10, 10),
                painter: _CrossPainter(),
              ),
            ),
        ]),
      );

  Widget _buildPanel() {
    final labels = widget.labels;
    // A collapsed panel must not cost anything, so skip the statistics.
    final allTasks =
        _expanded ? _sortedStatistics() : const <ProfileStatistics>[];
    final tasks = [
      for (final task in allTasks)
        if (_matchesSearch(task.key) &&
            (!_onlyProblems ||
                task.failures > 0 ||
                _profiler.slowCountFor(task.key) > 0))
          task,
    ];
    final running =
        _expanded ? _longRunning() : const <String, (Duration, int)>{};
    if (_rows.length > tasks.length) {
      final keys = {for (final task in tasks) task.key};
      _rows.removeWhere((key, _) => !keys.contains(key));
    }
    return DefaultTextStyle(
      style: const TextStyle(
        color: _textColor,
        fontSize: 14,
        fontWeight: FontWeight.normal,
        decoration: TextDecoration.none,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelButton(
            onPressed: () => setState(() {
              _expanded = !_expanded;
              _watchRunningTasks();
            }),
            tooltip: _expanded ? labels.collapse : labels.expand,
            child: Row(children: [
              Expanded(child: Text(labels.title)),
              CustomPaint(
                size: const Size(12, 8),
                painter: _ChevronPainter(pointsUp: _expanded),
              ),
            ]),
          ),
          if (_expanded) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                height: 1,
                child: ColoredBox(color: Color(0x62FFFFFF)),
              ),
            ),
            if (!_profiler.enabled)
              Text(labels.recordingDisabled)
            else if (allTasks.isEmpty)
              Text(labels.empty),
            if (running.isNotEmpty) _buildRunning(running),
            if (allTasks.length > 1 || _onlyProblems) _buildChoices(),
            // Keep the field while it is in use, even if tasks disappear.
            if (allTasks.length >= _minTasksForSearch ||
                _search.text.isNotEmpty ||
                _searchFocus.hasFocus)
              _buildSearch(),
            for (final task in tasks) _buildTask(task),
            if (tasks.isEmpty && allTasks.isNotEmpty) Text(labels.noMatches),
            const SizedBox(height: 8),
            Text(
              labels.note,
              style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12),
            ),
            const SizedBox(height: 8),
            if (_exporting)
              _PanelButton(
                onPressed: null,
                filled: true,
                child: Text(labels.exporting, textAlign: TextAlign.center),
              )
            else
              Row(children: [
                Expanded(
                  child: _PanelButton(
                    onPressed: () => _export(
                      _profiler.exportTimelineJson,
                      widget.onExport,
                    ),
                    filled: true,
                    child: Text(labels.exportJson, textAlign: TextAlign.center),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PanelButton(
                    onPressed: () => _export(
                      _profiler.exportCsv,
                      widget.onExportCsv,
                    ),
                    filled: true,
                    child: Text(labels.exportCsv, textAlign: TextAlign.center),
                  ),
                ),
              ]),
            const SizedBox(height: 4),
            _PanelButton(
              onPressed: () {
                _profiler.clear();
                setState(() {
                  _feedback = labels.resetDone;
                  _openTask = null;
                });
              },
              child: Text(labels.reset, textAlign: TextAlign.center),
            ),
            if (_feedback case final feedback?)
              Semantics(liveRegion: true, child: Text(feedback)),
          ],
        ],
      ),
    );
  }
}

/// A task that opens and closes its details.
class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.text,
    required this.slow,
    required this.open,
    required this.tooltip,
    required this.onPressed,
  });

  final String text;
  final bool slow;
  final bool open;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _PanelButton(
        onPressed: onPressed,
        tooltip: tooltip,
        row: true,
        child: Row(children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: slow ? _slowColor : _textColor),
            ),
          ),
          const SizedBox(width: 8),
          CustomPaint(
            size: const Size(9, 6),
            painter: _ChevronPainter(pointsUp: open),
          ),
        ]),
      );
}

/// A button that works without Material, an Overlay or a Navigator above it.
class _PanelButton extends StatefulWidget {
  const _PanelButton({
    required this.onPressed,
    required this.child,
    this.tooltip,
    this.filled = false,
    this.row = false,
  });

  final VoidCallback? onPressed;
  final Widget child;

  /// Describes the action to assistive technology.
  final String? tooltip;
  final bool filled;

  /// Whether this is a full-width list row instead of a round button.
  final bool row;

  @override
  State<_PanelButton> createState() => _PanelButtonState();
}

class _PanelButtonState extends State<_PanelButton> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed;
    final enabled = onPressed != null;
    final base =
        widget.filled ? const Color(0x33FFFFFF) : const Color(0x00FFFFFF);
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        tooltip: widget.tooltip,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor:
              enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onShowFocusHighlight: (value) => setState(() => _focused = value),
          onShowHoverHighlight: (value) => setState(() => _hovered = value),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => widget.onPressed?.call(),
            ),
            // The web maps Enter to this intent instead of ActivateIntent.
            ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
              onInvoke: (_) => widget.onPressed?.call(),
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPressed,
            child: Container(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: widget.row
                  ? const EdgeInsets.symmetric(vertical: 4)
                  : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _hovered ? const Color(0x4DFFFFFF) : base,
                borderRadius:
                    BorderRadius.all(Radius.circular(widget.row ? 6 : 24)),
                border: Border.all(
                  color: _focused ? _textColor : const Color(0x00FFFFFF),
                  width: 2,
                ),
              ),
              child: Align(
                heightFactor: 1,
                child: Opacity(
                  opacity: enabled ? 1 : 0.5,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CrossPainter extends CustomPainter {
  const _CrossPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _textColor
      ..strokeWidth = 2;
    canvas
      ..drawLine(Offset.zero, size.bottomRight(Offset.zero), paint)
      ..drawLine(
          size.topRight(Offset.zero), size.bottomLeft(Offset.zero), paint);
  }

  @override
  bool shouldRepaint(_CrossPainter oldDelegate) => false;
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter({required this.pointsUp});

  final bool pointsUp;

  @override
  void paint(Canvas canvas, Size size) {
    final tip = pointsUp ? 0.0 : size.height;
    final ends = size.height - tip;
    canvas.drawPath(
      Path()
        ..moveTo(0, ends)
        ..lineTo(size.width / 2, tip)
        ..lineTo(size.width, ends),
      Paint()
        ..color = _textColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_ChevronPainter oldDelegate) =>
      oldDelegate.pointsUp != pointsUp;
}
