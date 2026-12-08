import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/connection_status.dart';
import '../claude/claude_widgets.dart';
import '../providers/app_providers.dart';
import '../providers/telemetry_controller.dart';
import '../shell/home_shell.dart';
import '../widgets/status_widgets.dart';
import 'hardware_cards.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void openClaude() => ref.read(navProvider.notifier).go(AppTab.claude);

    return RefreshIndicator(
      color: context.dp.primary,
      backgroundColor: context.dp.surface,
      onRefresh: () async {
        // Pull to reconnect when the source is not running.
        final t = ref.read(telemetryProvider);
        if (!t.status.state.isLive) await ref.read(telemetryProvider.notifier).connect();
      },
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 720;
          const gap = SizedBox(width: 8, height: 8);
          Widget pair(Widget a, Widget b) => IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [Expanded(child: a), gap, Expanded(child: b)],
                ),
              );

          final children = wide
              ? <Widget>[
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: const [
                        Expanded(child: CpuCard()),
                        gap,
                        Expanded(child: GpuCard()),
                        gap,
                        Expanded(child: RamCard()),
                      ],
                    ),
                  ),
                  gap,
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(children: [
                          pair(const StorageCard(), const NetworkCard()),
                        ]),
                      ),
                      gap,
                      Expanded(child: ClaudeUsageCard(onOpen: openClaude)),
                    ],
                  ),
                ]
              : <Widget>[
                  pair(const CpuCard(), const GpuCard()),
                  gap,
                  ClaudeUsageCard(onOpen: openClaude),
                  gap,
                  const RamCard(),
                  gap,
                  pair(const StorageCard(), const NetworkCard()),
                ];

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            children: [
              const _Header(),
              const SizedBox(height: 8),
              const StaleBanner(),
              ...children,
            ],
          );
        },
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.dp;
    final last = ref.watch(telemetryProvider.select((t) => t.snapshot.lastUpdate));
    final state = ref.watch(telemetryProvider.select((t) => t.status.state));
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final updated = last == null
        ? 'No data received yet'
        : (state == LinkState.connected || state == LinkState.demo)
            ? 'Updated ${Fmt.time(last)}'
            : 'Last data ${Fmt.ago(last, now)}';

    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(colors: [p.primary, p.secondary]),
            boxShadow: [BoxShadow(color: p.primary.withValues(alpha: 0.35), blurRadius: 14)],
          ),
          child: Icon(Icons.monitor_heart_outlined, color: p.background, size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Desk'),
                  TextSpan(text: 'Pulse', style: TextStyle(color: p.primary)),
                ]),
                style: Theme.of(context).textTheme.titleLarge!.copyWith(fontSize: 19),
              ),
              Text(updated, style: TextStyle(fontSize: 11.5, color: p.textSecondary)),
            ],
          ),
        ),
        const ModeBadge(),
        const SizedBox(width: 6),
        const ConnectionBadge(),
        IconButton(
          tooltip: 'Settings',
          onPressed: () => ref.read(navProvider.notifier).go(AppTab.settings),
          icon: Icon(Icons.tune, color: p.textSecondary, size: 20),
        ),
      ],
    );
  }
}
