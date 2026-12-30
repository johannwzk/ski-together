import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('no pattern looks behind, which Safari before 16.4 cannot do', () {
    // The page of the group server runs this package in old browsers, too.
    final sources = [
      for (final path in ['lib', '../../server/web'])
        ...Directory(path)
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => RegExp(r'\.(dart|js|html)$').hasMatch(f.path)),
    ];
    expect(sources, hasLength(greaterThan(20)));
    final lookbehind = RegExp(r'\(\?<[=!]');
    expect([
      for (final file in sources)
        if (lookbehind.hasMatch(file.readAsStringSync())) file.path,
    ], isEmpty);
  });
}
