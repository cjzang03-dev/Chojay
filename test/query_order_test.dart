import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// postgrest-dart's `.order(column)` sorts newest/largest first unless
/// `ascending: true` is passed, which is easy to miss. Every `.order(...)`
/// in lib/ must say which way it sorts.
void main() {
  test('every .order() call states its direction', () {
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (RegExp(r"\.order\('").hasMatch(line) && !line.contains('ascending:')) {
          offenders.add('${file.path}:${i + 1}: ${line.trim()}');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
