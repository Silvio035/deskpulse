import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/model_pricing.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/claude.dart';
import '../../domain/entities/telemetry_snapshot.dart';
import '../providers/app_providers.dart';
import '../providers/telemetry_controller.dart';
import '../widgets/dp_card.dart';
import '../widgets/gauges.dart';
import '../widgets/status_widgets.dart';

/// Shown in REAL mode while no source has published Claude data.
class NoClaudeSource extends StatelessWidget {
  const NoClaudeSource({super.key});

  @override
  Widget build(BuildContext context) => const EmptyHint(
        icon: Icons.auto_awesome_outlined,
        title: 'Claude usage is not available yet',
        body: 'Nothing has published to the claude topics. The desktop agent will '
            'send it once it is set up.',
      );
}

/// One plan window: label, percent used, bar and reset time — the same
/// information the Claude desktop app shows under "Usage".
class UsageWindowRow extends StatelessWidget {
  const UsageWindowRow({super.key, required this.window, required this.now});
  final UsageWindow window;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final pct = window.usedPercent;
    final color = pct >= 90 ? p.error : (pct >= 70 ? p.warning : p.primary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(window.label,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis),
            ),
            Text('${pct.round()}% used',
                style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 6),
        DpProgressBar(percent: pct, color: color, height: 8),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.schedule, size: 12, color: p.textSecondary),
            const SizedBox(width: 4),
            DpLabel(window.resetsAt == null ? 'Reset time unknown' : Fmt.resetsIn(window.resetsAt!, now)),
          ],
        ),
      ],
    );
  }
}

/// Compact window row for the dashboard: label, reset time and percent on
/// one line, bar below.
class CompactUsageWindow extends StatelessWidget {
  const CompactUsageWindow({super.key, required this.window, required this.now});
  final UsageWindow window;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final pct = window.usedPercent;
    final color = pct >= 90 ? p.error : (pct >= 70 ? p.warning : p.primary);
    final reset = window.resetsAt == null
        ? null
        : Fmt.resetsIn(window.resetsAt!, now).replaceFirst('Resets ', '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(window.label,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
            if (reset != null) ...[
              Icon(Icons.schedule, size: 12, color: p.textSecondary),
              const SizedBox(width: 3),
              Text(reset, style: TextStyle(fontSize: 11.5, color: p.textSecondary)),
              const SizedBox(width: 10),
            ],
            SizedBox(
              width: 40,
              child: Text('${pct.round()}%',
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 14, color: color, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        const SizedBox(height: 5),
        DpProgressBar(percent: pct, color: color, height: 7),
      ],
    );
  }
}

/// Dashboard card: only how much of the plan is used and when it resets.
/// Tokens, cost and the rest live in the Claude AI tab.
class ClaudeUsageCard extends ConsumerWidget {
  const ClaudeUsageCard({super.key, this.onOpen});
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(telemetryProvider);
    final settings = ref.watch(settingsProvider);
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final p = context.dp;
    final snap = t.snapshot;
    final usage = snap.claudeUsage;
    final limits = snap.claudeLimits;

    Widget body;
    if (!snap.hasClaudeData) {
      body = const NoClaudeSource();
    } else if (limits != null && limits.windows.isNotEmpty) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final w in limits.windows) ...[
            CompactUsageWindow(window: w, now: now),
            if (w != limits.windows.last) const SizedBox(height: 11),
          ],
        ],
      );
    } else {
      // No plan limits from the source: fall back to today's tokens.
      final today = usage?.of(UsagePeriod.today) ?? TokenTotals.zero;
      body = Row(children: [
        BigValue(Fmt.tokens(today.total), unit: 'tokens today', size: 22),
        const Spacer(),
        Text(
          Fmt.money(usage?.costOf(UsagePeriod.today) ?? 0, brl: settings.showBrl, rate: settings.usdToBrl),
          style: TextStyle(color: p.accent, fontWeight: FontWeight.w600),
        ),
      ]);
    }

    return DpCard(
      title: 'Claude usage',
      icon: Icons.auto_awesome,
      highlight: true,
      onTap: onOpen,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      dimmed: snap.hasClaudeData &&
          t.isStale(TelemetrySection.claudeUsage, now) &&
          t.isStale(TelemetrySection.claudeLimits, now),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(
          limits?.plan ?? ModelPricing.displayName(usage?.model ?? settings.claudeModel),
          style: TextStyle(fontSize: 11.5, color: p.textSecondary),
        ),
        Icon(Icons.chevron_right, size: 16, color: p.textSecondary),
      ]),
      child: body,
    );
  }
}
