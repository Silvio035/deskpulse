import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/model_pricing.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/claude.dart';
import '../providers/app_providers.dart';
import '../providers/telemetry_controller.dart';
import '../widgets/dp_card.dart';
import '../widgets/gauges.dart';
import '../widgets/status_widgets.dart';
import 'claude_widgets.dart';

class ClaudeScreen extends ConsumerStatefulWidget {
  const ClaudeScreen({super.key});

  @override
  ConsumerState<ClaudeScreen> createState() => _ClaudeScreenState();
}

class _ClaudeScreenState extends ConsumerState<ClaudeScreen> {
  UsagePeriod _period = UsagePeriod.today;

  @override
  Widget build(BuildContext context) {
    final snap = ref.watch(telemetryProvider.select((t) => t.snapshot));
    final settings = ref.watch(settingsProvider);
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final usage = snap.claudeUsage;
    final limits = snap.claudeLimits;
    const gap = SizedBox(height: 10, width: 10);

    final body = <Widget>[];
    if (!snap.hasClaudeData) {
      body.add(const DpCard(child: NoClaudeSource()));
      body.add(gap);
      body.add(const _SourceInfo());
    } else {
      if (usage != null) {
        final cur = usage.of(_period);
        final prev = usage.previousOf(_period);
        body.addAll([
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _TokenStat(label: 'Input tokens', value: cur.input, previous: prev.input, period: _period)),
              gap,
              Expanded(child: _TokenStat(label: 'Output tokens', value: cur.output, previous: prev.output, period: _period)),
            ]),
          ),
          gap,
          _TotalCard(usage: usage, period: _period, settings: settings),
          gap,
        ]);
      }
      if (limits != null && limits.windows.isNotEmpty) {
        body.addAll([
          DpCard(
            title: 'Plan limits',
            icon: Icons.speed,
            trailing: limits.plan == null ? null : DpLabel(limits.plan!),
            child: Column(children: [
              for (final w in limits.windows) ...[
                UsageWindowRow(window: w, now: now),
                if (w != limits.windows.last) const SizedBox(height: 12),
              ],
            ]),
          ),
          gap,
        ]);
      }
      if (usage != null) {
        body.addAll([
          _HourlyCard(usage: usage),
          gap,
          _ByModelCard(usage: usage, period: _period, settings: settings),
          gap,
          _ComparisonCard(usage: usage, settings: settings),
          gap,
        ]);
      }
      body.add(_SessionsCard(sessions: snap.claudeSessions, settings: settings));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
      children: [
        Row(children: [
          Expanded(child: Text('Claude AI', style: Theme.of(context).textTheme.titleLarge)),
          const ModeBadge(),
        ]),
        const SizedBox(height: 8),
        if (usage != null) ...[
          ChipSelector<UsagePeriod>(
            values: UsagePeriod.values,
            selected: _period,
            label: (v) => v.label,
            onSelected: (v) => setState(() => _period = v),
          ),
          const SizedBox(height: 10),
        ],
        const StaleBanner(),
        ...body,
      ],
    );
  }
}

class _TokenStat extends StatelessWidget {
  const _TokenStat({required this.label, required this.value, required this.previous, required this.period});
  final String label;
  final int value;
  final int previous;
  final UsagePeriod period;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final up = value >= previous;
    return DpCard(
      title: label,
      icon: label.startsWith('Input') ? Icons.south_west_rounded : Icons.north_east_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BigValue(Fmt.tokens(value), size: 26),
          const SizedBox(height: 4),
          Row(children: [
            Icon(up ? Icons.trending_up : Icons.trending_down, size: 14, color: up ? p.warning : p.success),
            const SizedBox(width: 4),
            Flexible(
              child: DpLabel('${Fmt.delta(value.toDouble(), previous.toDouble())} vs ${period.previousLabel}'),
            ),
          ]),
        ],
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.usage, required this.period, required this.settings});
  final ClaudeUsage usage;
  final UsagePeriod period;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final t = usage.of(period);
    final cost = usage.costOf(period);
    final share = t.inputShare();
    return DpCard(
      title: 'Total · ${period.label.toLowerCase()}',
      icon: Icons.donut_large,
      highlight: true,
      child: Row(
        children: [
          SizedBox.square(
            dimension: 104,
            child: Stack(alignment: Alignment.center, children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 36,
                  startDegreeOffset: -90,
                  sections: t.total == 0
                      ? [PieChartSectionData(value: 1, color: p.track, radius: 13, showTitle: false)]
                      : [
                          PieChartSectionData(value: t.input.toDouble(), color: p.primary, radius: 13, showTitle: false),
                          PieChartSectionData(value: t.output.toDouble(), color: p.success, radius: 13, showTitle: false),
                        ],
                ),
                duration: const Duration(milliseconds: 500),
              ),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Text(Fmt.tokens(t.total), style: Theme.of(context).textTheme.titleLarge!.copyWith(fontSize: 16)),
                const DpLabel('tokens'),
              ]),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const DpLabel('Estimated cost'),
                BigValue(Fmt.money(cost, brl: settings.showBrl, rate: settings.usdToBrl), size: 24, color: p.accent),
                DpLabel(settings.showBrl ? Fmt.usd(cost) : Fmt.brl(cost, settings.usdToBrl)),
                const SizedBox(height: 8),
                _legend(p.primary, 'Input ${(share * 100).round()}%'),
                _legend(p.success, 'Output ${((1 - share) * 100).round()}%'),
                if (t.cacheRead > 0) _legend(p.textSecondary, 'Cache read ${Fmt.tokens(t.cacheRead)}'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _legend(Color c, String text) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          DpLabel(text),
        ]),
      );
}

