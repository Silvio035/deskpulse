import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/history.dart';
import '../providers/app_providers.dart';
import '../widgets/dp_card.dart';
import '../widgets/status_widgets.dart';

class Series {
  const Series(this.metric, this.color, {this.label});
  final HistoryMetric metric;
  final Color color;
  final String? label;
  String get name => label ?? metric.label;
}

String _axisTime(DateTime t, HistoryRange r) =>
    r.span <= const Duration(hours: 24) ? DateFormat('HH:mm').format(t) : DateFormat('dd/MM').format(t);

String _tipTime(DateTime t, HistoryRange r) => r.span <= const Duration(hours: 24)
    ? DateFormat('HH:mm').format(t)
    : DateFormat('dd/MM HH:mm').format(t);

/// Y axis label: one line, shrunk to fit the reserved width.
Widget _yLabel(String text, TextStyle style) => SizedBox(
      width: _yReserved - 6,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text(text, style: style, maxLines: 1, softWrap: false),
      ),
    );

const double _yReserved = 46;

FlTitlesData _titles(DpPalette p, HistoryRange range, double minX, double maxX,
    String Function(double) yLabel) {
  final style = TextStyle(color: p.textSecondary, fontSize: 10);
  final span = maxX - minX;
  return FlTitlesData(
    topTitles: const AxisTitles(),
    rightTitles: const AxisTitles(),
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: _yReserved,
        getTitlesWidget: (v, meta) {
          if (v == meta.max || v == meta.min) return const SizedBox.shrink();
          return SideTitleWidget(meta: meta, space: 6, child: _yLabel(yLabel(v), style));
        },
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 22,
        interval: span > 0 ? span / 4 : 1,
        getTitlesWidget: (v, meta) {
          if (v == meta.max || v == meta.min) return const SizedBox.shrink();
          return SideTitleWidget(
            meta: meta,
            child: Text(_axisTime(DateTime.fromMillisecondsSinceEpoch(v.toInt()), range), style: style),
          );
        },
      ),
    ),
  );
}

FlGridData _grid(DpPalette p) => FlGridData(
      drawVerticalLine: false,
      getDrawingHorizontalLine: (_) => FlLine(color: p.cardBorder, strokeWidth: 1, dashArray: [3, 4]),
    );

class _Legend extends StatelessWidget {
  const _Legend(this.series);
  final List<Series> series;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 12,
        runSpacing: 4,
        children: [
          for (final s in series)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 3, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 5),
              DpLabel(s.name),
            ]),
        ],
      );
}

/// Loads every series, then hands the results to [builder].
class _SeriesLoader extends ConsumerWidget {
  const _SeriesLoader({
    required this.series,
    required this.range,
    required this.builder,
    required this.title,
    required this.icon,
    this.bucket,
  });

  final String title;
  final IconData icon;
  final List<Series> series;
  final HistoryRange range;
  final Duration? bucket;
  final Widget Function(List<List<MetricPoint>> data) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = [
      for (final s in series) ref.watch(historyQueryProvider((metric: s.metric, range: range, bucket: bucket))),
    ];
    Widget placeholder(Widget child) =>
        DpCard(title: title, icon: icon, child: SizedBox(height: 190, child: Center(child: child)));
    if (results.any((r) => r.hasError)) {
      return placeholder(const EmptyHint(icon: Icons.error_outline, title: 'Could not read the history'));
    }
    final data = [for (final r in results) r.value];
    if (data.any((d) => d == null)) {
      return placeholder(const CircularProgressIndicator(strokeWidth: 2));
    }
    final lists = data.cast<List<MetricPoint>>();
    if (lists.every((l) => l.isEmpty)) {
      return placeholder(const EmptyHint(
        icon: Icons.timeline,
        title: 'No history for this period',
        body: 'Samples are stored while the app receives data.',
      ));
    }
    return builder(lists);
  }
}

/// Time-series line chart card with touch tooltips.
class LineHistoryCard extends StatelessWidget {
  const LineHistoryCard({
    super.key,
    required this.title,
    required this.icon,
    required this.series,
    required this.range,
    required this.format,
    this.minY,
    this.maxY,
    this.cumulative = false,
    this.summary,
    this.axisFormat,
  });

