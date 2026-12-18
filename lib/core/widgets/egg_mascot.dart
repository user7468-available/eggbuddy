import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../i18n.dart';
import '../theme.dart';

/// Facial expressions the egg robot mascot can show.
enum EggMood { happy, neutral, sleepy, surprised, sad, offline }

/// A friendly, gently bobbing egg character drawn with [CustomPainter].
/// Used as the app's mascot and to mirror the robot's / user's state.
class EggMascot extends StatefulWidget {
  const EggMascot({
    super.key,
    this.mood = EggMood.happy,
    this.size = 120,
    this.animate = true,
  });

  final EggMood mood;
  final double size;
  final bool animate;

  @override
  State<EggMascot> createState() => _EggMascotState();
}

class _EggMascotState extends State<EggMascot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant EggMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.animate && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: switch (widget.mood) {
        EggMood.happy => tr('Egg robot looks happy'),
        EggMood.neutral => tr('Egg robot looks neutral'),
        EggMood.sleepy => tr('Egg robot looks sleepy'),
        EggMood.surprised => tr('Egg robot looks surprised'),
        EggMood.sad => tr('Egg robot looks sad'),
        EggMood.offline => tr('Egg robot looks offline'),
      },
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final phase = _c.value * 2 * math.pi;
          final bob = widget.mood == EggMood.offline ? 0.0 : math.sin(phase);
          return Transform.translate(
            offset: Offset(0, bob * widget.size * 0.03),
            child: Transform.rotate(
              angle: bob * 0.05,
              child: SizedBox(
                width: widget.size,
                height: widget.size * 1.2,
                child: CustomPaint(
                  painter: EggMascotPainter(
                    mood: widget.mood,
                    blink: _blinkAmount(_c.value),
                    dark: Theme.of(context).brightness == Brightness.dark,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Quick blink near the end of each cycle.
  double _blinkAmount(double t) {
    if (t < 0.92) return 0;
    final x = (t - 0.92) / 0.08;
    return 1 - (2 * x - 1).abs();
  }
}

/// Paints the EggBuddy mascot. Public so the start-up animation can draw
/// the same character hatching out of its shell.
class EggMascotPainter extends CustomPainter {
  EggMascotPainter({required this.mood, required this.blink, required this.dark});

  final EggMood mood;
  final double blink;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Ground shadow.
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(w / 2, h * 0.96), width: w * 0.6, height: h * 0.06),
      Paint()..color = Colors.black.withValues(alpha: dark ? 0.35 : 0.12),
    );

    // Egg body.
    final body = Path()
      ..moveTo(w * 0.5, h * 0.02)
      ..cubicTo(w * 0.82, h * 0.02, w * 0.98, h * 0.5, w * 0.95, h * 0.66)
      ..cubicTo(w * 0.92, h * 0.86, w * 0.74, h * 0.94, w * 0.5, h * 0.94)
      ..cubicTo(w * 0.26, h * 0.94, w * 0.08, h * 0.86, w * 0.05, h * 0.66)
      ..cubicTo(w * 0.02, h * 0.5, w * 0.18, h * 0.02, w * 0.5, h * 0.02)
      ..close();

    final offline = mood == EggMood.offline;
    final shellTop = offline ? const Color(0xFFE6E2DA) : const Color(0xFFFFFDF7);
    final shellBottom =
        offline ? const Color(0xFFBDB8AE) : const Color(0xFFFFE2A8);
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [shellTop, shellBottom],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025
        ..color = offline ? const Color(0xFF8E897F) : EggColors.yolkDeep,
    );

    // Shine.
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(w * 0.33, h * 0.22), width: w * 0.14, height: h * 0.1),
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );

    // Belly "screen" band (robot hint).
    final band = RRect.fromRectAndRadius(
      Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.48), width: w * 0.66, height: h * 0.3),
      Radius.circular(w * 0.14),
    );
    canvas.drawRRect(
      band,
      Paint()..color = offline ? const Color(0xFF6B675F) : const Color(0xFF2B2A33),
    );

    final eyeColor =
        offline ? const Color(0xFFB8B3A9) : const Color(0xFF7CF5E4);
    final eyePaint = Paint()
      ..color = eyeColor
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final eyeFill = Paint()..color = eyeColor;

    final ly = h * 0.45;
    final lx = w * 0.37;
    final rx = w * 0.63;
    final eyeR = w * 0.055;

    void dot(double x) {
      final squash = (1 - blink).clamp(0.12, 1.0);
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(x, ly), width: eyeR * 2, height: eyeR * 2 * squash),
        eyeFill,
      );
    }

    void arcUp(double x) {
      canvas.drawArc(
        Rect.fromCenter(center: Offset(x, ly + eyeR * 0.6), width: eyeR * 2.4, height: eyeR * 2.2),
        math.pi,
        math.pi,
        false,
        eyePaint,
      );
    }

    void line(double x) {
      canvas.drawLine(Offset(x - eyeR, ly), Offset(x + eyeR, ly), eyePaint);
    }

    switch (mood) {
      case EggMood.happy:
        arcUp(lx);
        arcUp(rx);
      case EggMood.neutral:
        dot(lx);
        dot(rx);
      case EggMood.sleepy:
      case EggMood.offline:
        line(lx);
        line(rx);
      case EggMood.surprised:
        canvas.drawCircle(Offset(lx, ly), eyeR * 1.3, eyePaint);
        canvas.drawCircle(Offset(rx, ly), eyeR * 1.3, eyePaint);
      case EggMood.sad:
        dot(lx);
        dot(rx);
        canvas.drawLine(Offset(lx - eyeR * 1.4, ly - eyeR * 2.2),
            Offset(lx + eyeR, ly - eyeR * 1.6), eyePaint);
        canvas.drawLine(Offset(rx + eyeR * 1.4, ly - eyeR * 2.2),
            Offset(rx - eyeR, ly - eyeR * 1.6), eyePaint);
    }

    // Mouth.
    final my = h * 0.55;
    final mouth = Paint()
      ..color = eyeColor
      ..strokeWidth = w * 0.035
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    switch (mood) {
      case EggMood.happy:
        canvas.drawArc(
            Rect.fromCenter(center: Offset(w * 0.5, my - h * 0.015), width: w * 0.18, height: h * 0.07),
            0.15, math.pi - 0.3, false, mouth);
      case EggMood.surprised:
        canvas.drawOval(
            Rect.fromCenter(center: Offset(w * 0.5, my), width: w * 0.08, height: h * 0.05),
            mouth);
      case EggMood.sad:
        canvas.drawArc(
            Rect.fromCenter(center: Offset(w * 0.5, my + h * 0.025), width: w * 0.16, height: h * 0.05),
            math.pi + 0.2, math.pi - 0.4, false, mouth);
      case EggMood.neutral:
      case EggMood.sleepy:
      case EggMood.offline:
        canvas.drawLine(Offset(w * 0.45, my), Offset(w * 0.55, my), mouth);
    }

    // Rosy cheeks.
    if (!offline) {
      final cheek = Paint()..color = EggColors.rose.withValues(alpha: 0.45);
      canvas.drawOval(
          Rect.fromCenter(center: Offset(w * 0.2, h * 0.58), width: w * 0.12, height: h * 0.05),
          cheek);
      canvas.drawOval(
          Rect.fromCenter(center: Offset(w * 0.8, h * 0.58), width: w * 0.12, height: h * 0.05),
          cheek);
    }

    // Little antenna light on top.
    final antennaBase = Offset(w * 0.5, h * 0.02);
    canvas.drawLine(
      antennaBase,
      Offset(w * 0.5, -h * 0.04),
      Paint()
        ..color = offline ? const Color(0xFF8E897F) : EggColors.yolkDeep
        ..strokeWidth = w * 0.02,
    );
    canvas.drawCircle(
      Offset(w * 0.5, -h * 0.05),
      w * 0.035,
      Paint()..color = offline ? const Color(0xFF8E897F) : EggColors.coral,
    );
  }

  @override
  bool shouldRepaint(covariant EggMascotPainter old) =>
      old.mood != mood || old.blink != blink || old.dark != dark;
}
