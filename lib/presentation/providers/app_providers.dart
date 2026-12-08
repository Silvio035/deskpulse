import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/mock/mock_telemetry_repository.dart';
import '../../data/mqtt/mqtt_telemetry_repository.dart';
import '../../data/repositories/sqlite_history_repository.dart';
import '../../data/services/settings_store.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/history.dart';
import '../../domain/repositories/history_repository.dart';
import '../../domain/repositories/telemetry_repository.dart';

final settingsStoreProvider = Provider<SettingsStore>((ref) => SettingsStore());

/// Settings loaded before the first frame; overridden in `main`.
final initialSettingsProvider = Provider<AppSettings>(
  (ref) => throw UnimplementedError('initialSettingsProvider must be overridden'),
);

final historyRepositoryProvider = Provider<HistoryRepository>((ref) => SqliteHistoryRepository());

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.read(initialSettingsProvider);

  Future<void> update(AppSettings Function(AppSettings) change) async {
    state = change(state);
    await ref.read(settingsStoreProvider).save(state);
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

/// The active data source. It is rebuilt only when the mode or the settings
/// it depends on change; screens never reference the concrete classes.
final telemetryRepositoryProvider = Provider<TelemetryRepository>((ref) {
  final mode = ref.watch(settingsProvider.select((s) => s.mode));
  final model = ref.watch(settingsProvider.select((s) => s.claudeModel));

  final TelemetryRepository repo;
  if (mode == DataMode.demo) {
    final interval = ref.watch(settingsProvider.select((s) => s.updateIntervalMs));
    repo = MockTelemetryRepository(interval: Duration(milliseconds: interval), model: model);
    unawaited(repo.start());
  } else {
    final mqtt = ref.watch(settingsProvider.select((s) => s.mqtt));
    repo = MqttTelemetryRepository(settings: mqtt, fallbackModel: model);
    if (mqtt.isConfigured) unawaited(repo.start());
  }
  ref.onDispose(repo.dispose);
  return repo;
});

HistorySource historySourceOf(TelemetryRepository repo) =>
    repo.isSimulated ? HistorySource.demo : HistorySource.real;

/// Ticks every second so "last update" labels and stale checks stay current.
final clockProvider = StreamProvider<DateTime>(
  (ref) => Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now()),
);

/// Bumped to force the history charts to reload.
class HistoryRefresh extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final historyRefreshProvider = NotifierProvider<HistoryRefresh, int>(HistoryRefresh.new);

/// Arguments of a history query: metric, range and optional bucket width.
typedef HistoryArgs = ({HistoryMetric metric, HistoryRange range, Duration? bucket});

final historyQueryProvider = FutureProvider.autoDispose.family<List<MetricPoint>, HistoryArgs>(
  (ref, args) async {
    ref.watch(historyRefreshProvider);
    final repo = ref.watch(telemetryRepositoryProvider);
    final history = ref.watch(historyRepositoryProvider);
    return history.query(historySourceOf(repo), args.metric, args.range, bucket: args.bucket);
  },
);
