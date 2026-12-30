import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fuse_core/fuse_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';

/// Visual skin of the cards, avatars and table. Rules never change with it.
enum Skin {
  unicorns,
  dinos,

  /// The original icon look, kept as a legacy choice.
  classic;

  String label(AppLocalizations l10n) => switch (this) {
    unicorns => l10n.skinUnicorns,
    dinos => l10n.skinDinos,
    classic => l10n.skinClassic,
  };

  static const fallback = Skin.unicorns;

  static Skin fromName(String? name) =>
      values.firstWhere((s) => s.name == name, orElse: () => fallback);

  bool get hasArt => this != classic;

  String _asset(String id) => 'assets/skins/$name/$id.webp';

  String get cardBack => _asset('card_back');
  String get table => _asset('table');

  String cardArt(Card card) => card.isNumber
      ? _asset('number_${card.color!.name}')
      : _asset('card_${card.kind.name}');

  /// Avatar 1–4, picked from the seat id so a seat keeps its face.
  String avatar(String seatId) {
    final digits = int.tryParse(seatId.replaceAll(RegExp(r'\D'), ''));
    final index = digits == null
        ? seatId.codeUnits.fold(0, (a, b) => a + b) % 4
        : (digits - 1) % 4;
    return _asset('avatar_${index + 1}');
  }
}

const _prefsKey = 'skin';

/// Skin read before runApp; overridden in main.
final initialSkinProvider = Provider<Skin>((ref) => Skin.fallback);

final skinProvider = NotifierProvider<SkinNotifier, Skin>(SkinNotifier.new);

class SkinNotifier extends Notifier<Skin> {
  @override
  Skin build() => ref.watch(initialSkinProvider);

  Future<void> set(Skin skin) async {
    state = skin;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, skin.name);
  }
}

Future<Skin> loadSkin() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return Skin.fromName(prefs.getString(_prefsKey));
  } on Object {
    return Skin.fallback;
  }
}

/// Makes the skin reachable from plain widgets (cards, avatars).
/// Without a scope the classic look is used, so widget tests stay simple.
class SkinScope extends InheritedWidget {
  const SkinScope({super.key, required this.skin, required super.child});

  final Skin skin;

  static Skin of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SkinScope>()?.skin ??
      Skin.classic;

  @override
  bool updateShouldNotify(SkinScope old) => old.skin != skin;
}
