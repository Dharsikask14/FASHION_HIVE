import 'dart:convert';
import 'dart:math' show pi, sin;
import 'dart:typed_data';
import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Siva Silks logo — white S on transparent background (black bg removed)
// ─────────────────────────────────────────────────────────────────────────────
// ignore: long-file
// Dart adjacent string literals are concatenated automatically at compile time.
const String _logoB64 =
    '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';

final Uint8List _logoBytes = base64Decode(_logoB64);

// ─────────────────────────────────────────────────────────────────────────────
//  ShopLogoImage  — animated logo widget, drop-in replacement
//  Same constructor signature as before (circular / withBackground kept
//  for backward-compat but no longer needed since bg is transparent).
// ─────────────────────────────────────────────────────────────────────────────
class ShopLogoImage extends StatefulWidget {
  final double size;
  final bool circular;
  final bool withBackground;
  final bool showSnow;

  const ShopLogoImage({
    super.key,
    this.size = 48,
    this.circular = true,
    this.withBackground = true,
    this.showSnow = true,
  });

  @override
  State<ShopLogoImage> createState() => _ShopLogoImageState();
}

class _ShopLogoImageState extends State<ShopLogoImage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3800),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final t = _ctrl.value * 2 * pi;
        // Gentle breath: 1.0 → 1.025 → 1.0
        final breath = 1.0 + sin(t * 0.5) * 0.025;
        final content = SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Logo with subtle breath scale
              Transform.scale(
                scale: breath,
                child: Image.memory(
                  _logoBytes,
                  width: widget.size,
                  height: widget.size,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                ),
              ),
              if (widget.showSnow)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _ChristmasSnowPainter(progress: _ctrl.value),
                    ),
                  ),
                ),
            ],
          ),
        );

        return widget.circular
            ? ClipOval(child: content)
            : ClipRRect(
                borderRadius: BorderRadius.circular(widget.size * 0.2),
                child: content,
              );
      },
    );
  }
}

class _ChristmasSnowPainter extends CustomPainter {
  final double progress;

  const _ChristmasSnowPainter({required this.progress});

  static const List<({double x, double phase, double radius, double sway, bool crystal})>
      _flakes = [
    (x: 0.16, phase: 0.05, radius: 0.042, sway: 0.04, crystal: true),
    (x: 0.32, phase: 0.38, radius: 0.028, sway: 0.03, crystal: false),
    (x: 0.48, phase: 0.72, radius: 0.038, sway: 0.05, crystal: true),
    (x: 0.65, phase: 0.18, radius: 0.026, sway: 0.03, crystal: false),
    (x: 0.82, phase: 0.54, radius: 0.042, sway: 0.04, crystal: true),
    (x: 0.24, phase: 0.88, radius: 0.024, sway: 0.03, crystal: false),
    (x: 0.56, phase: 0.45, radius: 0.030, sway: 0.04, crystal: false),
    (x: 0.74, phase: 0.81, radius: 0.026, sway: 0.03, crystal: false),
    (x: 0.40, phase: 0.12, radius: 0.024, sway: 0.03, crystal: false),
    (x: 0.88, phase: 0.29, radius: 0.032, sway: 0.03, crystal: false),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    if (s <= 0) return;

    final dotPaint = Paint()..style = PaintingStyle.fill;
    final armPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (s * 0.018).clamp(0.6, 1.5);

    for (final f in _flakes) {
      final cycle = (progress + f.phase) % 1.0;
      final y = (-0.1 + cycle * 1.2) * size.height;
      final x = (f.x + sin((cycle * 2 * pi) + f.phase * 6.0) * f.sway) *
          size.width;
      final edgeAlpha = (sin(cycle * pi)).clamp(0.0, 1.0);
      final r = (s * f.radius).clamp(0.8, 2.8);

      dotPaint.color = Colors.white.withValues(alpha: 0.88 * edgeAlpha);
      canvas.drawCircle(Offset(x, y), r, dotPaint);

      if (f.crystal && s >= 28) {
        armPaint.color = const Color(0xFFE3F2FD)
            .withValues(alpha: 0.85 * edgeAlpha);
        final arm = r * 1.9;
        canvas.drawLine(Offset(x - arm, y), Offset(x + arm, y), armPaint);
        canvas.drawLine(Offset(x, y - arm), Offset(x, y + arm), armPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChristmasSnowPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
