import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:material_ui/material_ui.dart';

import 'live_history.dart';
import 'timeline_layout.dart';
import 'timeline_view.dart';

String _ms(Duration duration) =>
    '${(duration.inMicroseconds / 1000).toStringAsFixed(3)} ms';

/// The content of the extension: timeline, tasks and details.
class ProfilerView extends StatefulWidget {
  const ProfilerView({super.key, required this.history, required this.onCopy});

  final LiveHistory history;

  /// Copies a JSON export.
  final ValueChanged<String> onCopy;

  @override
  State<ProfilerView> createState() => _ProfilerViewState();
}

class _ProfilerViewState extends State<ProfilerView> {
  final _timeline = GlobalKey<TimelineViewState>();
  final _search = TextEditingController();
  bool _onlyProblems = false;

  /// The ID of the selected measurement.
  int? _selected;

  /// The column that sorts the tasks, or `null` for the recorded order.
  int? _sortColumn;
  bool _ascending = false;

  Profiler? _laidOut;
  TimelineLayout _layout = TimelineLayout(const []);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(ProfileEntry entry, Profiler profiler) =>
      _matchesName(entry.key) &&
      (!_onlyProblems ||
          entry.failed ||
          entry.elapsed > profiler.thresholdFor(entry.key));

  bool _matchesName(String key) =>
      key.toLowerCase().contains(_search.text.trim().toLowerCase());

