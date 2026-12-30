import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fuse/ui/skin.dart';
import 'package:fuse_core/fuse_core.dart';

void main() {
  test('every illustrated skin ships every image it asks for', () {
    for (final skin in Skin.values.where((s) => s.hasArt)) {
      final paths = {
        skin.cardBack,
        skin.table,
        for (final kind in CardKind.values)
          if (kind != CardKind.number) skin.cardArt(Card.special(1, kind)),
        for (final color in CardColor.values)
          skin.cardArt(Card.number(1, color, 1)),
        for (final id in ['p1', 'p2', 'p3', 'p4', 'p5', 'guest'])
          skin.avatar(id),
      };
      for (final path in paths) {
        expect(File(path).existsSync(), isTrue, reason: path);
      }
    }
  });

  test('unknown or missing stored skin falls back to unicorns', () {
    expect(Skin.fromName(null), Skin.unicorns);
    expect(Skin.fromName('kittens'), Skin.unicorns);
    expect(Skin.fromName('dinos'), Skin.dinos);
  });
}
