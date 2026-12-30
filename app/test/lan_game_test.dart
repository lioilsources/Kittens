import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fuse/lan/clock_sync.dart';
import 'package:fuse/lan/lan_controller.dart';
import 'package:fuse/lan/lan_session.dart';
import 'package:fuse/lan/messages.dart';
import 'package:fuse/session/client_session.dart';
import 'package:fuse/session/seat.dart';
import 'package:fuse/state/providers.dart';
import 'package:fuse_core/fuse_core.dart';
import 'package:match_matching_lobby/match_matching_lobby.dart';

/// Can be cut off from the others, like a phone out of reach.
class _Link extends LoopbackBackend {
  _Link(super.hub, {super.latency});

  String? _peer;
  bool _offline = false;

  void goOffline() {
    _offline = true;
    unawaited(disconnect(_peer!));
  }

  void goOnline() {
    _offline = false;
    unawaited(super.startBrowsing());
  }

  @override
  Future<void> connect(String peerId) {
    _peer = peerId;
    return super.connect(peerId);
  }

  @override
  Future<void> startBrowsing() async {
    if (!_offline) await super.startBrowsing();
  }
}

/// One phone: the app's own providers on top of a pretend network.
final class _Phone {
  _Phone(LobbyBackend Function() backend) {
    container =
        ProviderContainer(
            overrides: [
              lobbyBackendProvider.overrideWithValue(
                (_) => this.backend = backend(),
              ),
              keepAwakeProvider.overrideWithValue((on) => awake = on),
            ],
          )
          ..listen(lanProvider, (_, _) {})
          ..listen(lanStatusProvider, (_, _) {});
  }

  late final ProviderContainer container;
  late LobbyBackend backend;
  bool awake = false;

  LanController get lan => container.read(lanProvider.notifier);
  LanState get state => container.read(lanProvider);
  LanSession? get session => container.read(sessionProvider) as LanSession?;
  LanStatus get status => session!.status;
  ClientSession get client => session!.clients[session!.viewAs]!;
  PlayerView get view => client.latest!.view;
}

final class _Table {
  _Table(this.async, {int guests = 1, int latencyMs = 5}) {
    final hub = LoopbackHub();
    LobbyBackend link() =>
        _Link(hub, latency: Duration(milliseconds: latencyMs));
    host = _Phone(link)..lan.hostGame('Hana');
    wait(100);
    for (var i = 0; i < guests; i++) {
      final guest = _Phone(link)..lan.searchGames('Host $i');
      this.guests.add(guest);
      wait(500);
      guest.lan.join(guest.state.games.single.id);
      wait(1000);
    }
  }

  final FakeAsync async;
  late final _Phone host;
  final guests = <_Phone>[];
  _Phone get guest => guests.first;

  void wait(int ms) => async.elapse(Duration(milliseconds: ms));

  void start({int count = 2}) {
    host.lan.startGame(
      count: count,
      difficulty: BotDifficulty.easy,
      botName: (n) => 'Bot $n',
    );
    wait(200);
  }

  void debug(Command Function(int now) command) {
    final h = host.session!.host!;
    h.debug(command(h.clock.nowMs) as DebugCommand);
    wait(50);
  }

  void close() {
    for (final p in [host, ...guests]) {
      p.lan.leave();
    }
    wait(1000);
    for (final p in [host, ...guests]) {
      p.container.dispose();
    }
    async.flushMicrotasks();
  }
}

