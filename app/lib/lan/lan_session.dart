import 'dart:async';

import 'package:fuse_core/fuse_core.dart';

import '../session/client_session.dart';
import '../session/game_session.dart';
import '../session/host_session.dart';
import '../session/seat.dart';
import '../transport/transport.dart';
import 'clock_sync.dart';
import 'messages.dart';

/// Real milliseconds from an arbitrary start; never jumps like wall time.
typedef MonotonicMs = int Function();

/// How long the table waits for a player who lost the connection.
const dropWaitMs = 10000;

/// Notice before the clock starts running again.
const countdownMs = 3000;

/// How long a guest tries to get back to a lost host.
const hostLostMs = 30000;

/// A game between phones, on either side.
sealed class LanSession implements GameSession {
  LanStatus get status;
  Stream<LanStatus> get statuses;

  @override
  bool get autoFollow => false;
  @override
  String? get title => null;
  @override
  String? get description => null;
}

final class LanPlayer {
  const LanPlayer({required this.seat, this.instanceId});

  final SeatConfig seat;

  /// Lobby id of the phone, or null for the host and for bots.
  final String? instanceId;
}

/// The host's phone: runs the engine, plays its own seat through a local
/// channel and serves the guests.
final class LanHostSession extends LanSession {
  LanHostSession({
    required this.gameId,
    required List<LanPlayer> players,
    required int seed,
    required BotDifficulty difficulty,
    required this.sendTo,
    required this.nowMs,
    RulesConfig rules = const RulesConfig(),
  }) : viewAs = players.first.seat.id,
       _difficulty = difficulty,
       _seatOf = {
         for (final p in players)
           if (p.instanceId != null) p.instanceId!: p.seat.id,
       } {
    _transport = _LanHostTransport(this);
    host = HostSession(
      game: RecordedGame(
        GameSetup(
          players: [
            for (final p in players) PlayerSeat(p.seat.id, p.seat.name),
          ],
          seed: seed,
          rules: rules,
        ),
      ),
      seats: [for (final p in players) p.seat],
      transport: _transport,
      botSeed: seed,
      realMicros: () => nowMs() * 1000,
      deadlineGraceMs: _worstAllowance,
    );
    clients = {
      viewAs: ClientSession(_LocalClient(this), nowMs: () => host.clock.nowMs)
        ..start(),
    };
    host.start();
    _refresh();
  }

  final int gameId;

  /// Sends to the phone with that lobby id.
  final void Function(String instanceId, LanMessage message) sendTo;
  final MonotonicMs nowMs;
  final BotDifficulty _difficulty;

  /// Lobby id → seat of every guest, also of those who are away.
  final Map<String, String> _seatOf;
  final _rtt = <String, RttWindow>{};

  /// Seats without a connection → when a bot takes over ([nowMs] time).
  final _away = <String, int>{};
  final _awayTimers = <String, Timer>{};
  final _botSeats = <String>{};

  late final _LanHostTransport _transport;
  final _incoming = StreamController<ClientEnvelope>();
  final _local = StreamController<HostEnvelope>();
  final _statuses = StreamController<LanStatus>.broadcast();

  bool _userPaused = false;
  Timer? _countdown;
  int _countdownEnds = 0;
  bool _disposed = false;

  @override
  late final HostSession host;
  @override
  late final Map<String, ClientSession> clients;
  @override
  final String viewAs;
  @override
  late LanStatus status;
  @override
  Stream<LanStatus> get statuses => _statuses.stream;

  @override
  void pause() {
    if (host.state.isOver) return;
    _userPaused = true;
    _refresh();
  }

  @override
  void resume() {
    _userPaused = false;
    _refresh();
  }

