import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final arbs = {
    for (final f in Directory('lib/l10n').listSync().whereType<File>())
      if (f.path.endsWith('.arb'))
        f.uri.pathSegments.last:
            jsonDecode(f.readAsStringSync()) as Map<String, Object?>,
  };
  Set<String> keys(Map<String, Object?> arb) =>
      arb.keys.where((k) => !k.startsWith('@')).toSet();

  test('every language has every string', () {
    final source = keys(arbs['app_cs.arb']!);
    expect(arbs, hasLength(45));
    for (final MapEntry(key: file, value: arb) in arbs.entries) {
      expect(keys(arb), source, reason: file);
    }
  });

  test('no language uses the names we keep away from', () {
    for (final MapEntry(key: file, value: arb) in arbs.entries) {
      final text = arb.values.whereType<String>().join('\n').toLowerCase();
      expect(text, isNot(contains('kitten')), reason: file);
      expect(text, isNot(contains('nope!')), reason: file);
    }
  });
}
