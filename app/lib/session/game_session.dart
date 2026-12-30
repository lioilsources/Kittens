import 'client_session.dart';
import 'host_session.dart';

/// A running game as the table sees it: local ([PuppetSession]) or between
/// phones (`LanSession`).
abstract interface class GameSession {
  /// Client sessions of the seats this phone may look through.
  Map<String, ClientSession> get clients;

  /// The engine, or null when another phone runs it.
  HostSession? get host;

  String get viewAs;
  bool get autoFollow;
  String? get title;
  String? get description;

  void pause();
  void resume();

  Future<void> dispose();
}