  /// A message from the phone [instanceId].
  void receive(String instanceId, LanMessage message) {
    final seat = _seatOf[instanceId];
    if (seat == null || _disposed) return;
    switch (message) {
      case LanCommand(:final game, :final command):
        // A bot plays for whoever left; a late throw must not interfere.
        if (game != gameId || _botSeats.contains(seat)) return;
        _incoming.add(
          ClientEnvelope(
            seat,
            command,
            maxBackdateMs: throwAllowanceMs(_rtt[instanceId]?.worstRtt),
          ),
        );
      case LanPause():
        pause();
      case LanResume():
        resume();
      case LanLeave():
        _giveToBot(seat);
      case LanResync():
        host.resend(seat);
        sendTo(instanceId, LanStatusMessage(gameId, status));
      case LanAck(:final hostMs):
        _rtt.putIfAbsent(instanceId, RttWindow.new).add(nowMs() - hostMs);
      default:
        break;
    }
  }

  /// The set of connected phones changed.
  void membersChanged(Set<String> connected) {
    if (_disposed) return;
    for (final MapEntry(key: id, value: seat) in _seatOf.entries) {
      final away = _away.containsKey(seat);
      final bot = _botSeats.contains(seat);
      if (!connected.contains(id)) {
        if (away || bot) continue;
        _away[seat] = nowMs() + dropWaitMs;
        _awayTimers[seat] = Timer(
          const Duration(milliseconds: dropWaitMs),
          () => _giveToBot(seat),
        );
      } else if (away || bot) {
        _away.remove(seat);
        _awayTimers.remove(seat)?.cancel();
        if (_botSeats.remove(seat)) _setMode(seat, SeatMode.human);
      }
    }
    _refresh();
  }

  void _giveToBot(String seat) {
    _away.remove(seat);
    _awayTimers.remove(seat)?.cancel();
    if (_disposed) return;
    if (_botSeats.add(seat)) _setMode(seat, SeatMode.bot);
    _refresh();
  }

  void _setMode(String seat, SeatMode mode) => host.setSeat(
    host.seats[seat]!.copyWith(
      mode: mode,
      iq: _difficulty.iq,
      reaction: _difficulty.reaction,
    ),
  );

  int _worstAllowance() {
    var worst = 0;
    for (final MapEntry(key: id, value: seat) in _seatOf.entries) {
      if (_away.containsKey(seat) || _botSeats.contains(seat)) continue;
      final ms = throwAllowanceMs(_rtt[id]?.worstRtt);
      if (ms > worst) worst = ms;
    }
    return worst;
  }

  /// Brings the clock in line with who is here and who paused, and tells
  /// everybody.
  void _refresh() {
    if (_disposed) return;
    final blocked = _userPaused || _away.isNotEmpty;
    if (host.state.isOver) {
      _stopCountdown();
    } else if (blocked) {
      _stopCountdown();
      host.pause();
    } else if (host.isPaused && _countdown == null) {
      _countdownEnds = nowMs() + countdownMs;
      _countdown = Timer(const Duration(milliseconds: countdownMs), () {
        _countdown = null;
        host.resume();
        _refresh();
      });
    }

    final waiting = _away.entries.firstOrNull;
    final (phase, until) = switch (null) {
      _ when _userPaused => (LanPhase.paused, null),
      _ when waiting != null => (LanPhase.waiting, waiting.value),
      _ when _countdown != null => (LanPhase.countdown, _countdownEnds),
      _ => (LanPhase.running, null),
    };
    final now = nowMs();
    status = LanStatus(
      phase: phase,
      remainingMs: until == null || until < now ? 0 : until - now,
      waitingFor: phase == LanPhase.waiting
          ? host.state.player(waiting!.key).name
          : null,
      gameMs: host.clock.nowMs,
      hostMs: now,
      modes: {for (final s in host.seats.values) s.id: s.mode},
    );
    _statuses.add(status);
    for (final id in _seatOf.keys) {
      sendTo(id, LanStatusMessage(gameId, status));
    }
  }

  void _stopCountdown() {
    _countdown?.cancel();
    _countdown = null;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _stopCountdown();
    for (final t in _awayTimers.values) {
      t.cancel();
    }
    final hostDone = host.dispose();
    await Future.wait([for (final c in clients.values) c.dispose()]);
    await hostDone;
    await _transport.close();
    await _statuses.close();
  }
}

