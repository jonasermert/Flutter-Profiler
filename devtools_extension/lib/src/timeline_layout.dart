import 'dart:math' as math;

import 'package:flutter_profiler/flutter_profiler.dart';

/// A measurement placed on the timeline.
class TimelineBar {
  TimelineBar(this.entry, this.parent)
    : end = entry.timestamp.microsecondsSinceEpoch,
      start =
          entry.timestamp.microsecondsSinceEpoch - entry.elapsed.inMicroseconds;

  final ProfileEntry entry;
  final TimelineBar? parent;

  /// Microseconds since the epoch.
  final int start;
  final int end;

  /// The parts of this task in the order in which they started.
  final parts = <TimelineBar>[];

  /// The row, counted from the top.
  int row = 0;
}

/// Places measurements in rows, so that no two bars of a row overlap.
///
/// Parts are always below the task they belong to.
class TimelineLayout {
  TimelineLayout(Iterable<ProfileEntry> entries) {
    // IDs are assigned at the start, so parents come before their parts.
    final sorted = entries.toList()..sort((a, b) => a.id.compareTo(b.id));
    final byId = <int, TimelineBar>{};
    final roots = <TimelineBar>[];
    for (final entry in sorted) {
      final parent = byId[entry.parentId];
      final bar = TimelineBar(entry, parent);
      if (entry.id > 0) byId[entry.id] = bar;
      (parent?.parts ?? roots).add(bar);
      bars.add(bar);
    }
    rows = _place(roots);
    if (bars.isNotEmpty) {
      start = bars.map((bar) => bar.start).reduce(math.min);
      end = bars.map((bar) => bar.end).reduce(math.max);
    }
  }

  final bars = <TimelineBar>[];
  late final int rows;
  int start = 0;
  int end = 0;

  /// Places [siblings] from row 0 on and returns the number of rows.
  static int _place(List<TimelineBar> siblings) {
    siblings.sort((a, b) => a.start.compareTo(b.start));
    // The time from which each row is free again.
    final freeFrom = <int>[];
    for (final bar in siblings) {
      final height = 1 + _place(bar.parts);
      for (final part in bar.parts) {
        _moveDown(part, 1);
      }
      final (start, end) = _rangeOf(bar);
      var row = 0;
      while (freeFrom.skip(row).take(height).any((free) => free > start)) {
        row++;
      }
      while (freeFrom.length < row + height) {
        freeFrom.add(0);
      }
      freeFrom.fillRange(row, row + height, end);
      _moveDown(bar, row);
    }
    return freeFrom.length;
  }

  /// The time covered by [bar] and its parts, which can outlive it.
  static (int, int) _rangeOf(TimelineBar bar) {
    var (start, end) = (bar.start, bar.end);
    for (final part in bar.parts) {
      final (partStart, partEnd) = _rangeOf(part);
      start = math.min(start, partStart);
      end = math.max(end, partEnd);
    }
    return (start, end);
  }

  static void _moveDown(TimelineBar bar, int rows) {
    bar.row += rows;
    for (final part in bar.parts) {
      _moveDown(part, rows);
    }
  }
}
