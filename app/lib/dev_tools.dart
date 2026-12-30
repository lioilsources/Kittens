import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Debug panel, puppet mode, scenarios, replays and rule sliders. Players
/// never see them; a release build gets them with --dart-define=DEV_TOOLS=true.
final devToolsProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('DEV_TOOLS', defaultValue: kDebugMode),
);
