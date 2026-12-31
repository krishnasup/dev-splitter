import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/whitehole_theme.dart';

class WhiteholeOrb extends StatefulWidget {
  final bool isBusy;
  final VoidCallback onTap;
  final String subtitle;

  const WhiteholeOrb({
    super.key,
    required this.isBusy,
    required this.onTap,
    required this.subtitle,
  });

  @override
  State<WhiteholeOrb> createState() => _WhiteholeOrbState();
}

class _WhiteholeOrbState extends State<WhiteholeOrb> with TickerProviderStateMixin {
  late final AnimationController _spinController;
  late final AnimationController _pulseController;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant WhiteholeOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isBusy != widget.isBusy) {
      _spinController.duration = Duration(seconds: widget.isBusy ? 3 : 12);
      _spinController.repeat();
    }
  }

  @override
  void dispose() {
    _spinController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: SizedBox(
          width: 260,
          height: 260,
          child: AnimatedBuilder(
            animation: Listenable.merge([_spinController, _pulseController]),
            builder: (context, _) {
              return CustomPaint(
                painter: _WhiteholePainter(
                  spin: _spinController.value * 2 * math.pi,
                  pulse: _pulseController.value,
                  isBusy: widget.isBusy,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.isBusy)
                        const SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: WhiteholeColors.abyss,
                          ),
                        )
                      else
                        const Icon(
                          Icons.arrow_downward_rounded,
                          size: 32,
                          color: WhiteholeColors.abyss,
                        ),
                      const SizedBox(height: 6),
                      Text(
                        widget.isBusy ? 'PULLING' : 'CAPTURE',
                        style: const TextStyle(
                          color: WhiteholeColors.abyss,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        style: TextStyle(
                          color: WhiteholeColors.abyss.withValues(alpha: 0.7),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WhiteholePainter extends CustomPainter {
  final double spin;
  final double pulse;
  final bool isBusy;

  _WhiteholePainter({
    required this.spin,
    required this.pulse,
    required this.isBusy,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final coreRadius = size.width * 0.27;

    // Outer gravitational lens halo
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          WhiteholeColors.iceCyan.withValues(alpha: isBusy ? 0.34 : 0.20 + pulse * 0.08),
          WhiteholeColors.whiteGold.withValues(alpha: 0.08),
          Colors.transparent,
        ],
        stops: const [0.35, 0.65, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: size.width * 0.5));
    canvas.drawCircle(center, size.width * 0.5, haloPaint);

    // Concentric subtle orbital rings
    for (int i = 0; i < 3; i++) {
      final radius = coreRadius + 18 + i * 16 + pulse * 3;
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = (i.isEven ? WhiteholeColors.iceCyan : WhiteholeColors.whiteGold)
            .withValues(alpha: 0.14 - i * 0.03);
      canvas.drawCircle(center, radius, ringPaint);
    }

    // Rotating luminous accretion arc
    final arcRect = Rect.fromCircle(center: center, radius: coreRadius + 12);
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = isBusy ? 3.2 : 2.2
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        transform: GradientRotation(spin),
        colors: const [
          Colors.transparent,
          WhiteholeColors.iceCyan,
          WhiteholeColors.whiteGold,
          Colors.transparent,
        ],
        stops: const [0.0, 0.35, 0.72, 1.0],
      ).createShader(arcRect);
    canvas.drawArc(arcRect, 0, math.pi * 2, false, arcPaint);

    // Tilted equatorial light ring
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(math.sin(spin * 0.5) * 0.06 - 0.14);
    final ovalRect = Rect.fromCenter(
      center: Offset.zero,
      width: coreRadius * 3.1,
      height: coreRadius * 0.68,
    );
    final ovalPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = WhiteholeColors.iceCyan.withValues(alpha: 0.45 + pulse * 0.25);
    canvas.drawOval(ovalRect, ovalPaint);
    canvas.restore();

    // Luminous Whitehole core orb
    final coreShader = RadialGradient(
      center: const Alignment(-0.25, -0.3),
      radius: 0.95,
      colors: [
        Colors.white,
        WhiteholeColors.whiteGold,
        WhiteholeColors.iceCyan.withValues(alpha: 0.9),
      ],
    ).createShader(Rect.fromCircle(center: center, radius: coreRadius));

    canvas.drawCircle(center, coreRadius, Paint()..shader = coreShader);

    // Crisp rim highlight
    canvas.drawCircle(
      center,
      coreRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = Colors.white.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(covariant _WhiteholePainter oldDelegate) =>
      oldDelegate.spin != spin || oldDelegate.pulse != pulse || oldDelegate.isBusy != isBusy;
}