  /// Shorter formatter for the Y axis (defaults to [format]).
  final String Function(double)? axisFormat;

  final String title;
  final IconData icon;
  final List<Series> series;
  final HistoryRange range;
  final String Function(double) format;
  final double? minY;
  final double? maxY;

  /// Plots the running total (used for cost).
  final bool cumulative;

  /// Text on the right of the header, computed from the loaded data.
  final String Function(List<List<MetricPoint>>)? summary;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    return _SeriesLoader(
      title: title,
      icon: icon,
      series: series,
      range: range,
      builder: (data) {
        final now = DateTime.now().millisecondsSinceEpoch.toDouble();
        final minX = now - range.span.inMilliseconds;
        final gap = range.bucket.inMilliseconds * 2.5;
        var lo = double.infinity, hi = -double.infinity;

        List<FlSpot> spots(List<MetricPoint> pts) {
          final out = <FlSpot>[];
          var acc = 0.0;
          double? lastX;
          for (final pt in pts) {
            final x = pt.time.millisecondsSinceEpoch.toDouble();
            final y = cumulative ? (acc += pt.value) : pt.value;
            if (lastX != null && x - lastX > gap && !cumulative) out.add(FlSpot.nullSpot);
            out.add(FlSpot(x, y));
            lo = min(lo, y);
            hi = max(hi, y);
            lastX = x;
          }
          return out;
        }

        final bars = <LineChartBarData>[
          for (var i = 0; i < series.length; i++)
            LineChartBarData(
              spots: spots(data[i]),
              isCurved: true,
              curveSmoothness: 0.2,
              preventCurveOverShooting: true,
              color: series[i].color,
              barWidth: 2,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [series[i].color.withValues(alpha: 0.25), series[i].color.withValues(alpha: 0)],
                ),
              ),
            ),
        ];
        if (!lo.isFinite) lo = 0;
        if (!hi.isFinite) hi = 1;
        final y0 = minY ?? max(0.0, lo - (hi - lo) * 0.1);
        var y1 = maxY ?? hi + (hi - lo) * 0.15;
        if (y1 <= y0) y1 = y0 + 1;

