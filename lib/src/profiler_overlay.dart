import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'profiler_logic.dart';

const _panelColor = Color(0xF2222222);
const _textColor = Color(0xFFFFFFFF);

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
    this.enabled = !kReleaseMode,
    this.onExport,
  });

  /// The application content beneath the panel.
  final Widget child;

  /// Whether the panel is visible, independently of profiler recording.
  final bool enabled;

  /// Receives JSON instead of copying it to the system clipboard when supplied.
  final ValueChanged<String>? onExport;

  @override
  State<ProfilerOverlay> createState() => _ProfilerOverlayState();
}

class _ProfilerOverlayState extends State<ProfilerOverlay> {
  bool _expanded = true;
  bool _exporting = false;
  String? _feedback;

  Future<void> _export() async {
    setState(() {
      _exporting = true;
      _feedback = null;
    });
    try {
      final json = FlutterProfiler.exportTimelineJson();
      if (widget.onExport case final callback?) {
        callback(json);
      } else {
        await Clipboard.setData(ClipboardData(text: json));
      }
      if (mounted) {
        setState(() => _feedback = widget.onExport == null
            ? 'JSON in Zwischenablage kopiert.'
            : 'JSON exportiert.');
      }
    } catch (error, stackTrace) {
      if (mounted) {
        setState(() => _feedback = 'Export fehlgeschlagen. Erneut versuchen.');
      }
      FlutterError.reportError(FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'flutter_profiler',
        context: ErrorDescription('while exporting profiler history'),
      ));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned.fill(
          child: SafeArea(
            minimum: const EdgeInsets.all(8),
            child: LayoutBuilder(builder: (context, constraints) {
              return Align(
                alignment: Alignment.topRight,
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
                        child: StreamBuilder<void>(
                          stream: FlutterProfiler.changes,
                          builder: (context, snapshot) => _buildPanel(),
                        ),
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

  Widget _buildPanel() {
    final report = FlutterProfiler.getReport();
    final statistics = FlutterProfiler.getStatistics();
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
            onPressed: () => setState(() => _expanded = !_expanded),
            tooltip: _expanded ? 'Profiler einklappen' : 'Profiler ausklappen',
            child: Row(children: [
              const Expanded(child: Text('Profiler')),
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
            if (!FlutterProfiler.enabled)
              const Text('Messungen sind deaktiviert.')
            else if (report.isEmpty)
              const Text('Noch keine abgeschlossenen Messungen.'),
            for (final entry in report.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  '${entry.key}: ${entry.value}'
                  ' · p95 ${(statistics[entry.key]!.p95.inMicroseconds / 1000).toStringAsFixed(3)}ms'
                  ' · Fehler ${statistics[entry.key]!.failures}'
                  '${FlutterProfiler.isSlow(entry.key) ? ' · Langsam' : ''}',
                  style: TextStyle(
                    color: FlutterProfiler.isSlow(entry.key)
                        ? const Color(0xFFFFAB40)
                        : _textColor,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            const Text(
              'Aufgabendauer, keine FPS-Messung. '
              'Durchschnitte gelten für die gespeicherte Historie.',
              style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 12),
            ),
            const SizedBox(height: 8),
            _PanelButton(
              onPressed: _exporting ? null : _export,
              filled: true,
              child: Text(
                _exporting ? 'Export läuft …' : 'JSON exportieren',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 4),
            _PanelButton(
              onPressed: () {
                FlutterProfiler.clear();
                setState(() => _feedback = 'Messungen zurückgesetzt.');
              },
              child: const Text('Zurücksetzen', textAlign: TextAlign.center),
            ),
            if (_feedback case final feedback?)
              Semantics(liveRegion: true, child: Text(feedback)),
          ],
        ],
      ),
    );
  }
}

/// A button that works without Material, an Overlay or a Navigator above it.
class _PanelButton extends StatefulWidget {
  const _PanelButton({
    required this.onPressed,
    required this.child,
    this.tooltip,
    this.filled = false,
  });

  final VoidCallback? onPressed;
  final Widget child;

  /// Describes the action to assistive technology.
  final String? tooltip;
  final bool filled;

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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _hovered ? const Color(0x4DFFFFFF) : base,
                borderRadius: const BorderRadius.all(Radius.circular(24)),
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
