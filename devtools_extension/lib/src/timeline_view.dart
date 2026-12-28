import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:material_ui/material_ui.dart';

import 'timeline_layout.dart';

const _rowHeight = 22.0;
const _axisHeight = 24.0;

/// The colors of measurements, chosen for the brightness of DevTools.
class ProfileColors {
  ProfileColors.of(BuildContext context)
    : this._(Theme.of(context).brightness == Brightness.dark);

  const ProfileColors._(bool dark)
    : normal = dark ? const Color(0xFF7ADFB8) : const Color(0xFF1B7F5C),
      slow = dark ? const Color(0xFFF6C64A) : const Color(0xFF9A6200),
      failed = dark ? const Color(0xFFFF9B8A) : const Color(0xFFB3261E),
      onBar = dark ? const Color(0xFF111315) : const Color(0xFFFFFFFF);

  final Color normal;
  final Color slow;
  final Color failed;

  /// The text on a bar.
  final Color onBar;

  Color forEntry(ProfileEntry entry, Profiler profiler) => entry.failed
      ? failed
      : entry.elapsed > profiler.thresholdFor(entry.key)
      ? slow
      : normal;
}

/// Shows measurements as bars over time, with parts below their task.
///
/// Scroll to zoom at the pointer, and drag to move.
class TimelineView extends StatefulWidget {
  const TimelineView({
    super.key,
    required this.layout,
    required this.profiler,
    required this.selected,
    required this.highlighted,
    required this.onSelected,
  });

  final TimelineLayout layout;
  final Profiler profiler;

  /// The ID of the selected measurement.
  final int? selected;

  /// Whether a measurement matches the filters; others are dimmed.
  final bool Function(ProfileEntry entry) highlighted;
  final ValueChanged<ProfileEntry?> onSelected;

  @override
  State<TimelineView> createState() => TimelineViewState();
}

class TimelineViewState extends State<TimelineView> {
  final _vertical = ScrollController();

  /// The visible time in microseconds since the epoch, or `null` to show all.
  (double, double)? _range;
  double _width = 1;

  (double, double) get _fullRange {
    final layout = widget.layout;
    // Leave some room, and never divide by zero.
    final margin = math.max(50.0, (layout.end - layout.start) * 0.02);
    return (layout.start - margin, layout.end + margin);
  }

  (double, double) get _visible => _range ?? _fullRange;

  @override
  void dispose() {
    _vertical.dispose();
    super.dispose();
  }

  /// Shows the whole history and follows new measurements.
  void showAll() => setState(() => _range = null);

  /// Zooms by [factor] around [focus], a horizontal position.
  void zoom(double factor, [double? focus]) {
    final (start, end) = _visible;
    final (fullStart, fullEnd) = _fullRange;
    final share = (focus ?? _width / 2) / _width;
    final length = ((end - start) / factor).clamp(10.0, double.infinity);
    if (length >= fullEnd - fullStart) return showAll();
    final time = start + (end - start) * share;
    _show(time - length * share, length);
  }

  /// Zooms to the measurement with [id].
  void showEntry(int id) {
    final bar = widget.layout.bars
        .where((bar) => bar.entry.id == id)
        .firstOrNull;
    if (bar == null) return;
    final length = math.max(50.0, (bar.end - bar.start) * 1.4);
    _show((bar.start + bar.end - length) / 2, length);
    if (_vertical.hasClients) {
      _vertical.jumpTo(
        ((bar.row - 2) * _rowHeight).clamp(
          0,
          _vertical.position.maxScrollExtent,
        ),
      );
    }
  }

  void _show(double start, double length) {
    final (fullStart, fullEnd) = _fullRange;
    final first = start
        .clamp(
          math.min(fullStart, fullEnd - length),
          math.max(fullStart, fullEnd - length),
        )
        .toDouble();
    setState(() => _range = (first, first + length));
  }

  void _drag(DragUpdateDetails details) {
    final range = _range;
    if (range != null) {
      final length = range.$2 - range.$1;
      _show(range.$1 - details.delta.dx / _width * length, length);
    }
    if (_vertical.hasClients) {
      _vertical.jumpTo(
        (_vertical.offset - details.delta.dy).clamp(
          0,
          _vertical.position.maxScrollExtent,
        ),
      );
    }
  }