        return DpCard(
          title: title,
          icon: icon,
          trailing: summary == null ? null : DpLabel(summary!(data)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 170,
                child: LineChart(
                  LineChartData(
                    minX: minX,
                    maxX: now,
                    minY: y0,
                    maxY: y1,
                    clipData: const FlClipData.all(),
                    lineBarsData: bars,
                    gridData: _grid(p),
                    borderData: FlBorderData(show: false),
                    titlesData: _titles(p, range, minX, now, axisFormat ?? format),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipColor: (_) => p.surface,
                        tooltipBorder: BorderSide(color: p.secondary),
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipItems: (spots) => [
                          for (final s in spots)
                            LineTooltipItem(
                              '${s == spots.first ? '${_tipTime(DateTime.fromMillisecondsSinceEpoch(s.x.toInt()), range)}\n' : ''}'
                              '${series[s.barIndex].name}: ${format(s.y)}',
                              TextStyle(color: series[s.barIndex].color, fontSize: 11.5, fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                      getTouchedSpotIndicator: (bar, idx) => [
                        for (final _ in idx)
                          TouchedSpotIndicatorData(
                            FlLine(color: p.textSecondary, strokeWidth: 1, dashArray: [2, 3]),
                            FlDotData(
                              getDotPainter: (s, _, b, _) => FlDotCirclePainter(
                                radius: 3.5,
                                color: b.color ?? p.primary,
                                strokeColor: p.background,
                                strokeWidth: 1.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  duration: const Duration(milliseconds: 400),
                ),
              ),
              const SizedBox(height: 6),
              _Legend(series),
            ],
          ),
        );
      },
    );
  }
}

/// Stacked bar chart (input vs output tokens) per bucket.
class StackedBarHistoryCard extends StatelessWidget {
  const StackedBarHistoryCard({
    super.key,
    required this.title,
    required this.icon,
    required this.bottom,
    required this.top,
    required this.range,
    required this.format,
    this.bucket,
    this.summary,
    this.axisFormat,
  });

  final String Function(double)? axisFormat;

  final String title;
  final IconData icon;
  final Series bottom;
  final Series top;
  final HistoryRange range;
  final Duration? bucket;
  final String Function(double) format;
  final String Function(List<List<MetricPoint>>)? summary;

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    return _SeriesLoader(
      title: title,
      icon: icon,
      series: [bottom, top],
      range: range,
      bucket: bucket,
      builder: (data) {
        final byTime = <int, List<double>>{};
        for (var i = 0; i < 2; i++) {
          for (final pt in data[i]) {
            byTime.putIfAbsent(pt.time.millisecondsSinceEpoch, () => [0, 0])[i] = pt.value;
          }
        }
        final keys = byTime.keys.toList()..sort();
        final maxY = keys.fold<double>(0, (m, k) => max(m, byTime[k]![0] + byTime[k]![1]));
        final width = (240 / max(1, keys.length)).clamp(2.0, 14.0);

        return DpCard(
          title: title,
          icon: icon,
          trailing: summary == null ? null : DpLabel(summary!(data)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 170,
                child: BarChart(
                  BarChartData(
                    maxY: maxY <= 0 ? 1 : maxY * 1.12,
                    gridData: _grid(p),
                    borderData: FlBorderData(show: false),
                    alignment: BarChartAlignment.spaceBetween,
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: _yReserved,
                          getTitlesWidget: (v, meta) => v == meta.max
                              ? const SizedBox.shrink()
                              : SideTitleWidget(
                                  meta: meta,
                                  space: 6,
                                  child: _yLabel((axisFormat ?? format)(v), TextStyle(color: p.textSecondary, fontSize: 10)),
                                ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 22,
                          getTitlesWidget: (v, meta) {
                            final i = v.toInt();
                            final step = max(1, (keys.length / 4).ceil());
                            if (i % step != 0 || i >= keys.length) return const SizedBox.shrink();
                            final t = DateTime.fromMillisecondsSinceEpoch(keys[i]);
                            return SideTitleWidget(
                              meta: meta,
                              child: Text(_axisTime(t, range), style: TextStyle(color: p.textSecondary, fontSize: 10)),
                            );
                          },
                        ),
                      ),
                    ),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => p.surface,
                        tooltipBorder: BorderSide(color: p.secondary),
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipItem: (group, _, _, _) {
                          final v = byTime[keys[group.x]]!;
                          final t = DateTime.fromMillisecondsSinceEpoch(keys[group.x]);
                          return BarTooltipItem(
                            '${_tipTime(t, range)}\n',
                            TextStyle(color: p.textSecondary, fontSize: 11),
                            children: [
                              TextSpan(text: '${bottom.name}: ${format(v[0])}\n', style: TextStyle(color: bottom.color, fontWeight: FontWeight.w600)),
                              TextSpan(text: '${top.name}: ${format(v[1])}', style: TextStyle(color: top.color, fontWeight: FontWeight.w600)),
                            ],
                          );
                        },
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < keys.length; i++)
                        BarChartGroupData(x: i, barRods: [
                          BarChartRodData(
                            toY: byTime[keys[i]]![0] + byTime[keys[i]]![1],
                            width: width,
                            borderRadius: BorderRadius.vertical(top: Radius.circular(min(3, width / 2))),
                            rodStackItems: [
                              BarChartRodStackItem(0, byTime[keys[i]]![0], bottom.color),
                              BarChartRodStackItem(
                                byTime[keys[i]]![0],
                                byTime[keys[i]]![0] + byTime[keys[i]]![1],
                                top.color,
                              ),
                            ],
                          ),
                        ]),
                    ],
                  ),
                  duration: const Duration(milliseconds: 400),
                ),
              ),
              const SizedBox(height: 6),
              _Legend([bottom, top]),
            ],
          ),
        );
      },
    );
  }
}
