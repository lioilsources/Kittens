import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:match_matching_lobby/match_matching_lobby.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../session/seat.dart';
import '../state/providers.dart';
import 'clock_sync.dart';
import 'lan_session.dart';
import 'messages.dart';

const lanMaxPlayers = 5;

enum LanStage {
  off,

  /// Choosing a name and whether to host or join.
  menu,
  searching,
  joining,
  hosting,
  joined,
}

enum LanProblem { version, full, inProgress, connectFailed, hostGone }

final class LanGameInfo {
  const LanGameInfo({
    required this.id,
    required this.hostName,
    required this.players,
    required this.problem,
  });

  final String id;
  final String hostName;
  final int players;

  /// Why this phone cannot join it, or null.
  final LanProblem? problem;
}

final class LanState {
  const LanState({
    this.stage = LanStage.off,
    this.games = const [],
    this.players = const [],
    this.problem,
  });

  final LanStage stage;
  final List<LanGameInfo> games;

  /// Names in the lobby, the host first.
  final List<String> players;
  final LanProblem? problem;
}

/// Names come from other phones and go into the mDNS record, which has room
/// for 63 bytes.
String cleanPlayerName(String raw) {
  final out = StringBuffer();
  var bytes = 0;
  for (final c
      in raw.trim().replaceAll(RegExp(r'\s+'), ' ').characters.take(16)) {
    bytes += utf8.encode(c).length;
    if (bytes > 48) break;
    out.write(c);
  }
  return out.toString();
}

final lobbyBackendProvider = Provider<LobbyBackend Function(LogBus log)>(
  (ref) =>
      (log) => LanBackend(
        log: log,
        mdns: BonsoirMdns(log: log),
        timings: LobbyTimings.mobileLan,
      ),
);

/// A phone that goes to sleep takes the whole game with it.
final keepAwakeProvider = Provider<void Function(bool on)>(
  (ref) =>
      (on) => unawaited(WakelockPlus.toggle(enable: on)),
);

final lanProvider = NotifierProvider<LanController, LanState>(
  LanController.new,
);

/// Lobby and game between phones: owns the connection and turns what comes
/// over it into a [LanSession] on the table.
class LanController extends Notifier<LanState> {
  LobbyOrchestrator? _lobby;
  final _subs = <StreamSubscription<Object?>>[];
  final _clock = clock.stopwatch()..start();
  final _hostClock = HostClockEstimate();
  LanSession? _session;
  String? _hostId;
  bool _wasJoined = false;
  Timer? _syncTimer;
  Timer? _lostTimer;
  int _game = 0;
  int _count = 2;
  BotDifficulty _difficulty = BotDifficulty.medium;

  int _nowMs() => _clock.elapsedMilliseconds;

  @override
  LanState build() {
    // Read here: a provider being disposed may not read others.
    final keepAwake = ref.read(keepAwakeProvider);
    final lifecycle = AppLifecycleListener(onShow: _resync);
    ref.onDispose(() {
      lifecycle.dispose();
      if (_lobby != null) keepAwake(false);
      _close();
    });
    return const LanState();
  }

  // -------------------------------------------------------------- the lobby

  void openMenu() => state = const LanState(stage: LanStage.menu);

  void hostGame(String name) => _open(name).startHosting();

  void searchGames(String name) => _open(name).startJoining();

  LobbyOrchestrator _open(String name) {
    _close();
    final log = LogBus();
    final lobby = LobbyOrchestrator(
      backend: ref.read(lobbyBackendProvider)(log),
      identity: Identity.generate(displayName: name),
      log: log,
      timings: LobbyTimings.mobileLan,
      maxMembers: lanMaxPlayers,
      lobbyKey: lanLobbyKey,
      appVersion: lanProtocolVersion,
    );
    _lobby = lobby;
    _subs
      ..add(lobby.states.listen(_onLobby))
      ..add(lobby.appData.listen(_onData));
    ref.read(keepAwakeProvider)(true);
    return lobby;
  }

  void join(String gameId) {
    _hostId = gameId;
    _lobby?.joinLobby(gameId);
  }

