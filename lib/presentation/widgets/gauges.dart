import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

const _anim = Duration(milliseconds: 650);

/// Circular utilisation gauge with an animated sweep and a centre label.
class RingGauge extends StatelessWidget {
  const RingGauge({
    super.key,
    required this.percent,
    this.size = 76,
    this.stroke = 8,
    this.color,
    this.label,
    this.sublabel,
  });

  /// 0..100, or null when unknown.
  final double? percent;
  final double size;
  final double stroke;
  final Color? color;
  final String? label;
  final String? sublabel;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final target = (percent ?? 0).clamp(0, 100) / 100;
    final c = color ?? p.forLoad(percent ?? 0);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: target.toDouble()),
      duration: _anim,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RingPainter(value: v, color: c, track: p.track, stroke: stroke),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label ?? (percent == null ? '--' : '${(v * 100).round()}%'),
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge!
                      .copyWith(fontSize: size * 0.22, height: 1),
                ),
                if (sublabel != null)
                  Text(sublabel!, style: TextStyle(fontSize: size * 0.13, color: p.textSecondary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.color, required this.track, required this.stroke});
  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(
      r,
      0,
      2 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (value <= 0) return;
    final sweep = 2 * pi * value;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: sweep,
        colors: [color.withValues(alpha: 0.55), color],
        transform: const GradientRotation(-pi / 2),
      ).createShader(rect);
    // Soft glow under the arc.
    canvas.drawArc(
      r,
      -pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 4
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawArc(r, -pi / 2, sweep, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// Animated horizontal progress bar.
class DpProgressBar extends StatelessWidget {
  const DpProgressBar({super.key, required this.percent, this.color, this.height = 7});

  final double percent;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final c = color ?? p.forLoad(percent);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: p.track)),
            TweenAnimationBuilder<double>(
              tween: Tween(end: (percent.clamp(0, 100) / 100).toDouble()),
              duration: _anim,
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => FractionallySizedBox(
                widthFactor: v,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(height),
                    gradient: LinearGradient(colors: [c.withValues(alpha: 0.7), c]),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two-part bar (e.g. input vs output tokens).
class SplitBar extends StatelessWidget {
  const SplitBar({
    super.key,
    required this.fraction,
    required this.left,
    required this.right,
    this.height = 8,
  });

  /// Share of the left part, 0..1.
  final double fraction;
  final Color left;
  final Color right;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: fraction.clamp(0, 1).toDouble()),
          duration: _anim,
          builder: (context, v, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: max(1, (v * 1000).round()), child: ColoredBox(color: left)),
              const SizedBox(width: 2),
              Expanded(flex: max(1, ((1 - v) * 1000).round()), child: ColoredBox(color: right)),
            ],
          ),
        ),
      ),
    );
  }
}