void _table(
  String name,
  void Function(_Table t) body, {
  int guests = 1,
  int latencyMs = 5,
}) => test(name, () {
  fakeAsync((async) {
    final t = _Table(async, guests: guests, latencyMs: latencyMs);
    body(t);
    t.close();
  });
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  _table('find, join, count down and play on both phones', (t) {
    expect(t.host.state.players, ['Hana', 'Host 0']);
    expect(t.guest.state.players, ['Hana', 'Host 0']);
    expect(t.guest.state.stage, LanStage.joined);
    expect(t.host.awake && t.guest.awake, isTrue);

    t.start(count: 3);
    expect(t.host.view.myId, 'p1');
    expect(t.guest.view.myId, 'p2');
    expect(t.guest.view.seats.map((s) => s.name), ['Hana', 'Host 0', 'Bot 1']);
    expect(t.guest.status.phase, LanPhase.countdown);
    expect(t.host.session!.host!.clock.nowMs, 0);

    t.wait(countdownMs);
    expect(t.guest.status.phase, LanPhase.running);
    final difference =
        t.guest.client.nowMs() - t.host.session!.host!.clock.nowMs;
    expect(difference.abs(), lessThanOrEqualTo(2));
    t.wait(5000);
    expect(t.guest.client.latest!.version, t.host.client.latest!.version);
  });

  _table('a throw counts from when it was made, not when it arrived', (t) {
    t.start();
    t.wait(countdownMs + 5000); // enough round trips measured
    final host = t.host.session!.host!;
    // Wait until the guest is on turn, then hand over a card that fits.
    for (var i = 0; i < 200 && host.state.turn.playerId != 'p2'; i++) {
      t.wait(50);
    }
    t.debug((now) => DebugSetTarget(code: 'R1', serverTs: now));
    t.debug((now) => DebugGiveCard(playerId: 'p2', code: 'R5', serverTs: now));
    t.wait(100);
    final card = t.guest.view.me.hand.lastWhere((c) => c.code == 'R5');
    final thrownAt = host.clock.nowMs;
    t.guest.client.throwCard(card);
    t.wait(200);
    final thrown = host.game.commands.whereType<PlayCard>().last;
    expect(thrown.playerId, 'p2');
    expect(thrown.serverTs, closeTo(thrownAt, 3));
  }, latencyMs: 40);

  _table('a throw made just in time beats the deadline', (t) {
    t.start();
    t.wait(countdownMs + 100);
    final host = t.host.session!.host!;
    for (var i = 0; i < 400 && host.state.turn.playerId != 'p2'; i++) {
      t.wait(20);
    }
    t.debug((now) => DebugSetTarget(code: 'R1', serverTs: now));
    t.debug((now) => DebugGiveCard(playerId: 'p2', code: 'R5', serverTs: now));
    final deadline = host.state.turn.deadline;
    final timeouts = host.game.events.whereType<TurnTimedOut>().length;
    t.wait(deadline - host.clock.nowMs - 10);
    final card = t.guest.view.me.hand.lastWhere((c) => c.code == 'R5');
    t.guest.client.throwCard(card);
    t.wait(100);
    expect(host.game.events.whereType<CardThrown>().last.playerId, 'p2');
    expect(host.game.events.whereType<TurnTimedOut>().length, timeouts);
  }, latencyMs: 40);

  _table('anybody pauses and resumes for everybody', (t) {
    t.start();
    t.wait(countdownMs + 500);
    t.guest.session!.pause();
    t.wait(50);
    expect(t.host.status.phase, LanPhase.paused);
    final frozen = t.host.session!.host!.clock.nowMs;
    t.wait(20000);
    expect(t.host.session!.host!.clock.nowMs, frozen);
    expect(t.guest.client.nowMs(), closeTo(frozen, 2));
    t.host.session!.resume();
    t.wait(countdownMs + 50);
    expect(t.guest.status.phase, LanPhase.running);
  });

  _table('a dropped player is waited for, replaced and gets the seat back', (
    t,
  ) {
    t.start();
    t.wait(countdownMs + 500);
    final host = t.host.session!.host!;
    final guest = t.guest;
    (guest.backend as _Link).goOffline();
    t.wait(100);
    expect(t.host.status.phase, LanPhase.waiting);
    expect(t.host.status.waitingFor, 'Host 0');
    expect(guest.status.phase, LanPhase.hostLost);
    expect(host.isPaused, isTrue);

    t.wait(dropWaitMs);
    expect(t.host.status.modes['p2'], SeatMode.bot);
    t.wait(countdownMs + 100);
    expect(t.host.status.phase, LanPhase.running);

    (guest.backend as _Link).goOnline();
    t.wait(4000);
    expect(t.host.status.modes['p2'], SeatMode.human);
    expect(guest.status.phase, isNot(LanPhase.hostLost));
    expect(guest.client.latest!.version, t.host.client.latest!.version);
  });

  _table('leaving for good hands the seat to a bot at once', (t) {
    t.start();
    t.wait(countdownMs + 500);
    t.guests[1].container.read(sessionProvider.notifier).quit();
    t.wait(100);
    expect(t.guests[1].session, isNull);
    expect(t.guests[1].awake, isFalse);
    expect(t.host.status.modes['p3'], SeatMode.bot);
    expect(t.host.status.phase, LanPhase.running);
    expect(t.guest.status.modes['p3'], SeatMode.bot);
  }, guests: 2);

  _table('the host is gone: guests try for 30 s and are told', (t) {
    t.start();
    t.wait(countdownMs + 500);
    t.host.lan.leave();
    t.wait(1000);
    expect(t.guest.status.phase, LanPhase.hostLost);
    t.wait(hostLostMs);
    expect(t.guest.session, isNull);
    expect(t.guest.state.problem, LanProblem.hostGone);
  });

  _table('the host ends the game and deals again from the lobby', (t) {
    t.start();
    t.wait(countdownMs + 500);
    t.host.container.read(sessionProvider.notifier).quit();
    t.wait(100);
    expect(t.host.session, isNull);
    expect(t.host.state.stage, LanStage.hosting);
    expect(t.guest.session, isNull);
    expect(t.guest.state.stage, LanStage.joined);
    t.start();
    expect(t.guest.view.myId, 'p2');
    t.host.container.read(sessionProvider.notifier).playAgain();
    t.wait(countdownMs + 200);
    expect(t.guest.status.phase, LanPhase.running);
    expect((t.guest.session! as LanGuestSession).gameId, 3);
  });

  test('strangers cannot enter a running game', () {
    fakeAsync((async) {
      final hub = LoopbackHub();
      LobbyBackend link() => LoopbackBackend(hub);
      final phones = [for (var i = 0; i < 3; i++) _Phone(link)];
      phones[0].lan.hostGame('A');
      async.elapse(const Duration(milliseconds: 100));
      phones[1].lan.searchGames('B');
      async.elapse(const Duration(milliseconds: 100));
      phones[1].lan.join(phones[1].state.games.single.id);
      async.elapse(const Duration(seconds: 1));
      phones[0].lan.startGame(
        count: 2,
        difficulty: BotDifficulty.easy,
        botName: (n) => '$n',
      );
      phones[2].lan.searchGames('C');
      async.elapse(const Duration(milliseconds: 500));
      final game = phones[2].state.games.single;
      expect(game.problem, LanProblem.inProgress);
      phones[2].lan.join(game.id);
      async.elapse(const Duration(seconds: 1));
      expect(phones[2].state.stage, LanStage.searching);
      expect(phones[2].state.problem, LanProblem.inProgress);
      for (final p in phones) {
        p.lan.leave();
      }
      async.elapse(const Duration(seconds: 1));
      for (final p in phones) {
        p.container.dispose();
      }
      async.flushMicrotasks();
    });
  });

  test('messages survive JSON and garbage is ignored', () {
    const status = LanStatus(
      phase: LanPhase.waiting,
      remainingMs: 900,
      waitingFor: 'Eva',
      gameMs: 5,
      hostMs: 7,
      modes: {'p1': SeatMode.human},
    );
    final back =
        LanMessage.fromJson(const LanStatusMessage(3, status).toJson())!
            as LanStatusMessage;
    expect(back.game, 3);
    expect(back.status.toJson(), status.toJson());
    expect(LanMessage.fromJson({'t': 'cmd', 'game': 1, 'c': 'x'}), isNull);
    expect(LanMessage.fromJson({'t': 'status', 's': {}}), isNull);
    expect(LanMessage.fromJson({'t': 'new'}), isNull);
  });

  test('names fit into the discovery record', () {
    expect(cleanPlayerName('  Olin \n B  '), 'Olin B');
    expect(cleanPlayerName('👨‍👩‍👧‍👦' * 16).length, lessThanOrEqualTo(48));
    expect(cleanPlayerName('x' * 40), hasLength(16));
  });

  test('the fastest round trip wins and an allowance is limited', () {
    final clock = HostClockEstimate()
      ..addSample(sentMs: 0, hostMs: 1300, receivedMs: 400)
      ..addSample(sentMs: 1000, hostMs: 2010, receivedMs: 1020);
    expect(clock.hostNow(5000), 6000);
    expect(throwAllowanceMs(null), 0);
    expect(throwAllowanceMs(30), 50);
    expect(throwAllowanceMs(5000), 250);
  });
}
