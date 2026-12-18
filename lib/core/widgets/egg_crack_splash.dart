import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../i18n.dart';
import '../theme.dart';

/// Loading screen: an egg wobbles, a crack runs across its shell, the top
/// top of the shell lifts like a hat with an antenna on it, and EggBuddy's
/// face screen peeks out of the gap and then smiles: the egg is EggBuddy. "EggBuddy is hatching…" shows the
/// whole time. Calls [onDone] once the animation has finished.
class EggCrackSplash extends StatefulWidget {
  const EggCrackSplash({super.key, this.onDone});

  final VoidCallback? onDone;

  /// Full animation length (shortened when the phone asks for less motion).
  static const duration = Duration(milliseconds: 3200);

  @override
  State<EggCrackSplash> createState() => _EggCrackSplashState();
}

class _EggCrackSplashState extends State<EggCrackSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: EggCrackSplash.duration)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onDone?.call();
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_c.isAnimating && _c.value == 0) {
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        _c.duration = const Duration(milliseconds: 500);
        _c.value = 0.6; // skip the wobble and crack, just open the egg
      }
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            // Dots count up 1-2-3 while the egg is hatching.
            final dots = '.' * (1 + (t * 9).floor() % 3);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 220,
                  height: 260,
                  child: CustomPaint(
                    painter: EggCrackPainter(progress: t, dark: dark),
                  ),
                ),
                const SizedBox(height: 18),
                Semantics(
                  label: tr('EggBuddy is hatching'),
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          tr('EggBuddy is hatching'),
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        // Fixed width so the text doesn't jump as dots change.
                        SizedBox(
                          width: 34,
                          child: Text(
                            dots,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Fraction of [t] between [a] and [b], clamped to 0..1.
double _seg(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);

/// Draws one frame of the egg-cracking animation. [progress] runs 0..1:
/// 0.00–0.30 wobble, 0.25–0.48 crack grows, 0.48–0.74 the top shell lifts
/// and the face screen appears in the gap, and from 0.84 the eyes smile.
class EggCrackPainter extends CustomPainter {
  EggCrackPainter({required this.progress, required this.dark});

  final double progress;
  final bool dark;

  static const _shell = Color(0xFFFFF6E6);
  static const _shellShade = Color(0xFFEBD9BC);

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress;
    final w = size.width * 0.62;
    final h = size.height * 0.62;
    final center = Offset(size.width / 2, size.height * 0.63);
    final eggRect = Rect.fromCenter(center: center, width: w, height: h);

    final crack = _seg(t, 0.25, 0.48);
    final split = Curves.easeOutCubic.transform(_seg(t, 0.48, 0.72));
    final pop = Curves.easeOutBack.transform(_seg(t, 0.48, 0.74));
    final smiling = t >= 0.84;

    // Ground shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, eggRect.bottom + 10),
        width: w * 0.9,
        height: 14,
      ),
      Paint()
        ..color = Colors.black
            .withValues(alpha: dark ? 0.5 : 0.08),
    );

    // Wobble: quick side-to-side rocking that fades out as the crack starts.
    final wobbleEnv = 1 - _seg(t, 0.20, 0.32);
    final wobble =
        math.sin(t * math.pi * 14) * 0.10 * wobbleEnv * _seg(t, 0, 0.06);
    canvas.save();
    final pivot = Offset(center.dx, eggRect.bottom);
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(wobble);
    canvas.translate(-pivot.dx, -pivot.dy);

    final egg = _eggPath(eggRect);
    final crackPts = _crackPoints(eggRect);

    final crackY = eggRect.top + h * 0.45;
    // How far the top shell is lifted; it keeps bobbing a little afterwards.
    final lift = h * 0.17 * pop + math.sin(t * math.pi * 10) * 2.0 * split;

    final bottomClip = Path()
      ..addPolygon([
        ...crackPts,
        Offset(eggRect.right + 20, eggRect.bottom + 20),
        Offset(eggRect.left - 20, eggRect.bottom + 20),
      ], true);
    final topClip = Path()
      ..addPolygon([
        ...crackPts,
        Offset(eggRect.right + 20, eggRect.top - 20),
        Offset(eggRect.left - 20, eggRect.top - 20),
      ], true);

    if (split == 0) {
      _drawShell(canvas, egg, eggRect);
    } else {
      // EggBuddy's face screen, behind both shell pieces, seen in the gap.
      final screen = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          center.dx - w * 0.40,
          crackY - lift - h * 0.04,
          center.dx + w * 0.40,
          crackY + h * 0.12,
        ),
        Radius.circular(w * 0.08),
      );
      canvas.drawRRect(
        screen,
        // A little lighter on the black theme so it stands out.
        Paint()..color = Color(dark ? 0xFF3A3946 : 0xFF2B2A33),
      );

      // Eyes in the middle of the gap: dots first, then happy arcs.
      const eyeColor = Color(0xFF7CF5E4);
      final eyeY = crackY - lift * 0.5 + h * 0.01;
      final eyeR = w * 0.04;
      final eyeAlpha = _seg(pop, 0.5, 0.9);
      final eyeFill = Paint()..color = eyeColor.withValues(alpha: eyeAlpha);
      final eyeStroke = Paint()
        ..color = eyeColor.withValues(alpha: eyeAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.034
        ..strokeCap = StrokeCap.round;
      for (final x in [center.dx - w * 0.19, center.dx + w * 0.19]) {
        if (smiling) {
          canvas.drawArc(
            Rect.fromCenter(
                center: Offset(x, eyeY + eyeR * 0.6),
                width: eyeR * 2.6,
                height: eyeR * 2.4),
            math.pi,
            math.pi,
            false,
            eyeStroke,
          );
        } else {
          canvas.drawCircle(Offset(x, eyeY), eyeR, eyeFill);
        }
      }

      // Bottom shell stays put.
      canvas.save();
      canvas.clipPath(bottomClip);
      _drawShell(canvas, egg, eggRect);
      canvas.restore();

      // Top shell lifts like a hat, with the antenna growing on top.
      canvas.save();
      canvas.translate(0, -lift);
      final grow = _seg(pop, 0.3, 1.0);
      if (grow > 0) {
        final base = Offset(center.dx, eggRect.top);
        final tip = Offset(center.dx, eggRect.top - h * 0.11 * grow);
        canvas.drawLine(
          base,
          tip,
          Paint()
            ..color = EggColors.yolkDeep
            ..strokeWidth = w * 0.025
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(
            tip, w * 0.045 * grow, Paint()..color = EggColors.coral);
      }
      canvas.clipPath(topClip);
      _drawShell(canvas, egg, eggRect);
      canvas.restore();

      // A few shell chips pop off as it opens.
      final chip = Paint()..color = _shellShade.withValues(alpha: 1 - split);
      for (var i = 0; i < 6; i++) {
        final a = -math.pi / 2 + (i - 2.5) * 0.45;
        final d = w * (0.45 + 0.4 * split);
        final p = Offset(
          center.dx + math.cos(a) * d,
          crackY + math.sin(a) * d * 0.4 + h * 0.5 * split * split,
        );
        final sz = 4.0 + (i % 3) * 2;
        canvas.save();
        canvas.translate(p.dx, p.dy);
        canvas.rotate(split * 4 + i);
        canvas.drawPath(
          Path()
            ..moveTo(0, -sz)
            ..lineTo(sz, sz)
            ..lineTo(-sz, sz * 0.6)
            ..close(),
          chip,
        );
        canvas.restore();
      }
    }

    // The crack line grows from left to right before the shell splits.
    if (crack > 0 && split == 0) {
      final crackPath = Path()..addPolygon(crackPts, false);
      final metric = crackPath.computeMetrics().first;
      canvas.save();
      canvas.clipPath(egg);
      canvas.drawPath(
        metric.extractPath(0, metric.length * crack),
        Paint()
          ..color = const Color(0xFF8A6A3A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
    }

    canvas.restore(); // wobble
  }

  void _drawShell(Canvas canvas, Path egg, Rect r) {
    canvas.drawPath(
      egg,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.0,
          colors: const [Colors.white, _shell, _shellShade],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(r),
    );
    // A few soft speckles.
    final speck = Paint()..color = const Color(0xFFD9C3A0);
    for (final (dx, dy, rad) in const [
      (0.30, 0.62, 3.0),
      (0.62, 0.70, 2.4),
      (0.45, 0.82, 2.0),
      (0.70, 0.40, 2.2),
    ]) {
      canvas.drawCircle(
          Offset(r.left + r.width * dx, r.top + r.height * dy), rad, speck);
    }
    canvas.drawPath(
      egg,
      Paint()
        ..color = _shellShade
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  /// Egg outline: the same shape as the mascot's body (a touch bigger so
  /// the shell fully covers it).
  static Path _eggPath(Rect r0) {
    final r = r0.inflate(3);
    final w = r.width / 0.90, h = r.height / 0.92;
    final x = r.left - w * 0.05, y = r.top - h * 0.02;
    return Path()
      ..moveTo(x + w * 0.5, y + h * 0.02)
      ..cubicTo(x + w * 0.82, y + h * 0.02, x + w * 0.98, y + h * 0.5,
          x + w * 0.95, y + h * 0.66)
      ..cubicTo(x + w * 0.92, y + h * 0.86, x + w * 0.74, y + h * 0.94,
          x + w * 0.5, y + h * 0.94)
      ..cubicTo(x + w * 0.26, y + h * 0.94, x + w * 0.08, y + h * 0.86,
          x + w * 0.05, y + h * 0.66)
      ..cubicTo(x + w * 0.02, y + h * 0.5, x + w * 0.18, y + h * 0.02,
          x + w * 0.5, y + h * 0.02)
      ..close();
  }

  /// Zig-zag crack across the egg, a little above its middle.
  static List<Offset> _crackPoints(Rect r) {
    const n = 8;
    final y = r.top + r.height * 0.45;
    return [
      for (var i = 0; i <= n; i++)
        Offset(
          r.left - 6 + (r.width + 12) * i / n,
          y + (i.isEven ? -1 : 1) * r.height * 0.04,
        ),
    ];
  }

  @override
  bool shouldRepaint(EggCrackPainter old) =>
      old.progress != progress || old.dark != dark;
}
