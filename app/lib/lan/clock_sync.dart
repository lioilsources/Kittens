import 'dart:math' as math;

/// The best (fastest) round trips of the last few measurements. A slow one
/// says more about Wi-Fi power saving than about the clocks.
final class RttWindow {
  RttWindow([this.size = 8]);

  final int size;
  final _samples = <({int rtt, int offset})>[];

  void add(int rtt, {int offset = 0}) {
    if (rtt < 0) return;
    _samples.add((rtt: rtt, offset: offset));
    if (_samples.length > size) _samples.removeAt(0);
  }

  ({int rtt, int offset})? get best => _samples.isEmpty
      ? null
      : _samples.reduce((a, b) => b.rtt <= a.rtt ? b : a);

  /// The slowest recent round trip: what a message may really need.
  int? get worstRtt =>
      _samples.isEmpty ? null : _samples.map((s) => s.rtt).reduce(math.max);
}

/// Guest side: host clock = own clock + offset.
final class HostClockEstimate {
  var _window = RttWindow();

  bool get isSynced => _window.best != null;

  void reset() => _window = RttWindow();

  void addSample({
    required int sentMs,
    required int hostMs,
    required int receivedMs,
  }) {
    final rtt = receivedMs - sentMs;
    _window.add(rtt, offset: hostMs - (sentMs + rtt ~/ 2));
  }

  int hostNow(int localMs) => localMs + (_window.best?.offset ?? 0);
}

/// How far back the host lets a guest date a throw. A longer claim is either
/// a hiccup or a cheat, and both get the arrival time.
int throwAllowanceMs(int? worstRtt) =>
    worstRtt == null ? 0 : math.min(worstRtt + 20, 250);
