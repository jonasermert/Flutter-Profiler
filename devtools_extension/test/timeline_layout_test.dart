import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_profiler_devtools_extension/src/timeline_layout.dart';
import 'package:flutter_profiler_devtools_extension/src/timeline_view.dart';
import 'package:flutter_test/flutter_test.dart';

ProfileEntry entry(int id, int start, int end, [int? parentId]) => ProfileEntry(
  key: 'T$id',
  elapsed: Duration(microseconds: end - start),
  timestamp: DateTime.fromMicrosecondsSinceEpoch(1000000 + end, isUtc: true),
  failed: false,
  id: id,
  parentId: parentId,
);

Map<int, int> rowsOf(TimelineLayout layout) => {
  for (final bar in layout.bars) bar.entry.id: bar.row,
};

void main() {
  test('should share rows unless tasks overlap', () {
    final layout = TimelineLayout([
      entry(1, 0, 10),
      entry(3, 10, 20),
      entry(2, 5, 15),
    ]);
    expect(rowsOf(layout), {1: 0, 2: 1, 3: 0});
    expect(layout.rows, 2);
    expect(layout.end - layout.start, 20);
  });

  test('should place parts below their task at every level', () {
    final layout = TimelineLayout([
      entry(1, 0, 100),
      entry(2, 10, 90, 1),
      entry(3, 20, 40, 2),
      entry(4, 30, 60, 2), // Overlaps with 3.
      entry(5, 50, 120), // Overlaps with the whole block.
      entry(6, 110, 130),
      entry(7, 1, 5, 99), // Its task is not in the history.
    ]);
    expect(rowsOf(layout), {1: 0, 2: 1, 3: 2, 4: 3, 7: 4, 5: 4, 6: 0});
  });

  test('should reserve room for parts that outlive their task', () {
    final layout = TimelineLayout([
      entry(1, 0, 10),
      entry(2, 5, 50, 1),
      entry(3, 20, 30),
    ]);
    expect(rowsOf(layout), {1: 0, 2: 1, 3: 2});
  });

  test('should never overlap bars or hide parts above their task', () {
    var seed = 7;
    int next(int limit) =>
        (seed = (seed * 1103515245 + 12345) % 2147483648) % limit;
    final layout = TimelineLayout([
      for (var id = 1; id <= 300; id++)
        () {
          final start = next(5000);
          return entry(
            id,
            start,
            start + next(400),
            next(3) == 0 && id > 1 ? 1 + next(id - 1) : null,
          );
        }(),
    ]);
    for (final a in layout.bars) {
      expect(a.row, lessThan(layout.rows));
      if (a.parent case final parent?) expect(a.row, greaterThan(parent.row));
      for (final b in layout.bars) {
        if (identical(a, b) || a.row != b.row) continue;
        expect(a.end <= b.start || b.end <= a.start, isTrue);
      }
    }
  });

  test('should handle an empty history', () {
    expect(TimelineLayout(const []).rows, 0);
  });

  test('should choose readable steps', () {
    expect(axisStep(1), 1);
    expect(axisStep(1.1), 2);
    expect(axisStep(300), 500);
    expect(axisStep(60000), 100000);
    expect(formatTime(2000000, 1000000), '2 s');
    expect(formatTime(1500, 500), '1500 µs');
    expect(formatTime(-0.0, 1000), '0 ms');
  });
}
