import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../lan/messages.dart';
import '../theme.dart';

/// Why a game between phones is not running right now.
class LanOverlay extends StatefulWidget {
  const LanOverlay({
    required this.status,
    required this.onResume,
    required this.onQuit,
    super.key,
  });

  final LanStatus status;
  final VoidCallback onResume;
  final VoidCallback onQuit;

  @override
  State<LanOverlay> createState() => _LanOverlayState();
}

class _LanOverlayState extends State<LanOverlay> {
  final _since = Stopwatch()..start();
  late final Timer _tick = Timer.periodic(
    const Duration(milliseconds: 200),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void didUpdateWidget(LanOverlay old) {
    super.didUpdateWidget(old);
    if (!identical(old.status, widget.status)) _since.reset();
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final status = widget.status;
    final left = status.remainingMs - _since.elapsedMilliseconds;
    final secondsLeft = left <= 0 ? 0 : (left / 1000).ceil();
    final text = switch (status.phase) {
      LanPhase.waiting => l.waitingForReturn(status.waitingFor ?? ''),
      LanPhase.hostLost => l.reconnecting,
      _ => null,
    };
    final countdown = status.phase == LanPhase.countdown;
    return ColoredBox(
      // A pause is no free look at the target card.
      color: Palette.tableDeep.withValues(alpha: 0.97),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Doutnák',
                style: TextStyle(
                  fontFamily: displayFont,
                  fontSize: 34,
                  color: Palette.sulfur,
                ),
              ),
              const SizedBox(height: 20),
              if (text != null)
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, height: 1.4),
                ),
              if (status.phase != LanPhase.paused)
                Text(
                  secondsLeft == 0 ? '' : '$secondsLeft',
                  style: const TextStyle(fontFamily: displayFont, fontSize: 72),
                ),
              const SizedBox(height: 12),
              if (status.phase == LanPhase.paused)
                FilledButton(onPressed: widget.onResume, child: Text(l.resume)),
              if (!countdown)
                TextButton(onPressed: widget.onQuit, child: Text(l.leaveGame)),
            ],
          ),
        ),
      ),
    );
  }
}
