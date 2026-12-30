import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'autostart.dart';
import 'l10n/l10n.dart';
import 'lan/lan_controller.dart';
import 'state/providers.dart';
import 'state/review_moments.dart';
import 'ui/lobby/lobby_screen.dart';
import 'ui/setup/setup_screen.dart';
import 'ui/skin.dart';
import 'ui/table/table_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await startReviewPrompt();
  final skin = await loadSkin();
  runApp(
    ProviderScope(
      overrides: [initialSkinProvider.overrideWithValue(skin)],
      child: const FuseApp(),
    ),
  );
}

class FuseApp extends ConsumerStatefulWidget {
  const FuseApp({super.key});

  @override
  ConsumerState<FuseApp> createState() => _FuseAppState();
}

class _FuseAppState extends ConsumerState<FuseApp> {
  @override
  void initState() {
    super.initState();
    if (autostartValue.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => autostart(ref, autostartValue),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final inGame = ref.watch(sessionProvider.select((s) => s != null));
    final inLobby = ref.watch(
      lanProvider.select((s) => s.stage != LanStage.off),
    );
    return MaterialApp(
      title: 'Doutnák',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) {
        // Number formatting in seconds()/factor() follows the UI locale.
        Intl.defaultLocale = Localizations.localeOf(context).toLanguageTag();
        return SkinScope(skin: ref.watch(skinProvider), child: child!);
      },
      theme: buildTheme(),
      home: inGame
          ? const TableScreen()
          : inLobby
          ? const LobbyScreen()
          : const SetupScreen(),
    );
  }
}
