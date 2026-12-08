import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// Lightweight trend line with a gradient fill. Painted directly instead of
/// using a chart library, so a dashboard full of them stays cheap on an old
/// phone.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.color,
    this.height = 30,
    this.minY,
    this.maxY,
  });

  final List<double> values;
  final Color? color;
  final double height;

  /// Fixed bounds; when null the line is scaled to its own range.
  final double? minY;
  final double? maxY;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SparkPainter(
          values: values,
          color: color ?? context.dp.primary,
          minY: minY,
          maxY: maxY,
        ),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({required this.values, required this.color, this.minY, this.maxY});
  final List<double> values;
  final Color color;
  final double? minY;
  final double? maxY;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) {
      final y = size.height - 1;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = color.withValues(alpha: 0.25)
          ..strokeWidth = 1,
      );
      return;
    }
    var lo = minY ?? values.reduce(min);
    var hi = maxY ?? values.reduce(max);
    if (hi - lo < 1e-6) {
      hi += 1;
      lo -= 1;
    }
    final dx = size.width / (values.length - 1);
    final pts = [
      for (var i = 0; i < values.length; i++)
        Offset(i * dx, size.height - (values[i] - lo) / (hi - lo) * (size.height - 3) - 1.5),
    ];

    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final mx = (a.dx + b.dx) / 2;
      line.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    final fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
    canvas.drawCircle(pts.last, 2.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      !identical(old.values, values) || old.color != color;
}
