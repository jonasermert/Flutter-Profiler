import 'package:flutter/widgets.dart';

import '../models/profile_entry.dart';
import 'profiler_labels.dart';

/// The most recent runs shown for a task.
const _maxRuns = 3;

/// The most parts shown for a run, at all levels.
const _maxParts = 10;

const _color = Color(0xD9FFFFFF);

/// Lists the latest runs of [task] with their tags and parts.
class TaskDetails extends StatelessWidget {
  const TaskDetails({
    super.key,
    required this.task,
    required this.entries,
    required this.threshold,
    required this.slowColor,
    required this.labels,
  });

  final String task;

  /// The retained history in completion order.
  final List<ProfileEntry> entries;
  final Duration threshold;
  final Color slowColor;
  final ProfilerLabels labels;

  @override
  Widget build(BuildContext context) {
    final runs = entries.reversed
        .where((entry) => entry.key == task)
        .take(_maxRuns)
        .toList();
    // Parts start after their parent, so older IDs cannot belong to these runs.
    final firstId = runs.fold<int?>(
        null, (id, run) => id == null || run.id < id ? run.id : id);
    final parentIds = {for (final run in runs) run.parentId};
    final names = <int, String>{};
    final parts = <int, List<ProfileEntry>>{};
    for (final entry in entries) {
      if (parentIds.contains(entry.id)) names[entry.id] = entry.key;
      final parentId = entry.parentId;
      if (parentId != null && entry.id > firstId!) {
        (parts[parentId] ??= []).add(entry);
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: _color, fontSize: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(labels.recentRuns),
            for (final run in runs) ..._buildRun(run, names, parts),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildRun(
    ProfileEntry run,
    Map<int, String> names,
    Map<int, List<ProfileEntry>> parts,
  ) {
    // IDs are assigned at the start, so they restore the order of the parts.
    final lines = <(int, ProfileEntry)>[];
    void addParts(ProfileEntry parent, int depth) {
      final children = [...?parts[parent.id]]
        ..sort((a, b) => a.id.compareTo(b.id));
      for (final child in children) {
        lines.add((depth, child));
        addParts(child, depth + 1);
      }
    }

    addParts(run, 1);
    final hidden = lines.length - _maxParts;
    return [
      _line(
        0,
        [
          formatMilliseconds(run.elapsed),
          ..._describe(run),
          if (names[run.parentId] case final parent?)
            '${labels.partOf} $parent',
        ],
        color: run.elapsed > threshold ? slowColor : null,
      ),
      for (final (depth, part) in lines.take(_maxParts))
        _line(depth, [
          '${part.key}: ${formatMilliseconds(part.elapsed)}',
          ..._describe(part),
        ]),
      if (hidden > 0) _line(1, ['+ $hidden ${labels.more}']),
    ];
  }

  List<String> _describe(ProfileEntry entry) => [
        if (entry.failed) labels.failed,
        for (final tag in entry.tags.entries) '${tag.key}: ${tag.value}',
      ];

  Widget _line(int depth, List<String> texts, {Color? color}) => Padding(
        // Deep levels share one indentation to leave room for the text.
        padding: EdgeInsetsDirectional.only(
          start: 12.0 * (depth < 5 ? depth : 5),
          top: depth == 0 ? 6 : 2,
        ),
        child: Text(texts.join(' · '), style: TextStyle(color: color)),
      );
}
