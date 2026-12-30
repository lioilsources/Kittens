import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fuse/dev_tools.dart';
import 'package:fuse/lan/lan_controller.dart';
import 'package:fuse/lan/lan_session.dart';
import 'package:fuse/main.dart';
import 'package:fuse/session/seat.dart';
import 'package:fuse/state/providers.dart';
import 'package:fuse/ui/table/lan_overlay.dart';
import 'package:match_matching_lobby/match_matching_lobby.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The screen of one phone; the other one runs without a screen.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ProviderContainer phone(LoopbackHub hub) => ProviderContainer(
    overrides: [
      devToolsProvider.overrideWithValue(false),
      lobbyBackendProvider.overrideWithValue((_) => LoopbackBackend(hub)),
      keepAwakeProvider.overrideWithValue((_) {}),
    ],
  )..listen(lanProvider, (_, _) {});

  Future<void> show(
    WidgetTester tester,
    ProviderContainer container,
    Locale locale,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 640) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = [locale];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const FuseApp()),
    );
    await tester.pump();
  }

  Future<void> close(
    WidgetTester tester,
    List<ProviderContainer> phones,
  ) async {
    for (final p in phones) {
      p.read(lanProvider.notifier).leave();
    }
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox());
    for (final p in phones) {
      p.dispose();
    }
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(
      find.text(text),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text(text));
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('host: name, lobby, start, end back in the lobby', (
    tester,
  ) async {
    final hub = LoopbackHub();
    final (me, other) = (phone(hub), phone(hub));
    await show(tester, me, const Locale('cs'));
    await tapText(tester, 'Hrát s přáteli');
    await tester.enterText(find.byType(TextField), 'Olin');
    await tapText(tester, 'Založit hru');
    expect(find.text('Olin'), findsOneWidget);
    expect(find.text('Čekáme na další hráče'), findsOneWidget);

    other.read(lanProvider.notifier).searchGames('Eva');
    await tester.pump(const Duration(milliseconds: 100));
    final game = other.read(lanProvider).games.single;
    expect(game.hostName, 'Olin');
    other.read(lanProvider.notifier).join(game.id);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Eva'), findsOneWidget);

    await tapText(tester, 'Hrát');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(LanOverlay), findsOneWidget);
    await tester.pump(const Duration(milliseconds: countdownMs));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(LanOverlay), findsNothing);
    expect(find.text('Eva'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('Pokračovat'), findsOneWidget);
    await tester.tap(find.text('Odejít ze hry'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('Eva'), findsOneWidget);
    expect(other.read(sessionProvider), isNull);
    await close(tester, [me, other]);
  });

  testWidgets('guest: list, join, table, on a small screen in Tamil', (
    tester,
  ) async {
    final hub = LoopbackHub();
    final (me, other) = (phone(hub), phone(hub));
    other.read(lanProvider.notifier).hostGame('Eva');
    await show(tester, me, const Locale('ta'));
    await tapText(tester, 'நண்பர்களுடன் விளையாடுங்கள்');
    await tapText(tester, 'ஆட்டத்தில் சேர்');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Eva'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('ஆட்டத்தைத் தொடங்குபவர்: Eva'), findsOneWidget);
    other
        .read(lanProvider.notifier)
        .startGame(
          count: 5,
          difficulty: BotDifficulty.easy,
          botName: (n) => 'Bot $n',
        );
    await tester.pump(const Duration(milliseconds: countdownMs + 200));
    await tester.pump(const Duration(milliseconds: 100));
    expect(me.read(sessionProvider), isA<LanGuestSession>());
    expect(find.text('Bot 3'), findsOneWidget);
    await close(tester, [me, other]);
  });
}