  @override
  Widget build(BuildContext context) => Material(
    child: ListenableBuilder(
      listenable: Listenable.merge([widget.history, _search]),
      builder: (context, _) {
        final history = widget.history;
        final profiler = history.profiler;
        if (!identical(profiler, _laidOut)) {
          _laidOut = profiler;
          _layout = TimelineLayout(profiler?.entries ?? const []);
        }
        final selected = _layout.bars
            .where((bar) => bar.entry.id == _selected)
            .firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildToolbar(history),
            const Divider(height: 1),
            if (_status(history) case final status?)
              Padding(padding: const EdgeInsets.all(12), child: Text(status)),
            if (history.running.isNotEmpty) _buildRunning(history.running),
            if (profiler != null && _layout.bars.isNotEmpty) ...[
              Expanded(
                flex: 3,
                child: TimelineView(
                  key: _timeline,
                  layout: _layout,
                  profiler: profiler,
                  selected: _selected,
                  highlighted: (entry) => _matches(entry, profiler),
                  onSelected: (entry) => setState(() => _selected = entry?.id),
                ),
              ),
              const _Legend(),
              const Divider(height: 1),
              Expanded(
                flex: 2,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: _buildTasks(profiler)),
                    const VerticalDivider(width: 1),
                    Expanded(
                      flex: 2,
                      child: _Details(
                        bar: selected,
                        profiler: profiler,
                        onSelected: _show,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    ),
  );

  void _show(int id) {
    setState(() => _selected = id);
    _timeline.currentState?.showEntry(id);
  }

  String? _status(LiveHistory history) {
    if (history.error case final error?) {
      return 'The measurements could not be loaded: $error';
    }
    if (!history.available) {
      return history.profiler == null
          ? 'Waiting for an app that uses flutter_profiler in debug or profile '
                'mode. Measurements appear after the app has used '
                'FlutterProfiler or ProfilerOverlay for the first time.'
          : 'The app is not connected. These are the last results.';
    }
    if (!history.recording) return 'Recording is disabled in the app.';
    if (_layout.bars.isEmpty) return 'No completed measurements yet.';
    return null;
  }

  Widget _buildToolbar(LiveHistory history) {
    final hasBars = _layout.bars.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(
            onPressed: history.paused ? history.start : history.pause,
            icon: Icon(history.paused ? Icons.play_arrow : Icons.pause),
            label: Text(history.paused ? 'Resume' : 'Pause'),
          ),
          TextButton.icon(
            onPressed: history.available ? _clear : null,
            icon: const Icon(Icons.block),
            label: const Text('Clear'),
          ),
          TextButton.icon(
            onPressed: hasBars
                ? () => widget.onCopy(history.profiler!.exportTimelineJson())
                : null,
            icon: const Icon(Icons.copy),
            label: const Text('Copy JSON'),
          ),
          IconButton(
            onPressed: hasBars ? () => _timeline.currentState?.zoom(2) : null,
            tooltip: 'Zoom in',
            icon: const Icon(Icons.zoom_in),
          ),
          IconButton(
            onPressed: hasBars ? () => _timeline.currentState?.zoom(0.5) : null,
            tooltip: 'Zoom out',
            icon: const Icon(Icons.zoom_out),
          ),
          TextButton(
            onPressed: hasBars ? () => _timeline.currentState?.showAll() : null,
            child: const Text('Show all'),
          ),
          SizedBox(
            width: 200,
            child: TextField(
              controller: _search,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Filter by name',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          FilterChip(
            label: const Text('Slow or failed'),
            selected: _onlyProblems,
            onSelected: (value) => setState(() => _onlyProblems = value),
          ),
        ],
      ),
    );
  }

  void _clear() {
    setState(() => _selected = null);
    _timeline.currentState?.showAll();
    widget.history.clear();
  }

  Widget _buildRunning(List<RunningTask> running) {
    final names = [
      for (final task in running.take(5))
        '${task.key} (${(task.elapsed.inMilliseconds / 1000).toStringAsFixed(1)} s)',
      if (running.length > 5) '+ ${running.length - 5} more',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Text('Running: ${names.join(', ')}'),
    );
  }

  Widget _buildTasks(Profiler profiler) {
    final tasks = [
      for (final task in profiler.getStatistics().values)
        if (_matchesName(task.key) &&
            (!_onlyProblems ||
                task.failures > 0 ||
                profiler.slowCountFor(task.key) > 0))
          task,
    ];
    final columns = <(String, num Function(ProfileStatistics)?)>[
      ('Task', null),
      ('Count', (task) => task.count),
      ('Average', (task) => task.average.inMicroseconds),
      ('p50', (task) => task.p50.inMicroseconds),
      ('p95', (task) => task.p95.inMicroseconds),
      ('Max', (task) => task.max.inMicroseconds),
      ('Total', (task) => task.total.inMicroseconds),
      ('Slow', (task) => profiler.slowCountFor(task.key)),
      ('Failed', (task) => task.failures),
    ];
    if (_sortColumn case final column?) {
      final value = columns[column].$2;
      tasks.sort((a, b) {
        final order = value == null
            ? a.key.toLowerCase().compareTo(b.key.toLowerCase())
            : value(a).compareTo(value(b));
        return _ascending ? order : -order;
      });
    }
    if (tasks.isEmpty) return const Center(child: Text('No matching tasks.'));
    final colors = ProfileColors.of(context);
    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          showCheckboxColumn: false,
          headingRowHeight: 32,
          dataRowMinHeight: 28,
          dataRowMaxHeight: 28,
          columnSpacing: 20,
          sortColumnIndex: _sortColumn,
          sortAscending: _ascending,
          columns: [
            for (final (name, value) in columns)
              DataColumn(
                label: Text(name),
                numeric: value != null,
                onSort: (column, _) => setState(() {
                  // Names start with A, numbers with the highest value.
                  _ascending = _sortColumn == column
                      ? !_ascending
                      : value == null;
                  _sortColumn = column;
                }),
              ),
          ],
          rows: [
            for (final task in tasks)
              DataRow(
                key: ValueKey(task.key),
                // Shows the latest run on the timeline.
                onSelectChanged: (_) => _show(
                  profiler.entries
                      .lastWhere((entry) => entry.key == task.key)
                      .id,
                ),
                cells: [
                  DataCell(Text(task.key)),
                  DataCell(Text('${task.count}')),
                  for (final duration in [
                    task.average,
                    task.p50,
                    task.p95,
                    task.max,
                    task.total,
                  ])
                    DataCell(Text(_ms(duration))),
                  _count(profiler.slowCountFor(task.key), colors.slow),
                  _count(task.failures, colors.failed),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static DataCell _count(int count, Color color) => DataCell(
    Text('$count', style: count > 0 ? TextStyle(color: color) : null),
  );
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final colors = ProfileColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        spacing: 16,
        children: [
          for (final (name, color) in [
            ('Normal', colors.normal),
            ('Slow', colors.slow),
            ('Failed', colors.failed),
          ])
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 10, height: 10, color: color),
                const SizedBox(width: 6),
                Text(name),
              ],
            ),
          const Text('Scroll to zoom, drag to move.'),
        ],
      ),
    );
  }
}

/// Everything known about the selected measurement.
class _Details extends StatelessWidget {
  const _Details({
    required this.bar,
    required this.profiler,
    required this.onSelected,
  });

  final TimelineBar? bar;
  final Profiler profiler;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final bar = this.bar;
    if (bar == null) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('Select a bar or a task to see its details.'),
      );
    }
    final entry = bar.entry;
    final threshold = profiler.thresholdFor(entry.key);
    Widget link(TimelineBar other, String prefix) => TextButton(
      onPressed: () => onSelected(other.entry.id),
      child: Text('$prefix${other.entry.key}: ${_ms(other.entry.elapsed)}'),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(entry.key, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Duration: ${_ms(entry.elapsed)}'),
            Text(
              entry.elapsed > threshold
                  ? 'Slow, above ${_ms(threshold)}'
                  : 'Within the threshold of ${_ms(threshold)}',
            ),
            if (entry.failed) const Text('Failed'),
            Text('Finished: ${entry.timestamp.toLocal()}'),
            for (final tag in entry.tags.entries)
              Text('${tag.key}: ${tag.value}'),
            if (bar.parent case final parent?) link(parent, 'Part of '),
            if (bar.parts.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Parts'),
              for (final part in bar.parts) link(part, ''),
            ],
          ],
        ),
      ),
    );
  }
}
