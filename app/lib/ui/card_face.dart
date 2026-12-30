import 'dart:math' as math;

import 'package:flutter/material.dart' hide Card;
import 'package:fuse_core/fuse_core.dart';

import '../l10n/l10n.dart';
import 'skin.dart';
import 'theme.dart';

const cardAspect = 1.42;

/// A printed card. Number cards carry a colour mark (circle, triangle,
/// square, star) so colour is readable without relying on hue alone.
class CardFace extends StatelessWidget {
  const CardFace({
    super.key,
    required this.card,
    this.width = 72,
    this.faceDown = false,
    this.lifted = false,
  });

  final Card card;
  final double width;
  final bool faceDown;
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    final height = width * cardAspect;
    final skin = SkinScope.of(context);
    final radius = BorderRadius.circular(width * 0.09);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: faceDown ? Palette.tableDeep : Palette.stock,
        borderRadius: radius,
        border: Border.all(
          color: faceDown
              ? Palette.sulfur.withValues(alpha: 0.5)
              : Palette.stockEdge,
          width: faceDown ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: lifted ? 0.55 : 0.35),
            blurRadius: lifted ? 14 : 5,
            offset: Offset(0, lifted ? 8 : 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: skin.hasArt
            ? _ArtFace(card: card, width: width, skin: skin, faceDown: faceDown)
            : faceDown
            ? _Back(width: width)
            : card.isNumber
            ? _NumberFace(card: card, width: width)
            : _SpecialFace(card: card, width: width),
      ),
    );
  }
}

/// Illustrated face: the art fills the card, the app prints names and numbers.
class _ArtFace extends StatelessWidget {
  const _ArtFace({
    required this.card,
    required this.width,
    required this.skin,
    required this.faceDown,
  });

  final Card card;
  final double width;
  final Skin skin;
  final bool faceDown;

  @override
  Widget build(BuildContext context) {
    final art = Image.asset(
      faceDown ? skin.cardBack : skin.cardArt(card),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: (width * 3).round(),
      errorBuilder: (_, _, _) => const ColoredBox(color: Palette.stock),
    );
    if (faceDown) return art;
    final chip = BoxDecoration(
      color: Colors.white.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(width * 0.08),
    );
    if (card.isNumber) {
      final color = card.color!;
      Widget corner() => Container(
        padding: EdgeInsets.symmetric(
          horizontal: width * 0.05,
          vertical: width * 0.04,
        ),
        decoration: chip,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${card.number}',
              style: TextStyle(
                fontFamily: displayFont,
                fontSize: width * 0.24,
                height: 1,
                color: color.ink,
              ),
            ),
            SizedBox(height: width * 0.03),
            ColorMark(color: color, size: width * 0.13),
          ],
        ),
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          art,
          Positioned(left: width * 0.05, top: width * 0.05, child: corner()),
          Positioned(
            right: width * 0.05,
            bottom: width * 0.05,
            child: RotatedBox(quarterTurns: 2, child: corner()),
          ),
        ],
      );
    }
    final kind = card.kind;
    return Stack(
      fit: StackFit.expand,
      children: [
        art,
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Container(height: width * 0.1, color: kind.stripe),
        ),
        Positioned(
          left: width * 0.05,
          right: width * 0.05,
          bottom: width * 0.06,
          child: Container(
            padding: EdgeInsets.symmetric(vertical: width * 0.03),
            decoration: chip,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                context.l10n.kindName(kind),
                style: TextStyle(
                  fontFamily: displayFont,
                  fontSize: width * 0.17,
                  color: Palette.ink,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NumberFace extends StatelessWidget {
  const _NumberFace({required this.card, required this.width});

  final Card card;
  final double width;

  @override
  Widget build(BuildContext context) {
    final color = card.color!;
    final corner = TextStyle(
      fontFamily: displayFont,
      fontSize: width * 0.2,
      height: 1,
      color: color.ink,
    );
    return Stack(
      children: [
        Positioned(
          left: width * 0.08,
          top: width * 0.07,
          child: Column(
            children: [
              Text('${card.number}', style: corner),
              SizedBox(height: width * 0.03),
              ColorMark(color: color, size: width * 0.13),
            ],
          ),
        ),
        Center(
          child: Text(
            '${card.number}',
            style: TextStyle(
              fontFamily: displayFont,
              fontSize: width * 0.56,
              height: 1,
              color: color.ink,
            ),
          ),
        ),
        Positioned(
          right: width * 0.08,
          bottom: width * 0.08,
          child: ColorMark(color: color, size: width * 0.2),
        ),
      ],
    );
  }
}

class _SpecialFace extends StatelessWidget {
  const _SpecialFace({required this.card, required this.width});

  final Card card;
  final double width;

  @override
  Widget build(BuildContext context) {
    final kind = card.kind;
    return Column(
      children: [
        Container(height: width * 0.14, color: kind.stripe),
        Expanded(
          child: Icon(kind.icon, size: width * 0.42, color: Palette.ink),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, width * 0.12),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              context.l10n.kindName(kind),
              style: TextStyle(
                fontFamily: displayFont,
                fontSize: width * 0.19,
                color: Palette.ink,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Back extends StatelessWidget {
  const _Back({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      '?',
      style: TextStyle(
        fontFamily: displayFont,
        fontSize: width * 0.5,
        color: Palette.sulfur.withValues(alpha: 0.8),
      ),
    ),
  );
}

/// Shape per colour, drawn (not a glyph) so it renders identically everywhere.
class ColorMark extends StatelessWidget {
  const ColorMark({super.key, required this.color, required this.size});

  final CardColor color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _MarkPainter(color));
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color);

  final CardColor color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.ink;
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    switch (color) {
      case CardColor.red:
        canvas.drawCircle(c, s / 2, paint);
      case CardColor.green:
        canvas.drawPath(
          Path()
            ..moveTo(s / 2, 0)
            ..lineTo(s, s * 0.92)
            ..lineTo(0, s * 0.92)
            ..close(),
          paint,
        );
      case CardColor.blue:
        canvas.drawRect(
          Rect.fromLTWH(s * 0.06, s * 0.06, s * 0.88, s * 0.88),
          paint,
        );
      case CardColor.yellow:
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final r = i.isEven ? s / 2 : s / 4.6;
          final a = -math.pi / 2 + i * math.pi / 5;
          final p = c + Offset(math.cos(a), math.sin(a)) * r;
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path..close(), paint);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}
