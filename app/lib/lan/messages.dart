import 'package:fuse_core/fuse_core.dart';

import '../session/seat.dart';
import '../transport/transport.dart';

/// Version of everything below plus the JSON of `fuse_core`. Raise it with
/// any change older apps would misread; the lobby refuses other versions.
const lanProtocolVersion = 1;

/// Keeps other games built on the same lobby out of the list.
const lanLobbyKey = 'doutnak';

enum LanPhase {
  running,

  /// The game resumes in [LanStatus.remainingMs].
  countdown,

  /// Somebody paused the game.
  paused,

  /// [LanStatus.waitingFor] lost the connection; a bot takes over in
  /// [LanStatus.remainingMs].
  waiting,

  /// Guest only, never sent: the host is gone and we try to get back.
  hostLost,
}

/// Everything about the table that is not part of the game rules.
final class LanStatus {
  const LanStatus({
    required this.phase,
    this.remainingMs = 0,
    this.waitingFor,
    this.gameMs = 0,
    this.hostMs = 0,
    this.modes = const {},
  });

  final LanPhase phase;
  final int remainingMs;
  final String? waitingFor;

  /// Game time [gameMs] corresponded to host clock [hostMs].
  final int gameMs;
  final int hostMs;
  final Map<String, SeatMode> modes;

  bool get isRunning => phase == LanPhase.running;

  LanStatus copyWith({required LanPhase phase, int remainingMs = 0}) =>
      LanStatus(
        phase: phase,
        remainingMs: remainingMs,
        gameMs: gameMs,
        hostMs: hostMs,
        modes: modes,
      );

  Map<String, Object?> toJson() => {
    'phase': phase.name,
    'remainingMs': remainingMs,
    if (waitingFor != null) 'waitingFor': waitingFor,
    'gameMs': gameMs,
    'hostMs': hostMs,
    'modes': {for (final e in modes.entries) e.key: e.value.name},
  };

  factory LanStatus.fromJson(Map<String, Object?> j) => LanStatus(
    phase: LanPhase.values.byName(j['phase'] as String),
    remainingMs: j['remainingMs'] as int,
    waitingFor: j['waitingFor'] as String?,
    gameMs: j['gameMs'] as int,
    hostMs: j['hostMs'] as int,
    modes: {
      for (final e in (j['modes'] as Map<String, Object?>).entries)
        e.key: SeatMode.values.byName(e.value as String),
    },
  );
}

/// What the two phones say to each other inside the lobby's app messages.
sealed class LanMessage {
  const LanMessage();

  Map<String, Object?> toJson();

  /// Null for anything this version does not understand: the other side is
  /// not trusted to send well-formed data.
  static LanMessage? fromJson(Map<String, Object?> j) {
    try {
      return switch (j['t']) {
        'view' => LanView(
          j['game'] as int,
          HostEnvelope.fromJson(j['m'] as Map<String, Object?>),
        ),
        'status' => LanStatusMessage(
          j['game'] as int,
          LanStatus.fromJson(j['s'] as Map<String, Object?>),
        ),
        'lobby' => const LanBackToLobby(),
        'cmd' => LanCommand(
          j['game'] as int,
          Command.fromJson(j['c'] as Map<String, Object?>),
        ),
        'pause' => const LanPause(),
        'resume' => const LanResume(),
        'leave' => const LanLeave(),
        'resync' => const LanResync(),
        'sync' => LanSync(j['c'] as int),
        'synced' => LanSynced(j['c'] as int, j['h'] as int),
        'ack' => LanAck(j['h'] as int),
        _ => null,
      };
    } on Object {
      return null;
    }
  }
}

final class LanView extends LanMessage {
  const LanView(this.game, this.envelope);

  final int game;
  final HostEnvelope envelope;

  @override
  Map<String, Object?> toJson() => {
    't': 'view',
    'game': game,
    'm': envelope.toJson(),
  };
}

final class LanStatusMessage extends LanMessage {
  const LanStatusMessage(this.game, this.status);

  final int game;
  final LanStatus status;

  @override
  Map<String, Object?> toJson() => {
    't': 'status',
    'game': game,
    's': status.toJson(),
  };
}

/// The host ended the game; everybody is back in the lobby.
final class LanBackToLobby extends LanMessage {
  const LanBackToLobby();

  @override
  Map<String, Object?> toJson() => {'t': 'lobby'};
}

final class LanCommand extends LanMessage {
  const LanCommand(this.game, this.command);

  final int game;
  final Command command;

  @override
  Map<String, Object?> toJson() => {
    't': 'cmd',
    'game': game,
    'c': command.toJson(),
  };
}

final class LanPause extends LanMessage {
  const LanPause();

  @override
  Map<String, Object?> toJson() => {'t': 'pause'};
}

final class LanResume extends LanMessage {
  const LanResume();

  @override
  Map<String, Object?> toJson() => {'t': 'resume'};
}

/// Leaving for good: the bot takes over at once, nobody waits.
final class LanLeave extends LanMessage {
  const LanLeave();

  @override
  Map<String, Object?> toJson() => {'t': 'leave'};
}

/// A guest who just (re)connected asks where the game stands.
final class LanResync extends LanMessage {
  const LanResync();

  @override
  Map<String, Object?> toJson() => {'t': 'resync'};
}

/// Clock sync in three steps, so that both sides measure the round trip:
/// guest → [LanSync], host → [LanSynced], guest → [LanAck].
final class LanSync extends LanMessage {
  const LanSync(this.clientMs);

  final int clientMs;

  @override
  Map<String, Object?> toJson() => {'t': 'sync', 'c': clientMs};
}

final class LanSynced extends LanMessage {
  const LanSynced(this.clientMs, this.hostMs);

  final int clientMs;
  final int hostMs;

  @override
  Map<String, Object?> toJson() => {'t': 'synced', 'c': clientMs, 'h': hostMs};
}

final class LanAck extends LanMessage {
  const LanAck(this.hostMs);

  final int hostMs;

  @override
  Map<String, Object?> toJson() => {'t': 'ack', 'h': hostMs};
}