  /// Back to the menu, or out of it.
  void leave() {
    final wasOpen = _lobby != null;
    _endSession();
    if (wasOpen) ref.read(keepAwakeProvider)(false);
    _close();
    state = LanState(stage: wasOpen ? LanStage.menu : LanStage.off);
  }

  void _close() {
    final lobby = _lobby;
    _lobby = null;
    _hostId = null;
    _wasJoined = false;
    _syncTimer?.cancel();
    _lostTimer?.cancel();
    _lostTimer = null;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    if (lobby != null) unawaited(lobby.stop().whenComplete(lobby.dispose));
  }

  void _onLobby(LobbyState next) {
    final players = [
      for (final e in next.roster) cleanPlayerName(e.displayName),
    ];
    switch (next) {
      case LobbyHostingState(:final roster):
        state = LanState(stage: LanStage.hosting, players: players);
        final session = _session;
        if (session is LanHostSession) {
          session.membersChanged({for (final e in roster) e.instanceId});
        }
      case LobbyClientState():
        if (!_wasJoined) _onJoined();
        state = LanState(stage: LanStage.joined, players: players);
      case LobbySelecting(:final lobbies):
        _onHostLost();
        final problem = _wasJoined ? LanProblem.hostGone : _joinProblem();
        _wasJoined = false;
        if (_session != null) {
          _comeBack(lobbies);
          return;
        }
        state = LanState(
          stage: LanStage.searching,
          games: [for (final l in lobbies) _info(l)],
          problem: problem ?? state.problem,
        );
      case LobbyConnecting() || LobbyHandshaking():
        state = const LanState(stage: LanStage.joining);
      case LobbyRediscovering():
        _onHostLost();
      case LobbyFailed():
        state = const LanState(
          stage: LanStage.menu,
          problem: LanProblem.connectFailed,
        );
      default:
        break;
    }
  }

  LanProblem? _joinProblem() => switch (_lobby?.lastReject) {
    LobbyOrchestrator.rejectAppVersion ||
    LobbyOrchestrator.rejectProtocol => LanProblem.version,
    LobbyOrchestrator.rejectFull => LanProblem.full,
    LobbyOrchestrator.rejectLocked => LanProblem.inProgress,
    _ => state.stage == LanStage.joining ? LanProblem.connectFailed : null,
  };

  LanGameInfo _info(DiscoveredLobby l) => LanGameInfo(
    id: l.hostInstanceId,
    hostName: cleanPlayerName(l.beacon.hostName),
    players: l.beacon.members,
    problem: l.beacon.appVersion != lanProtocolVersion
        ? LanProblem.version
        // Whoever fell out of this very game may still return.
        : l.beacon.locked && l.hostInstanceId != _hostId
        ? LanProblem.inProgress
        : l.beacon.isFull && !l.beacon.locked
        ? LanProblem.full
        : null,
  );

  // ----------------------------------------------------------- guest: link

