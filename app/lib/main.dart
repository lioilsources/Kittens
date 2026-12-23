import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'autostart.dart';
import 'state/providers.dart';
import 'state/review_moments.dart';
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
        (_) => autostart(ref.read(sessionProvider.notifier), autostartValue),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final inGame = ref.watch(sessionProvider.select((s) => s != null));
    return MaterialApp(
      title: 'Doutnák',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      builder: (context, child) =>
          SkinScope(skin: ref.watch(skinProvider), child: child!),
      home: inGame ? const TableScreen() : const SetupScreen(),
    );
  }
}
