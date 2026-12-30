import 'package:flutter/material.dart' hide Card;
import 'package:flutter_test/flutter_test.dart';
import 'package:fuse/l10n/l10n.dart';
import 'package:fuse/ui/card_face.dart';
import 'package:fuse/ui/skin.dart';
import 'package:fuse_core/fuse_core.dart';

void main() {
  for (final skin in Skin.values) {
    testWidgets('special cards speak the player\'s language: ${skin.name}', (
      tester,
    ) async {
      for (final kind in CardKind.values) {
        if (kind == CardKind.number) continue;
        await tester.pumpWidget(
          SkinScope(
            skin: skin,
            child: MaterialApp(
              locale: const Locale('de'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Center(
                child: CardFace(card: Card.special(1, kind), width: 90),
              ),
            ),
          ),
        );
        await tester.pump();
        final l = lookupAppLocalizations(const Locale('de'));
        expect(find.text(l.kindName(kind)), findsOneWidget, reason: kind.name);
      }
    });
  }
}
