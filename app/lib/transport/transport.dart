import 'package:fuse_core/fuse_core.dart';

/// Client → host: a command from seat [playerId].
final class ClientEnvelope {
  const ClientEnvelope(this.playerId, this.command, {this.maxBackdateMs = 0});

  final String playerId;
  final Command command;

  /// How long the command may have been on its way: the host accepts its
  /// `clientTs` that far back, otherwise the arrival time counts.
  final int maxBackdateMs;
}

/// Host → one client: what that seat may see now and the events since the
/// previous message.
final class HostEnvelope {
  const HostEnvelope({
    required this.view,
    required this.events,
    required this.version,
  });

  final PlayerView view;
  final List<GameEvent> events;
  final int version;

  Map<String, Object?> toJson() => {
    'view': view.toJson(),
    'events': [for (final e in events) e.toJson()],
    'version': version,
  };

  factory HostEnvelope.fromJson(Map<String, Object?> j) => HostEnvelope(
    view: PlayerView.fromJson(j['view'] as Map<String, Object?>),
    events: [
      for (final e in j['events'] as List<Object?>)
        GameEvent.fromJson(e as Map<String, Object?>),
    ],
    version: (j['version'] as num).toInt(),
  );
}

/// Host side of the link. Loopback now, the local network in phase 3.
abstract interface class HostTransport {
  Stream<ClientEnvelope> get incoming;

  void send(String playerId, HostEnvelope message);

  Future<void> close();
}

abstract interface class ClientTransport {
  String get playerId;

  Stream<HostEnvelope> get incoming;

  void send(Command command);

  Future<void> close();
}
