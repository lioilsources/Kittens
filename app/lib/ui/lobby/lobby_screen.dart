import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/l10n.dart';
import '../../lan/lan_controller.dart';
import '../../session/seat.dart';
import '../common/controls.dart';
import '../theme.dart';

const _nameKey = 'player_name';

/// Play between phones, on one Wi-Fi or directly: name, host or join, who is here.
class LobbyScreen extends ConsumerStatefulWidget {
  const LobbyScreen({super.key});

  @override
  ConsumerState<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends ConsumerState<LobbyScreen> {
  final _name = TextEditingController();
  int _count = 2;
  BotDifficulty _difficulty = BotDifficulty.medium;

  @override
  void initState() {
    super.initState();
    unawaited(_loadName());
  }

  Future<void> _loadName() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_nameKey);
    if (mounted && saved != null && _name.text.isEmpty) _name.text = saved;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// The typed name, or a numbered one: the lobby needs to tell people apart.
  String _takeName() {
    final typed = cleanPlayerName(_name.text);
    if (typed.isEmpty) {
      return context.l10n.playerDefaultName(10 + math.Random().nextInt(90));
    }
    unawaited(
      SharedPreferences.getInstance().then((p) => p.setString(_nameKey, typed)),
    );
    return typed;
  }

  @override
  Widget build(BuildContext context) {
    final lan = ref.watch(lanProvider);
    final l = context.l10n;
    final controller = ref.read(lanProvider.notifier);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) => controller.leave(),
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          leading: BackButton(onPressed: controller.leave),
          title: Text(
            l.playWithFriends,
            style: const TextStyle(fontFamily: displayFont),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  if (lan.problem != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        _problemText(l, lan.problem!),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Palette.sulfur,
                        ),
                      ),
                    ),
                  ...switch (lan.stage) {
                    LanStage.off || LanStage.menu => _menu(l, controller),
                    LanStage.searching => _games(l, lan, controller),
                    LanStage.joining => [const _Busy()],
                    LanStage.hosting => _hosting(l, lan, controller),
                    LanStage.joined => _joined(l, lan),
                  },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _menu(AppLocalizations l, LanController controller) => [
    TextField(
      controller: _name,
      maxLength: 16,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(labelText: l.yourName),
    ),
    const SizedBox(height: 12),
    FilledButton(
      onPressed: () => controller.hostGame(_takeName()),
      style: _bigButton,
      child: Text(l.hostGame, style: const TextStyle(fontSize: 18)),
    ),
    const SizedBox(height: 10),
    OutlinedButton(
      onPressed: () => controller.searchGames(_takeName()),
      style: _bigButton,
      child: Text(l.joinGame, style: const TextStyle(fontSize: 18)),
    ),
    const SizedBox(height: 16),
    _Hint(l.lanHint),
  ];

  List<Widget> _games(
    AppLocalizations l,
    LanState lan,
    LanController controller,
  ) => [
    SectionHeading(l.nearbyGames),
    for (final g in lan.games)
      ListTile(
        contentPadding: EdgeInsets.zero,
        enabled: g.problem == null,
        leading: const Icon(Icons.groups),
        title: Text(g.hostName, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          g.problem == null
              ? '${g.players}/$lanMaxPlayers'
              : _problemText(l, g.problem!),
        ),
        trailing: g.problem == null ? const Icon(Icons.login) : null,
        onTap: () => controller.join(g.id),
      ),
    if (lan.games.isEmpty) const _Busy(),
    const SizedBox(height: 16),
    _Hint(l.lanHint),
  ];

  List<Widget> _hosting(
    AppLocalizations l,
    LanState lan,
    LanController controller,
  ) {
    final here = lan.players.length;
    final count = math.max(_count, math.max(2, here));
    return [
      SectionHeading(l.sectionPlayers),
      for (final p in lan.players) _PlayerTile(p),
      if (here < 2) ...[const _Busy(), _Hint(l.waitingForPlayers)],
      const SizedBox(height: 12),
      _Hint(l.botsFillSeats),
      const SizedBox(height: 8),
      SegmentedButton<int>(
        segments: [
          for (var n = 2; n <= lanMaxPlayers; n++)
            ButtonSegment(value: n, label: Text('$n'), enabled: n >= here),
        ],
        selected: {count},
        showSelectedIcon: false,
        onSelectionChanged: (s) => setState(() => _count = s.first),
      ),
      if (count > here) ...[
        SectionHeading(l.botDifficulty),
        SegmentedButton<BotDifficulty>(
          segments: [
            for (final d in BotDifficulty.values)
              ButtonSegment(value: d, label: Text(l.difficultyName(d))),
          ],
          selected: {_difficulty},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _difficulty = s.first),
        ),
      ],
      const SizedBox(height: 20),
      FilledButton(
        onPressed: here < 2
            ? null
            : () => controller.startGame(
                count: count,
                difficulty: _difficulty,
                botName: l.botName,
              ),
        style: _bigButton,
        child: Text(l.play, style: const TextStyle(fontSize: 18)),
      ),
      const SizedBox(height: 16),
      _Hint(l.lanHint),
    ];
  }

  List<Widget> _joined(AppLocalizations l, LanState lan) => [
    SectionHeading(l.sectionPlayers),
    for (final p in lan.players) _PlayerTile(p),
    const _Busy(),
    if (lan.players.isNotEmpty) _Hint(l.waitingForHost(lan.players.first)),
  ];

  static final _bigButton = FilledButton.styleFrom(
    padding: const EdgeInsets.symmetric(vertical: 18),
  );
}

String _problemText(AppLocalizations l, LanProblem problem) =>
    switch (problem) {
      LanProblem.version => l.lanVersionMismatch,
      LanProblem.full => l.lanFull,
      LanProblem.inProgress => l.lanInProgress,
      LanProblem.connectFailed => l.lanConnectFailed,
      LanProblem.hostGone => l.lanHostGone,
    };

class _PlayerTile extends StatelessWidget {
  const _PlayerTile(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    leading: const Icon(Icons.person, color: Palette.sulfur),
    title: Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 17),
    ),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontSize: 14, height: 1.4, color: Palette.muted),
  );
}

class _Busy extends StatelessWidget {
  const _Busy();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 18),
    child: Center(child: CircularProgressIndicator()),
  );
}