class _HourlyCard extends StatelessWidget {
  const _HourlyCard({required this.usage});
  final ClaudeUsage usage;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final h = usage.hourlyToday;
    if (h.isEmpty) {
      return const DpCard(
        title: 'Consumption today',
        icon: Icons.bar_chart_rounded,
        child: EmptyHint(icon: Icons.bar_chart, title: 'No hourly breakdown from the source'),
      );
    }
    final maxY = h.fold<int>(0, (m, e) => max(m, e.total)).toDouble();
    final peak = h.indexWhere((e) => e.total == maxY.toInt());
    return DpCard(
      title: 'Consumption today',
      icon: Icons.bar_chart_rounded,
      trailing: maxY > 0 ? DpLabel('peak ${peak.toString().padLeft(2, '0')}h') : null,
      child: SizedBox(
        height: 140,
        child: BarChart(
          BarChartData(
            maxY: maxY <= 0 ? 1 : maxY * 1.1,
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: const AxisTitles(),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 18,
                  getTitlesWidget: (v, meta) => v.toInt() % 6 == 0
                      ? SideTitleWidget(
                          meta: meta,
                          child: Text('${v.toInt()}h', style: TextStyle(fontSize: 10, color: p.textSecondary)),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => p.surface,
                tooltipBorder: BorderSide(color: p.secondary),
                fitInsideHorizontally: true,
                getTooltipItem: (g, _, _, _) => BarTooltipItem(
                  '${g.x}h · ${Fmt.tokens(h[g.x].total)}',
                  TextStyle(color: p.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < h.length; i++)
                BarChartGroupData(x: i, barRods: [
                  BarChartRodData(
                    toY: h[i].total.toDouble(),
                    width: 7,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [p.secondary, p.primary],
                    ),
                  ),
                ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _ByModelCard extends StatelessWidget {
  const _ByModelCard({required this.usage, required this.period, required this.settings});
  final ClaudeUsage usage;
  final UsagePeriod period;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final models = (usage.byModel[period] ?? {usage.model: usage.of(period)}).entries.toList()
      ..sort((a, b) => b.value.total.compareTo(a.value.total));
    final total = models.fold<int>(0, (a, e) => a + e.value.total);
    final colors = [p.primary, p.secondary, p.accent, p.success, p.warning];
    return DpCard(
      title: 'By model',
      icon: Icons.layers_outlined,
      child: Column(children: [
        for (var i = 0; i < models.length; i++) ...[
          Row(children: [
            Expanded(
              child: Text(ModelPricing.displayName(models[i].key),
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
            ),
            DpLabel('${Fmt.tokens(models[i].value.total)} · '
                '${Fmt.money(models[i].value.costFor(models[i].key), brl: settings.showBrl, rate: settings.usdToBrl)}'),
          ]),
          const SizedBox(height: 5),
          DpProgressBar(
            percent: total == 0 ? 0 : models[i].value.total / total * 100,
            color: colors[i % colors.length],
            height: 6,
          ),
          if (i != models.length - 1) const SizedBox(height: 10),
        ],
      ]),
    );
  }
}

class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({required this.usage, required this.settings});
  final ClaudeUsage usage;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final rows = [UsagePeriod.today, UsagePeriod.week, UsagePeriod.month];
    TextStyle head = TextStyle(fontSize: 11, color: p.textSecondary);
    return DpCard(
      title: 'Period comparison',
      icon: Icons.compare_arrows,
      child: Table(
        columnWidths: const {0: FlexColumnWidth(1.3), 1: FlexColumnWidth(), 2: FlexColumnWidth(), 3: FlexColumnWidth(0.8)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(children: [
            Text('Period', style: head),
            Text('Current', style: head, textAlign: TextAlign.right),
            Text('Previous', style: head, textAlign: TextAlign.right),
            Text('Δ', style: head, textAlign: TextAlign.right),
          ]),
          for (final r in rows)
            TableRow(children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Text(r.label, style: const TextStyle(fontSize: 13)),
              ),
              Text(
                '${Fmt.tokens(usage.of(r).total)}\n${Fmt.money(usage.costOf(r), brl: settings.showBrl, rate: settings.usdToBrl)}',
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12.5),
              ),
              Text(
                '${Fmt.tokens(usage.previousOf(r).total)}\n${Fmt.money(usage.costOf(r, previousPeriod: true), brl: settings.showBrl, rate: settings.usdToBrl)}',
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 12.5, color: p.textSecondary),
              ),
              Text(
                Fmt.delta(usage.of(r).total.toDouble(), usage.previousOf(r).total.toDouble()),
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: usage.of(r).total > usage.previousOf(r).total ? p.warning : p.success,
                ),
              ),
            ]),
        ],
      ),
    );
  }
}

class _SessionsCard extends StatelessWidget {
  const _SessionsCard({required this.sessions, required this.settings});
  final List<ClaudeSession> sessions;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    return DpCard(
      title: 'Sessions',
      icon: Icons.history,
      trailing: sessions.isEmpty ? null : DpLabel('${sessions.length}'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      child: sessions.isEmpty
          ? const EmptyHint(icon: Icons.history, title: 'No sessions reported yet')
          : Column(children: [
              for (final s in sessions)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _showDetails(context, s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                    child: Row(children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: s.active ? p.success : p.secondary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(s.project ?? s.id,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                              overflow: TextOverflow.ellipsis),
                          DpLabel('${Fmt.dayTime(s.startedAt)} · '
                              '${ModelPricing.displayName(s.model ?? settings.claudeModel)}'
                              '${s.active ? ' · active' : ''}'),
                        ]),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(Fmt.tokens(s.tokens.total), style: const TextStyle(fontWeight: FontWeight.w600)),
                        DpLabel(Fmt.money(s.cost(settings.claudeModel), brl: settings.showBrl, rate: settings.usdToBrl)),
                      ]),
                      Icon(Icons.chevron_right, size: 18, color: p.textSecondary),
                    ]),
                  ),
                ),
            ]),
    );
  }

  void _showDetails(BuildContext context, ClaudeSession s) {
    final p = context.dp;
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(child: Text(k, style: TextStyle(color: p.textSecondary))),
            Flexible(child: Text(v, textAlign: TextAlign.right)),
          ]),
        );
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(s.project ?? s.id, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 10),
            row('Session ID', s.id),
            row('Model', ModelPricing.displayName(s.model ?? settings.claudeModel)),
            row('Started', Fmt.dayTime(s.startedAt)),
            if (s.lastActivityAt != null) row('Last activity', Fmt.dayTime(s.lastActivityAt!)),
            row('Status', s.active ? 'Active' : 'Finished'),
            const Divider(),
            row('Input tokens', Fmt.tokens(s.tokens.input)),
            row('Output tokens', Fmt.tokens(s.tokens.output)),
            if (s.tokens.cacheRead > 0) row('Cache read', Fmt.tokens(s.tokens.cacheRead)),
            row('Estimated cost', '${Fmt.usd(s.cost(settings.claudeModel))} · ${Fmt.brl(s.cost(settings.claudeModel), settings.usdToBrl)}'),
            if (s.extra.isNotEmpty) ...[
              const Divider(),
              // Unknown fields from the agent are listed as-is.
              for (final e in s.extra.entries) row(e.key, '${e.value}'),
            ],
          ]),
        ),
      ),
    );
  }
}

class _SourceInfo extends ConsumerWidget {
  const _SourceInfo();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topics = ref.watch(settingsProvider.select((s) => s.mqtt.topics));
    final p = context.dp;
    return DpCard(
      title: 'Where this data will come from',
      icon: Icons.info_outline,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          'DeskPulse does not read your Claude account. A desktop agent on the PC '
          'will publish usage from sources it can read (for example Claude Code '
          'session logs) to these topics:',
          style: TextStyle(color: p.textSecondary, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        for (final t in topics.claude)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(t, style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: p.accent)),
          ),
      ]),
    );
  }
}
