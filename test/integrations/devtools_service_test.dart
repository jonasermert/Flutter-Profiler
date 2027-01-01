import 'dart:convert';
import 'dart:io';

import 'package:flutter_profiler/flutter_profiler.dart';
import 'package:flutter_profiler/src/integrations/devtools_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('should send the history only after changes', () async {
    final profiler = Profiler(enabled: true);
    final service = DevToolsService(profiler);
    Map<String, dynamic> ask([String? revision]) =>
        jsonDecode(service.history(revision)) as Map<String, dynamic>;

    final task = profiler.begin('Sync', tags: {'a': '"b"'});
    task.trace('Part', () {});
    final first = ask();
    final revision = first['revision'] as String;
    expect(first['enabled'], isTrue);
    expect(first['running'], [
      {
        'key': 'Sync',
        'elapsed_us': isA<int>(),
        'id': 1,
        'tags': {'a': '"b"'},
      },
    ]);
    final copy = Profiler.fromTimelineJson(jsonEncode(first['history']));
    expect(copy.entries.single.key, 'Part');

    expect(ask(revision), isNot(contains('history')));
    expect(ask(revision)['running'], hasLength(1));
    task.stop();
    await pumpEventQueue();
    final second = ask(revision);
    expect(second['revision'], isNot(revision));
    expect((second['history'] as Map)['raw_timeline'], hasLength(2));
    expect(second['running'], isEmpty);
    // A restarted app must not look unchanged.
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(
      jsonDecode(DevToolsService(profiler).history(revision)),
      contains('history'),
    );
  });

  test('should announce the version of the package', () {
    String versionIn(String path) => RegExp(r'^version: (.+)$', multiLine: true)
        .firstMatch(File(path).readAsStringSync())!
        .group(1)!;
    expect(
        versionIn('extension/devtools/config.yaml'), versionIn('pubspec.yaml'));
  });
}
