import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/map/map_style.dart';
import 'package:skitogether/ui/theme/map_colors.dart';

/// One layer or colour per line, so that changes can be read.
String _theme({required bool dark}) {
  final style = jsonDecode(buildMapStyle(dark: dark)) as Map<String, Object?>;
  final layers = style.remove('layers')! as List<Object?>;
  final pistes = {
    for (final d in Difficulty.values)
      d.name: () {
        final colors = pisteColors(d, dark: dark);
        return [colors.color, colors.casing, colors.ink];
      }(),
  };
  return '{"pistes":${jsonEncode(pistes)},\n"style":{${jsonEncode(style).replaceAll(RegExp(r'^\{|\}$'), '')},\n'
      '"layers":[\n${layers.map(jsonEncode).join(',\n')}]}}';
}

/// The page for following in the browser shows the same map as the app. It reads the
/// style from this file, which is written with:
///
///     UPDATE_WEB_STYLE=1 flutter test test/ui/web_style_test.dart
void main() {
  test('the web page has the map style of the app', () {
    final file = File('../server/web/map_style.json');
    final wanted = '{"light":${_theme(dark: false)},\n"dark":${_theme(dark: true)}}\n';
    if (Platform.environment.containsKey('UPDATE_WEB_STYLE')) file.writeAsStringSync(wanted);
    expect(
      file.existsSync() && file.readAsStringSync() == wanted,
      isTrue,
      reason:
          'The map style changed. Run: '
          'UPDATE_WEB_STYLE=1 flutter test test/ui/web_style_test.dart',
    );
  });
}