final class _LanHostTransport implements HostTransport {
  _LanHostTransport(this._session);

  final LanHostSession _session;

  @override
  Stream<ClientEnvelope> get incoming => _session._incoming.stream;

  @override
  void send(String playerId, HostEnvelope message) {
    if (_session._disposed) return;
    if (playerId == _session.viewAs) {
      _session._local.add(message);
      return;
    }
    for (final MapEntry(key: id, value: seat) in _session._seatOf.entries) {
      if (seat == playerId) {
        _session.sendTo(id, LanView(_session.gameId, message));
      }
    }
  }

  @override
  Future<void> close() async {
    // Not awaited: a controller nobody listens to never reports done.
    unawaited(_session._incoming.close());
    unawaited(_session._local.close());
  }
}

final class _LocalClient implements ClientTransport {
  _LocalClient(this._session);

  final LanHostSession _session;

  @override
  String get playerId => _session.viewAs;

  @override
  Stream<HostEnvelope> get incoming => _session._local.stream;

  @override
  void send(Command command) {
    if (!_session._disposed) {
      _session._incoming.add(ClientEnvelope(playerId, command));
    }
  }

  @override
  Future<void> close() async {}
}

/// A guest's phone: shows what the host sends and passes throws on.
final class LanGuestSession extends LanSession implements ClientTransport {
  LanGuestSession({
    required LanView first,
    required this.sendToHost,
    required this.nowMs,
    required this.clock,
  }) : gameId = first.game,
       viewAs = first.envelope.view.myId,
       // The host always deals itself the first seat.
       hostName = first.envelope.view.seats.first.name {
    clients = {viewAs: ClientSession(this, nowMs: _gameNow)..start()};
    _views.add(first.envelope);
  }

  final int gameId;
  final String hostName;
  final void Function(LanMessage message) sendToHost;
  final MonotonicMs nowMs;

  /// Outlives one game: the lobby starts measuring before the first deal.
  final HostClockEstimate clock;

  final _views = StreamController<HostEnvelope>();
  final _statuses = StreamController<LanStatus>.broadcast();
  bool _disposed = false;

  @override
  LanStatus status = const LanStatus(phase: LanPhase.countdown);
  @override
  Stream<LanStatus> get statuses => _statuses.stream;
  @override
  late final Map<String, ClientSession> clients;
  @override
  HostSession? get host => null;
  @override
  final String viewAs;

  int _gameNow() => status.isRunning
      ? status.gameMs + clock.hostNow(nowMs()) - status.hostMs
      : status.gameMs;

  void receive(LanMessage message) {
    if (_disposed) return;
    switch (message) {
      case LanView(:final game, :final envelope) when game == gameId:
        _views.add(envelope);
      case LanStatusMessage(:final game, :final status) when game == gameId:
        _setStatus(status);
      default:
        break;
    }
  }

  /// The connection broke; the clock freezes where it was.
  void hostLost(int remainingMs) {
    if (status.phase == LanPhase.hostLost) return;
    _setStatus(
      LanStatus(
        phase: LanPhase.hostLost,
        remainingMs: remainingMs,
        gameMs: _gameNow(),
        modes: status.modes,
      ),
    );
  }

  void _setStatus(LanStatus next) {
    status = next;
    if (!_statuses.isClosed) _statuses.add(next);
  }

  @override
  void pause() => sendToHost(const LanPause());

  @override
  void resume() => sendToHost(const LanResume());

  // ------------------------------------------------------- ClientTransport

  @override
  String get playerId => viewAs;

  @override
  Stream<HostEnvelope> get incoming => _views.stream;

  @override
  void send(Command command) => sendToHost(LanCommand(gameId, command));

  @override
  Future<void> close() async {}

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final c in clients.values) {
      await c.dispose();
    }
    unawaited(_views.close());
    await _statuses.close();
  }
}
