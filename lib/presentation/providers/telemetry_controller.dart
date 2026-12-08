import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../data/services/history_recorder.dart';
import '../../domain/entities/connection_status.dart';
import '../../domain/entities/history.dart';
import '../../domain/entities/telemetry_snapshot.dart';
import 'app_providers.dart';

class TelemetryState {
  const TelemetryState({
    required this.snapshot,
    required this.status,
    required this.simulated,
    required this.sparks,
    required this.staleAfter,
  });

  final TelemetrySnapshot snapshot;
  final ConnectionStatus status;
  final bool simulated;

  /// Recent values for the dashboard sparklines (oldest first).
  final Map<HistoryMetric, List<double>> sparks;
  final Duration staleAfter;

  List<double> spark(HistoryMetric m) => sparks[m] ?? const [];

  /// True when [section] has not been refreshed within [staleAfter], or the
  /// source is not producing data.
  bool isStale(TelemetrySection section, DateTime now) {
    if (!status.state.isLive) return true;
    final t = snapshot.receivedAt[section];
    return t == null || now.difference(t) > staleAfter;
  }

  /// True when nothing at all is fresh.
  bool allStale(DateTime now) {
    if (!status.state.isLive) return true;
    final last = snapshot.lastUpdate;
    return last == null || now.difference(last) > staleAfter;
  }
}

/// Bridges the active [TelemetryRepository] to the UI: holds the latest
/// snapshot and connection state, feeds the sparklines and the history.
class TelemetryController extends Notifier<TelemetryState> {
  final _sparks = <HistoryMetric, ListQueue<double>>{};

  @override
  TelemetryState build() {
    final repo = ref.watch(telemetryRepositoryProvider);
    final settings = ref.read(settingsProvider);
    final staleAfter = Duration(seconds: settings.mqtt.staleAfterSeconds);
    _sparks.clear();

    final snapSub = repo.snapshots.listen((s) => state = _with(snapshot: s));
    final statusSub = repo.statusChanges.listen((s) => state = _with(status: s));

    final recorder = HistoryRecorder(
      repository: ref.read(historyRepositoryProvider),
      source: historySourceOf(repo),
      staleAfter: staleAfter,
      read: () => repo.current,
    )..start();

    final sampler = Timer.periodic(
      Duration(milliseconds: settings.updateIntervalMs.clamp(500, 10000)),
      (_) => _sampleSparks(),
    );

    ref.onDispose(() {
      snapSub.cancel();
      statusSub.cancel();
      sampler.cancel();
      recorder.stop();
    });

    return TelemetryState(
      snapshot: repo.current,
      status: repo.status,
      simulated: repo.isSimulated,
      sparks: const {},
      staleAfter: staleAfter,
    );
  }

  TelemetryState _with({TelemetrySnapshot? snapshot, ConnectionStatus? status}) => TelemetryState(
        snapshot: snapshot ?? state.snapshot,
        status: status ?? state.status,
        simulated: state.simulated,
        sparks: state.sparks,
        staleAfter: state.staleAfter,
      );

  void _sampleSparks() {
    final now = DateTime.now();
    final st = state;
    final s = st.snapshot;
    void push(HistoryMetric m, TelemetrySection sec, double? v) {
      if (v == null || st.isStale(sec, now)) return;
      final q = _sparks.putIfAbsent(m, ListQueue.new);
      q.addLast(v);
      while (q.length > AppConfig.sparklinePoints) {
        q.removeFirst();
      }
    }

    push(HistoryMetric.cpuUsage, TelemetrySection.cpu, s.cpu?.usagePercent);
    push(HistoryMetric.cpuTemp, TelemetrySection.cpu, s.cpu?.temperatureC);
    push(HistoryMetric.gpuUsage, TelemetrySection.gpu, s.gpu?.usagePercent);
    push(HistoryMetric.gpuTemp, TelemetrySection.gpu, s.gpu?.temperatureC);
    push(HistoryMetric.ramUsage, TelemetrySection.ram, s.ram?.percent);
    push(HistoryMetric.netDown, TelemetrySection.network, s.network?.downloadMBps);
    push(HistoryMetric.netUp, TelemetrySection.network, s.network?.uploadMBps);

    state = TelemetryState(
      snapshot: st.snapshot,
      status: st.status,
      simulated: st.simulated,
      sparks: {for (final e in _sparks.entries) e.key: List.unmodifiable(e.value)},
      staleAfter: st.staleAfter,
    );
  }

  Future<void> connect() => ref.read(telemetryRepositoryProvider).start();
  Future<void> disconnect() => ref.read(telemetryRepositoryProvider).stop();
}

final telemetryProvider =
    NotifierProvider<TelemetryController, TelemetryState>(TelemetryController.new);
