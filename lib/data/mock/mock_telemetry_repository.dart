import 'dart:async';

import '../../domain/entities/connection_status.dart';
import '../../domain/entities/telemetry_snapshot.dart';
import '../../domain/repositories/telemetry_repository.dart';
import 'mock_telemetry_generator.dart';

/// DEMO data source: ticks the generator on a timer. No network involved.
class MockTelemetryRepository implements TelemetryRepository {
  MockTelemetryRepository({required Duration interval, required String model})
      : _interval = interval, // ignore: prefer_initializing_formals
        _generator = MockTelemetryGenerator(model: model) {
    // Produce a first frame right away so the dashboard is never empty.
    _current = _generator.tick(0.5, DateTime.now());
  }

  final Duration _interval;
  final MockTelemetryGenerator _generator;
  final _snapshots = StreamController<TelemetrySnapshot>.broadcast();
  final _status = StreamController<ConnectionStatus>.broadcast();
  Timer? _timer;
  late TelemetrySnapshot _current;
  ConnectionStatus _connection = ConnectionStatus.demo;

  @override
  bool get isSimulated => true;

  @override
  TelemetrySnapshot get current => _current;

  @override
  ConnectionStatus get status => _connection;

  @override
  Stream<TelemetrySnapshot> get snapshots => _snapshots.stream;

  @override
  Stream<ConnectionStatus> get statusChanges => _status.stream;

  @override
  Future<void> start() async {
    _timer?.cancel();
    _setStatus(ConnectionStatus.demo);
    final dt = _interval.inMilliseconds / 1000;
    _timer = Timer.periodic(_interval, (_) {
      _current = _generator.tick(dt, DateTime.now());
      if (!_snapshots.isClosed) _snapshots.add(_current);
    });
  }

  /// Pauses the simulation; the dashboard then shows the data as stale.
  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _setStatus(ConnectionStatus.disconnected);
  }

  void _setStatus(ConnectionStatus s) {
    _connection = s;
    if (!_status.isClosed) _status.add(s);
  }

  @override
  Future<void> dispose() async {
    _timer?.cancel();
    await _snapshots.close();
    await _status.close();
  }
}
