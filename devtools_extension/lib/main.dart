import 'package:devtools_extensions/devtools_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vm_service/vm_service.dart';

import 'src/live_history.dart';
import 'src/profiler_view.dart';

void main() => runApp(const DevToolsExtension(child: _Connection()));

/// Connects the view with the app that DevTools is debugging.
class _Connection extends StatefulWidget {
  const _Connection();

  @override
  State<_Connection> createState() => _ConnectionState();
}

class _ConnectionState extends State<_Connection> {
  final _history = LiveHistory(_call);

  static Future<Map<String, dynamic>> _call(
    String method, [
    Map<String, String> arguments = const {},
  ]) async {
    if (!serviceManager.connectedState.value.connected) {
      throw const ProfilerUnavailable();
    }
    try {
      final response = await serviceManager.callServiceExtensionOnMainIsolate(
        'ext.flutter_profiler.$method',
        args: arguments,
      );
      return response.json ?? const {};
    } on RPCError catch (error) {
      if (error.code == RPCErrorKind.kMethodNotFound.code) {
        throw const ProfilerUnavailable();
      }
      rethrow;
    }
  }

  @override
  void initState() {
    super.initState();
    _history.start();
  }

  @override
  void dispose() {
    _history.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProfilerView(
    history: _history,
    onCopy: (text) => extensionManager.copyToClipboard(
      text,
      successMessage: 'Measurements copied to clipboard.',
    ),
  );
}
