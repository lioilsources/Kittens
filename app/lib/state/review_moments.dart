import 'package:flutter/foundation.dart';
import 'package:fuse_core/fuse_core.dart';
import 'package:ol1n_liveops/ol1n_liveops.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../session/host_session.dart';
import '../session/seat.dart';

/// The review prompt of ol1n_liveops: one set of rules for every ol1n app
/// (active days, core actions, cooldowns, yearly limit). The app only
/// reports what happened; the package decides whether the system dialog is
/// asked for, and the store decides whether it shows. No own star dialog,
/// no "Do you like the app?" question, no button that asks for it.

/// The player won: a moment to ask for a review. Call it once the success
/// is visible.
void reviewHappyMoment(String moment) =>
    Ol1nLiveOps.review.happyMoment(moment);

/// The numeric App Store id (`apple_id` in StoreMetrics `apps.yaml`).
const String? kAppStoreId = '6841283802';

/// Whether "Rate the app" has a store page to open: iOS needs the id.
bool get canOpenStorePage =>
    !kIsWeb &&
    (kAppStoreId != null || defaultTargetPlatform == TargetPlatform.android);

/// `version` of `pubspec.yaml`; `test/review_prompt_test.dart` keeps them
/// equal.
const kAppVersion = '0.1.0';

/// The review rules' few values in SharedPreferences.
class PrefsLiveOpsStore implements LiveOpsStore {
  PrefsLiveOpsStore(this._prefs);
  final SharedPreferences _prefs;

  @override
  Future<String?> read(String key) async => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);

  @override
  Future<void> remove(String key) => _prefs.remove(key);
}

/// Starts the review prompt rules. Nothing leaves the phone: the app has no
/// statistics, so there is no meter.
Future<void> startReviewPrompt() async {
  if (kIsWeb) return; // no store to rate in
  await Ol1nLiveOps.init(
    LiveOpsConfig(
      app: 'kittens',
      appVersion: kAppVersion,
      appStoreId: kAppStoreId,
      store: PrefsLiveOpsStore(await SharedPreferences.getInstance()),
    ),
  );
}

/// A game just ended ([before] → [after]): a finished game counts, only a win
/// of a human seat may ask for a review. A loss is part of the game, not a
/// negative signal (that would mute the prompt for 14 days). A game of bots
/// alone is nobody's success.
void reviewAfterGame(HostUpdate? before, HostUpdate after) {
  if (before == null || before.state.isOver || !after.state.isOver) return;
  if (!after.seats.values.any((s) => s.mode == SeatMode.human)) return;
  Ol1nLiveOps.coreAction('game_finished');
  final winner = after.seats[after.state.winnerId];
  if (winner?.mode == SeatMode.human) reviewHappyMoment('game_won');
}

/// The same for a game between phones, where only this phone's player counts.
void reviewAfterLanGame(PlayerView? before, PlayerView after) {
  if (before == null || before.isOver || !after.isOver) return;
  Ol1nLiveOps.coreAction('game_finished');
  if (after.winnerId == after.myId) reviewHappyMoment('game_won');
}
