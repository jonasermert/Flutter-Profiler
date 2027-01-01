import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:ui' show RootIsolateToken;

import 'package:flutter/foundation.dart';

import '../core/profiler.dart';

/// Offers the history of [profiler] to the DevTools extension of this package.
///
/// Costs nothing until DevTools asks for the history, and does nothing in
/// release builds. Background isolates are left out, because they only hold
/// measurements for a short time.
void registerDevToolsService(Profiler profiler) {
  if (kReleaseMode || !(kIsWeb || RootIsolateToken.instance != null)) return;
  final service = DevToolsService(profiler);
  dev.registerExtension(
    'ext.flutter_profiler.history',
    (_, parameters) async => dev.ServiceExtensionResponse.result(
      service.history(parameters['revision']),
    ),
  );
  dev.registerExtension('ext.flutter_profiler.clear', (_, __) async {
    profiler.clear();
    return dev.ServiceExtensionResponse.result('{}');
  });
}

/// Creates the answers for the DevTools extension.
class DevToolsService {
  /// Creates answers about [_profiler].
  DevToolsService(this._profiler);

  final Profiler _profiler;

  /// Distinguishes the revisions of this run from those before a restart.
  final _session = DateTime.now().microsecondsSinceEpoch;
  int? _changes;

  /// The running tasks and, unless [knownRevision] is current, the history.
  String history(String? knownRevision) {
    if (_changes == null) {
      _changes = 0;
      _profiler.changes.listen((_) => _changes = _changes! + 1);
    }
    final revision = '$_session-$_changes';
    final state = jsonEncode({
      'revision': revision,
      'enabled': _profiler.enabled,
      'running': [
        for (final task in _profiler.running)
          {
            'key': task.key,
            'elapsed_us': task.elapsed.inMicroseconds,
            'id': task.id,
            if (task.parentId case final parentId?) 'parent_id': parentId,
            if (task.tags.isNotEmpty) 'tags': task.tags,
          },
      ],
    });
    if (revision == knownRevision) return state;
    // The export is JSON already, so insert it instead of encoding it again.
    return '${state.substring(0, state.length - 1)},'
        '"history":${_profiler.exportTimelineJson()}}';
  }
}
