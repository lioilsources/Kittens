import 'dart:convert';

import 'package:fuse_core/fuse_core.dart';
import 'package:test/test.dart';

/// Whole bot games pushed through the wire format, the way another phone
/// receives them.
void main() {
  Object? overTheWire(Object? json) => jsonDecode(jsonEncode(json));

  void play(
    int seed,
    void Function(GameState state, List<GameEvent> events) onStep,
  ) {
    Simulation(
      setup: GameSetup(
        players: [for (var i = 1; i <= 4; i++) PlayerSeat('p$i', 'P$i')],
        seed: seed,
      ),
      bots: {
        for (var i = 1; i <= 4; i++)
          'p$i': BasicBot(
            seed: seed + i,
            profile: BotProfile(
              iq: BotIq.values[i % BotIq.values.length],
              reaction: const UniformReaction(300, 1500),
            ),
          ),
      },
      onStep: (state, _, events) => onStep(state, events),
    ).run();
  }

  test('views and events survive JSON unchanged', () {
    final seen = <String>{};
    for (var seed = 1; seed <= 20; seed++) {
      play(seed, (state, events) {
        for (final e in events) {
          seen.add(e.type);
          final back = GameEvent.fromJson(
            overTheWire(e.toJson())! as Map<String, Object?>,
          );
          expect(back.runtimeType, e.runtimeType);
          expect(jsonEncode(back.toJson()), jsonEncode(e.toJson()));
        }
        final view = PlayerView.of(state, 'p2');
        final back = PlayerView.fromJson(
          overTheWire(view.toJson())! as Map<String, Object?>,
        );
        expect(jsonEncode(back.toJson()), jsonEncode(view.toJson()));
      });
    }
    expect(
      seen,
      containsAll([
        'cardThrown',
        'cardsDrawn',
        'bombSurfaced',
        'bombExploded',
        'lifeLossPending',
        'lifeLost',
        'turnStolen',
        'actionNoped',
        'gameOver',
      ]),
    );
  });

  test('a phone never receives what its player must not know', () {
    for (var seed = 1; seed <= 20; seed++) {
      play(seed, (state, events) {
        final view = PlayerView.of(state, 'p1');
        expect(view.lastAction?.drawnCardIds ?? const <int>[], isEmpty);
        for (final e in eventsFor(events, 'p1')) {
          expect(e, isNot(isA<BombReinserted>()));
          expect(e, isNot(isA<DebugApplied>()));
          if (e is CardsDrawn) expect(e.playerId, 'p1');
        }
      });
    }
  });

  test('a rejection goes only to the player who caused it', () {
    const rejected = CommandRejected(
      5,
      command: GhostNope(playerId: 'p2', serverTs: 5),
      reason: 'notGhost',
    );
    expect(eventsFor(const [rejected], 'p2'), [rejected]);
    expect(eventsFor(const [rejected], 'p1'), isEmpty);
  });

  test('an unknown event is an error, not silence', () {
    expect(
      () => GameEvent.fromJson({'type': 'future', 'ts': 1}),
      throwsFormatException,
    );
  });
}
