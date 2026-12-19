import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ol1n_liveops/ol1n_liveops.dart';
import 'package:fuse/session/host_session.dart';
import 'package:fuse/session/seat.dart';
import 'package:fuse/state/review_moments.dart';
import 'package:fuse_core/fuse_core.dart';

class _Platform implements ReviewPlatform {
  int asked = 0;
  int storePage = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<void> requestReview() async => asked++;

  @override
  Future<void> openStoreListing({String? appStoreId}) async => storePage++;
}

/// The app reports its success; ol1n_liveops decides (its rules are tested
/// there). Here: a won game after enough use asks once, a lost one does not ask.
void main() {
  final start = DateTime(2026, 12, 19, 10);
  late DateTime now;
  late _Platform platform;
  late List<String> metered;

  setUp(() async {
    Ol1nLiveOps.resetForTest();
    now = start;
    platform = _Platform();
    metered = [];
    final today = liveOpsDay(start);
    await Ol1nLiveOps.init(
      LiveOpsConfig(
        app: 'test',
        appVersion: '1.0.0',
        store: MemoryLiveOpsStore({
          LiveOpsReview.kInstallDay: '${today - 10}',
          LiveOpsReview.kActiveDays: '5',
          LiveOpsReview.kLastActiveDay: '${today - 1}',
          LiveOpsReview.kCoreActions: '4',
          LiveOpsReview.kVersion: '1.0.0',
          LiveOpsReview.kVersionDays: '3',
        }),
        meter: (event, _) => metered.add(event),
      ),
      clock: () => now,
      platform: platform,
      reviewDelay: Duration.zero,
      observeLifecycle: false,
    );
    now = start.add(const Duration(minutes: 2));
  });

  tearDown(Ol1nLiveOps.resetForTest);

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  const human = SeatConfig(id: 'p1', name: 'Ty', mode: SeatMode.human);
  const bot = SeatConfig(id: 'p2', name: 'Bot');

  /// A two-seat game, over and won by [winner] when given.
  HostUpdate update({String? winner, SeatConfig first = human}) {
    final start = RecordedGame(
      const GameSetup(
        players: [PlayerSeat('p1', 'Ty'), PlayerSeat('p2', 'Bot')],
        seed: 4,
      ),
    ).state;
    return HostUpdate(
      state: winner == null
          ? start
          : GameState.fromJson({
              ...start.toJson(),
              'phase': GamePhase.over.name,
              'winnerId': winner,
            }),
      events: const [],
      version: 1,
      paused: false,
      speed: 1,
      seats: {'p1': first, 'p2': bot},
    );
  }

  test('a won game asks the store for the review dialog, once', () async {
    reviewAfterGame(update(), update(winner: 'p1'));
    reviewAfterGame(update(winner: 'p1'), update(winner: 'p1'));
    await settle();
    expect(platform.asked, 1);
    expect(metered, ['core_action', 'review_requested']);
  });

  test('a lost game counts, does not ask and does not mute a later win', () async {
    reviewAfterGame(update(), update(winner: 'p2'));
    await settle();
    expect(platform.asked, 0);
    expect(metered, ['core_action']);

    reviewAfterGame(update(), update(winner: 'p1'));
    await settle();
    expect(platform.asked, 1);
  });

  test('bots playing alone are nobody\'s success', () async {
    reviewAfterGame(update(first: bot), update(winner: 'p1', first: bot));
    await settle();
    expect(metered, isEmpty);
  });

  test('kAppVersion matches pubspec.yaml', () {
    final version = RegExp(r'^version: ([\d.]+)', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync())!
        .group(1);
    expect(kAppVersion, version);
  });
}
