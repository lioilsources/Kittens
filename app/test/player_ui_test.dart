import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fuse/dev_tools.dart';
import 'package:fuse/l10n/l10n.dart';
import 'package:fuse/main.dart';
import 'package:fuse/state/providers.dart';
import 'package:fuse/ui/setup/setup_screen.dart';
import 'package:fuse/ui/table/puppet_bar.dart';
import 'package:fuse_core/fuse_core.dart';

Future<ProviderContainer> _open(
  WidgetTester tester, {
  Locale locale = const Locale('cs'),
  Size size = const Size(393, 852),
}) async {
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.localesTestValue = [locale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  final container = ProviderContainer(
    overrides: [devToolsProvider.overrideWithValue(false)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const FuseApp()),
  );
  await tester.pump();
  return container;
}

void main() {
  testWidgets('a player sees no developer tools', (tester) async {
    final container = await _open(tester);
    for (final text in ['Pravidla', 'Scénáře', 'Načíst replay ze schránky']) {
      expect(find.text(text, skipOffstage: false), findsNothing);
    }

    await tester.tap(find.text('Těžká'));
    await tester.pump();
    await tester.tap(find.text('Hrát'));
    await tester.pump();
    await tester.pump();
    final host = container.read(sessionProvider)!.host!;
    expect(
      host.latest.seats.values
          .where((s) => s.id != 'p1')
          .every((s) => s.iq == BotIq.smart),
      isTrue,
    );
    expect(find.byType(PuppetBar), findsNothing);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).endDrawer, isNull);

    container.read(sessionProvider.notifier).quit();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('pause stops the clock and leaving the app pauses too', (
    tester,
  ) async {
    final container = await _open(tester);
    await tester.tap(find.text('Hrát'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Začít'));
    await tester.pump();
    final host = container.read(sessionProvider)!.host!;
    expect(host.latest.paused, isFalse);

    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    expect(host.latest.paused, isTrue);
    await tester.tap(find.text('Pokračovat'));
    await tester.pump();
    expect(host.latest.paused, isFalse);

    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(host.latest.paused, isTrue);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();

    await tester.tap(find.text('Ukončit hru'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(SetupScreen), findsOneWidget);
  });

  testWidgets('the start screen fits a small phone in every language', (
    tester,
  ) async {
    for (final locale in AppLocalizations.supportedLocales) {
      await _open(tester, locale: locale, size: const Size(360, 640));
      expect(tester.takeException(), isNull, reason: '$locale');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
