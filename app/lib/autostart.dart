import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fuse_core/fuse_core.dart';

import 'lan/lan_controller.dart';
import 'session/puppet_session.dart';
import 'session/scenario.dart';
import 'session/seat.dart';
import 'state/providers.dart';

/// Development shortcut that skips the setup screen and starts playing:
///
///   flutter run --dart-define=FUSE_AUTOSTART=bots        four bots
///   flutter run --dart-define=FUSE_AUTOSTART=02_dve_ne   a bundled scenario
///   flutter run --dart-define=FUSE_AUTOSTART=lan         two phones: the first
///                                                        hosts, the second joins
///
/// Compile-time only: on iOS the Dart VM does not see environment variables
/// passed through `xcrun simctl launch`.
const autostartValue = String.fromEnvironment('FUSE_AUTOSTART');

Future<void> autostart(WidgetRef ref, String value) async {
  if (value == 'lan') return _autostartLan(ref);
  final sessions = ref.read(sessionProvider.notifier);
  if (value == 'bots') {
    sessions.startNew(
      NewGameConfig(
        seed: 7,
        seats: [
          for (var i = 0; i < 4; i++)
            SeatConfig(
              id: 'p${i + 1}',
              name: 'Bot ${i + 1}',
              iq: BotIq.values[i % BotIq.values.length],
              reaction: ReactionPreset.values[i % ReactionPreset.values.length],
            ),
        ],
      ),
      startPaused: false,
    );
    return;
  }
  final source = await rootBundle.loadString('assets/scenarios/$value.json');
  sessions.startScenario(
    Scenario.fromJson(jsonDecode(source) as Map<String, Object?>),
    startPaused: false,
  );
}

Future<void> _autostartLan(WidgetRef ref) async {
  final lan = ref.read(lanProvider.notifier)..searchGames('Guest');
  for (var i = 0; i < 40; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final games = ref.read(lanProvider).games;
    if (games.isNotEmpty) return lan.join(games.first.id);
  }
  lan.hostGame('Host');
  while (ref.read(lanProvider).players.length < 2) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  await Future<void>.delayed(const Duration(seconds: 4));
  lan.startGame(
    count: 3,
    difficulty: BotDifficulty.easy,
    botName: (n) => 'Bot $n',
  );
}
