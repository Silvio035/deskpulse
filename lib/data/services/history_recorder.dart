import 'dart:async';

import '../../core/config/app_config.dart';
import '../../domain/entities/claude.dart';
import '../../domain/entities/history.dart';
import '../../domain/entities/telemetry_snapshot.dart';
import '../../domain/repositories/history_repository.dart';

/// Samples the live snapshot every few seconds into the history database and
/// rolls the samples up into per-minute rows.
///
/// Only fresh sections are recorded, so a disconnected PC leaves a gap in the
/// charts instead of a flat line of old values.
class HistoryRecorder {
  HistoryRecorder({
    required this.repository,
    required this.source,
    required this.staleAfter,
    required TelemetrySnapshot Function() read,
  }) : _read = read; // ignore: prefer_initializing_formals

  final HistoryRepository repository;
  final HistorySource source;
  final Duration staleAfter;
  final TelemetrySnapshot Function() _read;

  Timer? _timer;
  Timer? _pruneTimer;
  DateTime? _minute;
  final Map<HistoryMetric, double> _sum = {};
  final Map<HistoryMetric, int> _count = {};
  TokenTotals? _lastToday;
  double? _lastCost;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(AppConfig.historySampleEvery, (_) => _sample());
    _pruneTimer = Timer.periodic(const Duration(hours: 1), (_) => repository.prune());
  }

  Future<void> stop() async {
    _timer?.cancel();
    _pruneTimer?.cancel();
    await _flushMinute();
  }

  Future<void> _sample() async {
    final now = DateTime.now();
    final s = _read();
    bool fresh(TelemetrySection sec) {
      final t = s.receivedAt[sec];
      return t != null && now.difference(t) <= staleAfter;
    }

    final v = <HistoryMetric, double>{};
    if (s.cpu != null && fresh(TelemetrySection.cpu)) {
      v[HistoryMetric.cpuUsage] = s.cpu!.usagePercent;
      if (s.cpu!.temperatureC != null) v[HistoryMetric.cpuTemp] = s.cpu!.temperatureC!;
    }
    if (s.gpu != null && fresh(TelemetrySection.gpu)) {
      v[HistoryMetric.gpuUsage] = s.gpu!.usagePercent;
      if (s.gpu!.temperatureC != null) v[HistoryMetric.gpuTemp] = s.gpu!.temperatureC!;
    }
    if (s.ram != null && fresh(TelemetrySection.ram)) v[HistoryMetric.ramUsage] = s.ram!.percent;
    if (s.network != null && fresh(TelemetrySection.network)) {
      v[HistoryMetric.netDown] = s.network!.downloadMBps;
      v[HistoryMetric.netUp] = s.network!.uploadMBps;
    }

    final usage = s.claudeUsage;
    if (usage != null && fresh(TelemetrySection.claudeUsage)) {
      final today = usage.of(UsagePeriod.today);
      final cost = usage.costOf(UsagePeriod.today);
      final last = _lastToday;
      if (last != null) {
        // A drop means the day rolled over; count the new total from zero.
        final dIn = today.input >= last.input ? today.input - last.input : today.input;
        final dOut = today.output >= last.output ? today.output - last.output : today.output;
        final dCost = cost >= (_lastCost ?? 0) ? cost - (_lastCost ?? 0) : cost;
        v[HistoryMetric.tokensIn] = dIn.toDouble();
        v[HistoryMetric.tokensOut] = dOut.toDouble();
        v[HistoryMetric.costUsd] = dCost;
      }
      _lastToday = today;
      _lastCost = cost;
    }

    if (v.isEmpty) return;
    await repository.record(source, now, v);

    final minute = DateTime(now.year, now.month, now.day, now.hour, now.minute);
    if (_minute != null && minute != _minute) await _flushMinute();
    _minute = minute;
    for (final e in v.entries) {
      _sum[e.key] = (_sum[e.key] ?? 0) + e.value;
      _count[e.key] = (_count[e.key] ?? 0) + 1;
    }
  }

  Future<void> _flushMinute() async {
    final minute = _minute;
    if (minute == null || _sum.isEmpty) return;
    final rows = {
      for (final e in _sum.entries)
        e.key: e.key.aggregation == Aggregation.sum ? e.value : e.value / (_count[e.key] ?? 1),
    };
    _sum.clear();
    _count.clear();
    await repository.recordMinute(source, minute, rows);
  }
}
