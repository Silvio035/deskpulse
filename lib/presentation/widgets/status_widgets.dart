import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/connection_status.dart';
import '../providers/app_providers.dart';
import '../providers/telemetry_controller.dart';

/// Rounded pill with a coloured dot.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.text, required this.color, this.dot = true, this.pulse = false});

  final String text;
  final Color color;
  final bool dot;
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            pulse ? _PulseDot(color: color) : _Dot(color: color),
            const SizedBox(width: 5),
          ],
          Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) =>
      Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class _PulseDot extends StatefulWidget {
  const _PulseDot({required this.color});
  final Color color;
  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.35, end: 1.0).animate(_c),
        child: _Dot(color: widget.color),
      );
}

/// DEMO / REAL badge.
class ModeBadge extends ConsumerWidget {
  const ModeBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final simulated = ref.watch(telemetryProvider.select((s) => s.simulated));
    final p = context.dp;
    return StatusPill(
      text: simulated ? 'DEMO' : 'REAL',
      color: simulated ? p.accent : p.success,
      dot: false,
    );
  }
}

Color linkColor(DpPalette p, LinkState s) => switch (s) {
      LinkState.connected || LinkState.demo => p.success,
      LinkState.connecting || LinkState.reconnecting => p.warning,
      LinkState.disconnected => p.textSecondary,
      LinkState.error => p.error,
    };

/// Online / Offline badge driven by the connection and data freshness.
class ConnectionBadge extends ConsumerWidget {
  const ConnectionBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(telemetryProvider);
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final p = context.dp;
    final state = t.status.state;
    final stale = state == LinkState.connected && t.allStale(now);
    final label = state == LinkState.demo ? 'Online' : (stale ? 'No data' : state.label);
    final color = stale ? p.warning : linkColor(p, state);
    return StatusPill(text: label, color: color, pulse: state.isLive && !stale);
  }
}

/// Banner shown when the data on screen is not current.
class StaleBanner extends ConsumerWidget {
  const StaleBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(telemetryProvider);
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final p = context.dp;
    final state = t.status.state;

    String? text;
    Color color = p.warning;
    if (state == LinkState.error) {
      text = t.status.message ?? 'Connection error.';
      color = p.error;
    } else if (state == LinkState.disconnected) {
      text = t.snapshot.lastUpdate == null
          ? 'Not connected. Open Settings to connect to the broker.'
          : 'Disconnected. Values below are from ${Fmt.ago(t.snapshot.lastUpdate, now)}.';
    } else if (state == LinkState.connecting || state == LinkState.reconnecting) {
      text = '${state.label} to the broker…';
    } else if (state == LinkState.connected && t.allStale(now)) {
      text = t.snapshot.lastUpdate == null
          ? 'Connected. Waiting for the desktop agent to publish.'
          : 'No new data for ${Fmt.ago(t.snapshot.lastUpdate, now).replaceAll(' ago', '')}. The agent may be offline.';
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      child: text == null
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: color.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 17, color: color),
                  const SizedBox(width: 8),
                  Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 12.5))),
                ],
              ),
            ),
    );
  }
}

/// Placeholder for sections with no data yet.
class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.icon, required this.title, this.body});
  final IconData icon;
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      child: Column(
        children: [
          Icon(icon, color: p.secondary, size: 28),
          const SizedBox(height: 8),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (body != null) ...[
            const SizedBox(height: 4),
            Text(body!, textAlign: TextAlign.center, style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
          ],
        ],
      ),
    );
  }
}

/// Row of selectable chips (periods, ranges).
class ChipSelector<T> extends StatelessWidget {
  const ChipSelector({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final v in values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onTap: () => onSelected(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                  decoration: BoxDecoration(
                    color: v == selected ? p.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: v == selected ? p.primary : p.cardBorder),
                  ),
                  child: Text(
                    label(v),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: v == selected ? p.background : p.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
