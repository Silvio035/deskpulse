import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/history.dart';
import '../providers/app_providers.dart';
import '../widgets/status_widgets.dart';
import 'history_charts.dart';

class ChartsScreen extends ConsumerStatefulWidget {
  const ChartsScreen({super.key});

  @override
  ConsumerState<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends ConsumerState<ChartsScreen> {
  HistoryRange _range = HistoryRange.hours6;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    // New samples land every few seconds; reload the charts periodically.
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && TickerMode.valuesOf(context).enabled) {
        ref.read(historyRefreshProvider.notifier).bump();
      }
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  static String _avg(List<MetricPoint> l, String Function(double) f) =>
      l.isEmpty ? '--' : f(l.map((e) => e.value).reduce((a, b) => a + b) / l.length);

  static double _sum(List<MetricPoint> l) => l.fold(0, (a, e) => a + e.value);

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final settings = ref.watch(settingsProvider);
    final r = _range;
    String pct(double v) => '${v.round()}%';
    String deg(double v) => '${v.round()}°';
    String tok(double v) => Fmt.tokens(v);
    String money(double v) => Fmt.money(v, brl: settings.showBrl, rate: settings.usdToBrl);
    // Axis: no decimals once values are large, so labels stay short.
    String moneyAxis(double usd) {
      final v = settings.showBrl ? usd * settings.usdToBrl : usd;
      final sym = settings.showBrl ? r'R$' : r'$';
      return '$sym${v >= 10 ? v.round() : v.toStringAsFixed(1)}';
    }
    final dayBuckets = r.span > const Duration(hours: 24);

    final cards = <Widget>[
      LineHistoryCard(
        title: 'CPU and GPU usage',
        icon: Icons.memory,
        range: r,
        minY: 0,
        maxY: 100,
        format: pct,
        series: [Series(HistoryMetric.cpuUsage, p.primary), Series(HistoryMetric.gpuUsage, p.accent)],
        summary: (d) => 'avg ${_avg(d[0], pct)} · ${_avg(d[1], pct)}',
      ),
      LineHistoryCard(
        title: 'Memory',
        icon: Icons.view_agenda_outlined,
        range: r,
        minY: 0,
        maxY: 100,
        format: pct,
        series: [Series(HistoryMetric.ramUsage, p.secondary, label: 'RAM')],
        summary: (d) => 'avg ${_avg(d[0], pct)}',
      ),
      LineHistoryCard(
        title: 'Temperature',
        icon: Icons.thermostat,
        range: r,
        format: deg,
        series: [Series(HistoryMetric.cpuTemp, p.warning), Series(HistoryMetric.gpuTemp, p.error)],
        summary: (d) {
          final all = [...d[0], ...d[1]];
          return all.isEmpty ? '' : 'peak ${all.map((e) => e.value).reduce(max).round()}°C';
        },
      ),
      LineHistoryCard(
        title: 'Network',
        icon: Icons.swap_vert_rounded,
        range: r,
        format: (v) => v < 1 ? '${(v * 1000).round()}K' : '${v.toStringAsFixed(v < 10 ? 1 : 0)}M',
        series: [
          Series(HistoryMetric.netDown, p.accent, label: 'Download MB/s'),
          Series(HistoryMetric.netUp, p.secondary, label: 'Upload MB/s'),
        ],
      ),
      StackedBarHistoryCard(
        title: 'Tokens: input vs output',
        icon: Icons.auto_awesome,
        range: r,
        format: tok,
        bottom: Series(HistoryMetric.tokensIn, p.primary, label: 'Input'),
        top: Series(HistoryMetric.tokensOut, p.success, label: 'Output'),
        summary: (d) => '${tok(_sum(d[0]))} in · ${tok(_sum(d[1]))} out',
      ),
      StackedBarHistoryCard(
        title: dayBuckets ? 'Tokens per day' : 'Tokens per hour',
        icon: Icons.bar_chart_rounded,
        range: r,
        bucket: dayBuckets ? const Duration(days: 1) : const Duration(hours: 1),
        format: tok,
        bottom: Series(HistoryMetric.tokensIn, p.secondary, label: 'Input'),
        top: Series(HistoryMetric.tokensOut, p.accent, label: 'Output'),
        summary: (d) => 'total ${tok(_sum(d[0]) + _sum(d[1]))}',
      ),
      LineHistoryCard(
        title: 'Estimated cost (cumulative)',
        icon: Icons.payments_outlined,
        range: r,
        cumulative: true,
        format: money,
        axisFormat: moneyAxis,
        series: [Series(HistoryMetric.costUsd, p.warning, label: 'Cost')],
        summary: (d) => money(_sum(d[0])),
      ),
    ];

    return LayoutBuilder(builder: (context, c) {
      final columns = c.maxWidth >= 720 ? 2 : 1;
      return CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(child: Text('Charts', style: Theme.of(context).textTheme.titleLarge)),
                  const ModeBadge(),
                  IconButton(
                    tooltip: 'Reload',
                    onPressed: () => ref.read(historyRefreshProvider.notifier).bump(),
                    icon: Icon(Icons.refresh, color: p.textSecondary, size: 20),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
            sliver: SliverToBoxAdapter(
              child: ChipSelector<HistoryRange>(
                values: HistoryRange.values,
                selected: _range,
                label: (v) => v.label,
                onSelected: (v) => setState(() => _range = v),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 268,
              ),
              itemCount: cards.length,
              itemBuilder: (_, i) => cards[i],
            ),
          ),
        ],
      );
    });
  }
}