  void _select(Offset position) {
    final (start, end) = _visible;
    final scale = _width / (end - start);
    final row = position.dy ~/ _rowHeight;
    TimelineBar? closest;
    var distance = 4.0; // Very short bars need some tolerance.
    for (final bar in widget.layout.bars) {
      if (bar.row != row) continue;
      final left = (bar.start - start) * scale;
      final right = (bar.end - start) * scale;
      final gap = math.max(left - position.dx, position.dx - right);
      if (gap <= distance) {
        closest = bar;
        distance = math.max(gap, 0);
      }
    }
    widget.onSelected(closest?.entry);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _width = math.max(1, constraints.maxWidth);
      final theme = Theme.of(context);
      final textStyle = theme.textTheme.bodySmall ?? const TextStyle();
      final painter = _TimelinePainter(
        layout: widget.layout,
        profiler: widget.profiler,
        range: _visible,
        selected: widget.selected,
        highlighted: widget.highlighted,
        colors: ProfileColors.of(context),
        textStyle: textStyle,
        outline: theme.colorScheme.onSurface,
      );
      return Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent) return;
          GestureBinding.instance.pointerSignalResolver.register(event, (_) {
            zoom(math.exp(-event.scrollDelta.dy / 300), event.localPosition.dx);
          });
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CustomPaint(
              size: const Size.fromHeight(_axisHeight),
              painter: _AxisPainter(
                range: _visible,
                origin: widget.layout.start,
                textStyle: textStyle,
                color: theme.dividerColor,
              ),
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: _drag,
                child: SingleChildScrollView(
                  controller: _vertical,
                  physics: const NeverScrollableScrollPhysics(),
                  child: GestureDetector(
                    onTapUp: (details) => _select(details.localPosition),
                    child: CustomPaint(
                      size: Size(
                        _width,
                        math.max(
                          widget.layout.rows * _rowHeight,
                          constraints.maxHeight - _axisHeight,
                        ),
                      ),
                      painter: painter,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter({
    required this.layout,
    required this.profiler,
    required this.range,
    required this.selected,
    required this.highlighted,
    required this.colors,
    required this.textStyle,
    required this.outline,
  });

  final TimelineLayout layout;
  final Profiler profiler;
  final (double, double) range;
  final int? selected;
  final bool Function(ProfileEntry entry) highlighted;
  final ProfileColors colors;
  final TextStyle textStyle;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final (start, end) = range;
    final scale = size.width / (end - start);
    for (final bar in layout.bars) {
      if (bar.end < start || bar.start > end) continue;
      final left = math.max(-4.0, (bar.start - start) * scale);
      final right = math.min(size.width + 4, (bar.end - start) * scale);
      final rect = RRect.fromLTRBR(
        left,
        bar.row * _rowHeight + 2,
        math.max(right, left + 2),
        (bar.row + 1) * _rowHeight - 2,
        const Radius.circular(3),
      );
      final visible = highlighted(bar.entry);
      final color = colors.forEntry(bar.entry, profiler);
      canvas.drawRRect(
        rect,
        Paint()..color = visible ? color : color.withValues(alpha: 0.2),
      );
      if (bar.entry.id == selected) {
        canvas.drawRRect(
          rect.inflate(1),
          Paint()
            ..color = outline
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      if (visible && rect.width > 36) {
        final text = TextPainter(
          text: TextSpan(
            text: bar.entry.key,
            style: textStyle.copyWith(color: colors.onBar),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: rect.width - 10);
        text.paint(
          canvas,
          Offset(
            math.max(rect.left, 0) + 5,
            rect.top + (rect.height - text.height) / 2,
          ),
        );
        text.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter oldDelegate) => true;
}

class _AxisPainter extends CustomPainter {
  _AxisPainter({
    required this.range,
    required this.origin,
    required this.textStyle,
    required this.color,
  });

  final (double, double) range;

  /// The time shown as zero.
  final int origin;
  final TextStyle textStyle;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final (start, end) = range;
    final step = axisStep((end - start) / math.max(1, size.width / 110));
    final paint = Paint()..color = color;
    for (
      var tick = ((start - origin) / step).ceil() * step;
      tick <= end - origin;
      tick += step
    ) {
      final x = (tick + origin - start) / (end - start) * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      final text = TextPainter(
        text: TextSpan(text: formatTime(tick, step), style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(x + 4, 4));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_AxisPainter oldDelegate) =>
      range != oldDelegate.range ||
      origin != oldDelegate.origin ||
      textStyle != oldDelegate.textStyle ||
      color != oldDelegate.color;
}

/// The next larger step of 1, 2 or 5 times a power of ten.
double axisStep(double minimum) {
  final power = math
      .pow(10, (math.log(minimum) / math.ln10).floor())
      .toDouble();
  for (final factor in const [1, 2, 5]) {
    if (power * factor >= minimum) return power * factor;
  }
  return power * 10;
}

/// Formats [microseconds] with as many decimals as [step] needs.
String formatTime(double microseconds, double step) {
  final (unit, name) = step >= 1e6
      ? (1e6, 's')
      : step >= 1e3
      ? (1e3, 'ms')
      : (1.0, 'µs');
  final text = (microseconds / unit).toStringAsFixed(0);
  return '${text == '-0' ? '0' : text} $name';
}
