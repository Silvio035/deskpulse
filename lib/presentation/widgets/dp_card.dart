import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// Base card of the app: graphite/purple surface, hairline border and an
/// optional header with icon, title and trailing widget.
class DpCard extends StatelessWidget {
  const DpCard({
    super.key,
    required this.child,
    this.title,
    this.icon,
    this.trailing,
    this.padding = const EdgeInsets.all(14),
    this.highlight = false,
    this.dimmed = false,
    this.onTap,
  });

  final Widget child;
  final String? title;
  final IconData? icon;
  final Widget? trailing;
  final EdgeInsets padding;

  /// Uses a purple border, for the cards that matter most.
  final bool highlight;

  /// Fades the content when its data is stale.
  final bool dimmed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: p.accent),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    title!,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.3,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        AnimatedOpacity(
          opacity: dimmed ? 0.45 : 1,
          duration: const Duration(milliseconds: 300),
          child: child,
        ),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.card, Color.lerp(p.card, p.background, 0.35)!],
        ),
        border: Border.all(
          color: highlight ? p.secondary.withValues(alpha: 0.7) : p.cardBorder,
        ),
        boxShadow: highlight
            ? [BoxShadow(color: p.primary.withValues(alpha: 0.14), blurRadius: 18, spreadRadius: -4)]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(padding: padding, child: content),
        ),
      ),
    );
  }
}

/// Small uppercase label used above values.
class DpLabel extends StatelessWidget {
  const DpLabel(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(fontSize: 11.5, color: color ?? context.dp.textSecondary),
      );
}

/// A large number with an optional smaller unit.
class BigValue extends StatelessWidget {
  const BigValue(this.value, {super.key, this.unit, this.size = 26, this.color});
  final String value;
  final String? unit;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final style = Theme.of(context).textTheme.headlineMedium!;
    return Text.rich(
      TextSpan(children: [
        TextSpan(
          text: value,
          style: style.copyWith(fontSize: size, color: color ?? p.textPrimary, height: 1.1),
        ),
        if (unit != null)
          TextSpan(
            text: ' $unit',
            style: TextStyle(fontSize: size * 0.48, color: p.textSecondary),
          ),
      ]),
      maxLines: 1,
      overflow: TextOverflow.fade,
      softWrap: false,
    );
  }
}