  void _onJoined() {
    _wasJoined = true;
    _lostTimer?.cancel();
    _lostTimer = null;
    _resync();
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _toHost(LanSync(_nowMs())),
    );
    _toHost(const LanResync());
  }

  /// Measures the clocks from scratch: a phone's clock stops in its sleep.
  void _resync() {
    if (!_wasJoined) return;
    _hostClock.reset();
    for (var i = 0; i < 3; i++) {
      _toHost(LanSync(_nowMs()));
    }
  }

  void _onHostLost() {
    _syncTimer?.cancel();
    final session = _session;
    if (session is! LanGuestSession || _lostTimer != null) return;
    session.hostLost(hostLostMs);
    _lostTimer = Timer(const Duration(milliseconds: hostLostMs), () {
      _lostTimer = null;
      _endSession();
      state = const LanState(
        stage: LanStage.searching,
        problem: LanProblem.hostGone,
      );
    });
  }

  void _comeBack(List<DiscoveredLobby> lobbies) {
    if (lobbies.any((l) => l.hostInstanceId == _hostId)) {
      _lobby?.joinLobby(_hostId!);
    }
  }

  void _toHost(LanMessage message) => _lobby?.sendAppData(message.toJson());

  void _toGuest(String instanceId, LanMessage message) =>
      _lobby?.sendAppData(message.toJson(), toInstanceId: instanceId);

  void _onData(AppData data) {
    final message = LanMessage.fromJson(data.payload);
    final lobby = _lobby;
    if (message == null || lobby == null) return;
    final session = _session;
    if (lobby.isHosting) {
      final from = data.fromInstanceId;
      switch (message) {
        case LanSync(:final clientMs):
          _toGuest(from, LanSynced(clientMs, _nowMs()));
        case LanResync() when session is! LanHostSession:
          _toGuest(from, const LanBackToLobby());
        default:
          if (session is LanHostSession) session.receive(from, message);
      }
      return;
    }
    switch (message) {
      case LanSynced(:final clientMs, :final hostMs):
        _hostClock.addSample(
          sentMs: clientMs,
          hostMs: hostMs,
          receivedMs: _nowMs(),
        );
        _toHost(LanAck(hostMs));
      case LanBackToLobby():
        _endSession();
      case LanView(:final game)
          when session is! LanGuestSession || session.gameId != game:
        _enter(
          LanGuestSession(
            first: message,
            sendToHost: _toHost,
            nowMs: _nowMs,
            clock: _hostClock,
          ),
        );
      default:
        if (session is LanGuestSession) session.receive(message);
    }
  }

  // --------------------------------------------------------------- the game

  /// Host: deals to everybody in the lobby and fills up to [count] seats
  /// with bots.
  void startGame({
    required int count,
    required BotDifficulty difficulty,
    required String Function(int number) botName,
  }) {
    final lobby = _lobby;
    if (lobby == null || !lobby.isHosting) return;
    _count = count;
    _difficulty = difficulty;
    _botName = botName;
    lobby.lock();
    final roster = lobby.roster;
    final seats = math.max(2, math.max(count, roster.length));
    _enter(
      LanHostSession(
        gameId: ++_game,
        seed: math.Random().nextInt(1000000),
        difficulty: difficulty,
        sendTo: _toGuest,
        nowMs: _nowMs,
        players: [
          for (var i = 0; i < seats; i++)
            if (i < roster.length)
              LanPlayer(
                seat: SeatConfig(
                  id: 'p${i + 1}',
                  name: cleanPlayerName(roster[i].displayName),
                  mode: SeatMode.human,
                ),
                instanceId: roster[i].isHost ? null : roster[i].instanceId,
              )
            else
              LanPlayer(
                seat: SeatConfig(
                  id: 'p${i + 1}',
                  name: botName(i - roster.length + 1),
                  iq: difficulty.iq,
                  reaction: difficulty.reaction,
                ),
              ),
        ],
      ),
    );
  }

  String Function(int number)? _botName;

  bool get canPlayAgain => _session is LanHostSession;

  void playAgain() {
    final botName = _botName;
    if (botName == null) return;
    startGame(count: _count, difficulty: _difficulty, botName: botName);
  }

  /// The host takes everybody back to the lobby; a guest leaves for good.
  void quitGame() {
    final lobby = _lobby;
    if (_session is LanHostSession && lobby != null) {
      for (final e in lobby.roster) {
        if (!e.isHost) _toGuest(e.instanceId, const LanBackToLobby());
      }
      lobby.unlock();
      _endSession();
      return;
    }
    _toHost(const LanLeave());
    leave();
  }

  void _enter(LanSession session) {
    _session = session;
    ref.read(sessionProvider.notifier).enter(session);
  }

  void _endSession() {
    _lostTimer?.cancel();
    _lostTimer = null;
    if (_session == null) return;
    _session = null;
    ref.read(sessionProvider.notifier).enter(null);
  }
}

/// Pause, countdown and waiting of the running game between phones; null in
/// a local game.
final lanStatusProvider = NotifierProvider<LanStatusNotifier, LanStatus?>(
  LanStatusNotifier.new,
);

class LanStatusNotifier extends Notifier<LanStatus?> {
  @override
  LanStatus? build() {
    final session = ref.watch(sessionProvider);
    if (session is! LanSession) return null;
    final sub = session.statuses.listen((s) => state = s);
    ref.onDispose(sub.cancel);
    return session.status;
  }
}
