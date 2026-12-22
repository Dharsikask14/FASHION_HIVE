import 'package:flutter/material.dart';

/// Animated blinking red alert indicator for low-stock / out-of-stock cards.
class BlinkingLowStockIndicator extends StatefulWidget {
  final int? count;
  final double size;

  const BlinkingLowStockIndicator({
    super.key,
    this.count,
    this.size = 11,
  });

  @override
  State<BlinkingLowStockIndicator> createState() =>
      _BlinkingLowStockIndicatorState();
}

class _BlinkingLowStockIndicatorState extends State<BlinkingLowStockIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, __) {
          final t = Curves.easeInOut.transform(_controller.value);
          final dotOpacity = 0.40 + (t * 0.60);
          final haloScale = 1.0 + (t * 0.75);
          final haloAlpha = (1.0 - t) * 0.55;

          // Compact dot-only indicator (no numbers).
          if (widget.count == null) {
            return SizedBox(
              width: widget.size + 10,
              height: widget.size + 10,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.scale(
                    scale: haloScale,
                    child: Container(
                      width: widget.size + 2,
                      height: widget.size + 2,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.red.withValues(alpha: haloAlpha),
                      ),
                    ),
                  ),
                  Container(
                    width: widget.size + 2,
                    height: widget.size + 2,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.red.shade600.withValues(alpha: dotOpacity),
                      border: Border.all(color: Colors.white, width: 1.8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.withValues(alpha: 0.5 * t),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
            decoration: BoxDecoration(
              color: Colors.red.shade600.withValues(alpha: dotOpacity),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.red.withValues(alpha: 0.45 * t),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: widget.size + 4,
                  height: widget.size + 4,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.scale(
                        scale: haloScale,
                        child: Container(
                          width: widget.size,
                          height: widget.size,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: haloAlpha),
                          ),
                        ),
                      ),
                      Container(
                        width: widget.size * 0.72,
                        height: widget.size * 0.72,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                Text(
                  '${widget.count}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
