import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Loading screen: an egg wobbles, a crack runs across its shell, the top
/// pops off with a few shell chips, and a sunny yolk with the app name
/// appears. Calls [onDone] once the animation has finished.
class EggCrackSplash extends StatefulWidget {
  const EggCrackSplash({super.key, this.onDone});

  final VoidCallback? onDone;

  /// Full animation length (shortened when the phone asks for less motion).
  static const duration = Duration(milliseconds: 2600);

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
            final title = Curves.easeOut.transform(_seg(t, 0.72, 1.0));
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
                Opacity(
                  opacity: title,
                  child: Transform.translate(
                    offset: Offset(0, 16 * (1 - title)),
                    child: Text(
                      'EggBuddy',
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        letterSpacing: -0.5,
                      ),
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
/// 0.00–0.35 wobble, 0.30–0.58 crack grows, 0.58–0.90 top flies off and the
/// yolk pops out.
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
    final center = Offset(size.width / 2, size.height * 0.56);
    final eggRect = Rect.fromCenter(center: center, width: w, height: h);

    final crack = _seg(t, 0.30, 0.58);
    final split = Curves.easeOutCubic.transform(_seg(t, 0.58, 0.90));
    final yolk = Curves.elasticOut.transform(_seg(t, 0.62, 1.0));

    // Ground shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, eggRect.bottom + 10),
        width: w * (0.9 - 0.1 * split),
        height: 14,
      ),
      Paint()..color = Colors.black.withValues(alpha: dark ? 0.5 : 0.08),
    );

    // Wobble: quick side-to-side rocking that fades out as the crack starts.
    final wobbleEnv = 1 - _seg(t, 0.25, 0.40);
    final wobble =
        math.sin(t * math.pi * 14) * 0.10 * wobbleEnv * _seg(t, 0, 0.06);
    canvas.save();
    final pivot = Offset(center.dx, eggRect.bottom);
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(wobble);
    canvas.translate(-pivot.dx, -pivot.dy);

    final egg = _eggPath(eggRect);
    final crackPts = _crackPoints(eggRect);

    // Yolk (behind the shell, rises out once the top is off).
    if (yolk > 0) {
      final r = w * 0.34 * yolk;
      final yc = Offset(center.dx, center.dy - h * 0.08 - h * 0.22 * split);
      canvas.drawCircle(
        yc,
        r * 1.25,
        Paint()..color = EggColors.yolk.withValues(alpha: 0.18 * yolk),
      );
      canvas.drawCircle(yc, r, Paint()..color = EggColors.yolk);
      canvas.drawCircle(
        yc.translate(-r * 0.35, -r * 0.35),
        r * 0.22,
        Paint()..color = Colors.white.withValues(alpha: 0.55),
      );
      // A small happy face on the yolk.
      if (yolk > 0.6) {
        final face = Paint()
          ..color = const Color(0xFF5A3A00)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.07
          ..strokeCap = StrokeCap.round;
        final eyeY = yc.dy - r * 0.05;
        canvas.drawCircle(Offset(yc.dx - r * 0.3, eyeY), r * 0.06,
            Paint()..color = const Color(0xFF5A3A00));
        canvas.drawCircle(Offset(yc.dx + r * 0.3, eyeY), r * 0.06,
            Paint()..color = const Color(0xFF5A3A00));
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(yc.dx, yc.dy + r * 0.12),
              width: r * 0.6,
              height: r * 0.4),
          0.2,
          math.pi - 0.4,
          false,
          face,
        );
      }
    }

    // Bottom half of the shell.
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
      canvas.save();
      canvas.translate(0, h * 0.04 * split);
      canvas.clipPath(bottomClip);
      _drawShell(canvas, egg, eggRect);
      canvas.restore();

      // Top half flies up and tips over, fading out.
      canvas.save();
      final hinge = crackPts.first;
      canvas.translate(-w * 0.25 * split, -h * 0.55 * split);
      canvas.translate(hinge.dx, hinge.dy);
      canvas.rotate(-0.9 * split);
      canvas.translate(-hinge.dx, -hinge.dy);
      canvas.clipPath(topClip);
      canvas.saveLayer(
        eggRect.inflate(40),
        Paint()..color = Colors.white.withValues(alpha: 1 - split * 0.9),
      );
      _drawShell(canvas, egg, eggRect);
      canvas.restore();
      canvas.restore();

      // Shell chips flying out.
      final chip = Paint()..color = _shellShade.withValues(alpha: 1 - split);
      for (var i = 0; i < 6; i++) {
        final a = -math.pi / 2 + (i - 2.5) * 0.45;
        final d = w * (0.35 + 0.5 * split);
        final p = Offset(
          center.dx + math.cos(a) * d,
          eggRect.top + h * 0.45 + math.sin(a) * d + h * 0.6 * split * split,
        );
        final s = 5.0 + (i % 3) * 2;
        canvas.save();
        canvas.translate(p.dx, p.dy);
        canvas.rotate(split * 4 + i);
        canvas.drawPath(
          Path()
            ..moveTo(0, -s)
            ..lineTo(s, s)
            ..lineTo(-s, s * 0.6)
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

  /// Egg outline: an ellipse that narrows towards the top.
  static Path _eggPath(Rect r) {
    final pts = <Offset>[];
    for (var i = 0; i < 96; i++) {
      final a = i / 96 * 2 * math.pi;
      final up = -math.sin(a); // 1 at the top, -1 at the bottom
      final x = math.cos(a) * (1 - 0.14 * up);
      pts.add(Offset(
        r.center.dx + x * r.width / 2,
        r.center.dy - up * r.height / 2,
      ));
    }
    return Path()..addPolygon(pts, true);
  }

  /// Zig-zag crack across the egg, a little above its middle.
  static List<Offset> _crackPoints(Rect r) {
    const n = 8;
    final y = r.top + r.height * 0.45;
    return [
      for (var i = 0; i <= n; i++)
        Offset(
          r.left - 6 + (r.width + 12) * i / n,
          y + (i.isEven ? -1 : 1) * r.height * 0.05,
        ),
    ];
  }

  @override
  bool shouldRepaint(EggCrackPainter old) =>
      old.progress != progress || old.dark != dark;
}
