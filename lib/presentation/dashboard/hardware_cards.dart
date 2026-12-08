import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/history.dart';
import '../../domain/entities/telemetry_snapshot.dart';
import '../providers/app_providers.dart';
import '../providers/telemetry_controller.dart';
import '../widgets/dp_card.dart';
import '../widgets/gauges.dart';
import '../widgets/sparkline.dart';

// Dashboard cards are kept compact so the whole dashboard fits on one phone
// screen: the key number large, a gauge or bar, and a small trend line.

const _pad = EdgeInsets.fromLTRB(12, 11, 12, 12);

/// Helper: is [section] stale right now?
bool _stale(WidgetRef ref, TelemetrySection section) {
  final t = ref.watch(telemetryProvider);
  final now = ref.watch(clockProvider).value ?? DateTime.now();
  return t.isStale(section, now);
}

class _Waiting extends StatelessWidget {
  const _Waiting();
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 40,
        child: Center(child: DpLabel('Waiting for data', color: context.dp.textSecondary)),
      );
}

/// Small value with a label under it, right aligned.
class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(value,
              maxLines: 1,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: color ?? context.dp.textPrimary)),
          Text(label, style: TextStyle(fontSize: 10.5, color: context.dp.textSecondary)),
        ],
      );
}

/// Shared layout of the CPU and GPU cards.
class _ProcessorCard extends StatelessWidget {
  const _ProcessorCard({
    required this.title,
    required this.icon,
    required this.trailing,
    required this.percent,
    required this.color,
    required this.statA,
    required this.statB,
    required this.spark,
    required this.dimmed,
  });

  final String title;
  final IconData icon;
  final String? trailing;
  final double? percent;
  final Color color;
  final Widget statA;
  final Widget statB;
  final List<double> spark;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return DpCard(
      title: title,
      icon: icon,
      padding: _pad,
      trailing: trailing == null ? null : DpLabel(trailing!),
      dimmed: dimmed,
      child: percent == null
          ? const _Waiting()
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                RingGauge(percent: percent, size: 62, stroke: 7, color: color),
                const Spacer(),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  statA,
                  const SizedBox(height: 4),
                  statB,
                ]),
              ]),
              const SizedBox(height: 6),
              Sparkline(values: spark, minY: 0, maxY: 100, height: 22, color: color),
            ]),
    );
  }
}

class CpuCard extends ConsumerWidget {
  const CpuCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(telemetryProvider);
    final cpu = t.snapshot.cpu;
    final p = context.dp;
    return _ProcessorCard(
      title: 'CPU',
      icon: Icons.memory,
      trailing: cpu?.cores == null ? null : '${cpu!.cores}C${cpu.threads != null ? '/${cpu.threads}T' : ''}',
      percent: cpu?.usagePercent,
      color: p.primary,
      statA: _Stat('Temp', Fmt.temp(cpu?.temperatureC),
          color: cpu?.temperatureC == null ? null : p.forTemp(cpu!.temperatureC!)),
      statB: _Stat('Clock', Fmt.ghz(cpu?.frequencyGhz)),
      spark: t.spark(HistoryMetric.cpuUsage),
      dimmed: _stale(ref, TelemetrySection.cpu),
    );
  }
}

class GpuCard extends ConsumerWidget {
  const GpuCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(telemetryProvider);
    final gpu = t.snapshot.gpu;
    final p = context.dp;
    final vram = gpu?.vramUsedGb == null
        ? '--'
        : '${gpu!.vramUsedGb!.toStringAsFixed(1)}/${gpu.vramTotalGb?.toStringAsFixed(0) ?? '?'}G';
    return _ProcessorCard(
      title: 'GPU',
      icon: Icons.developer_board,
      trailing: gpu?.clockMhz == null ? null : '${gpu!.clockMhz!.round()} MHz',
      percent: gpu?.usagePercent,
      color: p.accent,
      statA: _Stat('Temp', Fmt.temp(gpu?.temperatureC),
          color: gpu?.temperatureC == null ? null : p.forTemp(gpu!.temperatureC!)),
      statB: _Stat('VRAM', vram),
      spark: t.spark(HistoryMetric.gpuUsage),
      dimmed: _stale(ref, TelemetrySection.gpu),
    );
  }
}

/// One line: value, bar and percent.
class RamCard extends ConsumerWidget {
  const RamCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ram = ref.watch(telemetryProvider.select((t) => t.snapshot.ram));
    final p = context.dp;
    return DpCard(
      title: 'Memory',
      icon: Icons.view_agenda_outlined,
      padding: _pad,
      trailing: ram == null ? null : DpLabel('${Fmt.gb(ram.freeGb)} free'),
      dimmed: _stale(ref, TelemetrySection.ram),
      child: ram == null
          ? const _Waiting()
          : Row(children: [
              BigValue(ram.usedGb.toStringAsFixed(1), unit: '/ ${ram.totalGb.toStringAsFixed(0)} GB', size: 20),
              const SizedBox(width: 12),
              Expanded(child: DpProgressBar(percent: ram.percent)),
              const SizedBox(width: 10),
              Text(Fmt.percent(ram.percent),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.forLoad(ram.percent))),
            ]),
    );
  }
}

/// One line per drive: letter, bar, percent. Sizes are in the drive's tooltip.
class StorageCard extends ConsumerWidget {
  const StorageCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storage = ref.watch(telemetryProvider.select((t) => t.snapshot.storage));
    final p = context.dp;
    return DpCard(
      title: 'Storage',
      icon: Icons.storage_rounded,
      padding: _pad,
      dimmed: _stale(ref, TelemetrySection.storage),
      child: storage == null || storage.drives.isEmpty
          ? const _Waiting()
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final d in storage.drives.take(4))
                Tooltip(
                  message: '${d.label ?? d.name}: ${Fmt.gb(d.usedGb, digits: 0)} / '
                      '${Fmt.gb(d.totalGb, digits: 0)}, ${Fmt.gb(d.freeGb, digits: 0)} free',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      SizedBox(
                        width: 26,
                        child: Text(d.name,
                            maxLines: 1,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ),
                      Expanded(child: DpProgressBar(percent: d.percent, height: 6)),
                      SizedBox(
                        width: 38,
                        child: Text('${d.percent.round()}%',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 12, color: p.textSecondary)),
                      ),
                    ]),
                  ),
                ),
            ]),
    );
  }
}

class NetworkCard extends ConsumerWidget {
  const NetworkCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(telemetryProvider);
    final net = t.snapshot.network;
    final p = context.dp;
    Widget line(IconData icon, Color color, String value) => Row(children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 4),
          Expanded(
            child: Text(value,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false),
          ),
        ]);
    return DpCard(
      title: 'Network',
      icon: Icons.swap_vert_rounded,
      padding: _pad,
      dimmed: _stale(ref, TelemetrySection.network),
      child: net == null
          ? const _Waiting()
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              line(Icons.south_rounded, p.accent, Fmt.speed(net.downloadMBps)),
              const SizedBox(height: 2),
              line(Icons.north_rounded, p.secondary, Fmt.speed(net.uploadMBps)),
              const SizedBox(height: 6),
              Sparkline(values: t.spark(HistoryMetric.netDown), color: p.accent, minY: 0, height: 22),
            ]),
    );
  }
}
