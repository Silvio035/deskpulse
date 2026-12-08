import '../entities/connection_status.dart';
import '../entities/telemetry_snapshot.dart';

/// Source of live telemetry. The screens only see this interface, so they do
/// not know whether data comes from the demo generator or from MQTT.
abstract interface class TelemetryRepository {
  /// True when the data is simulated (DEMO mode).
  bool get isSimulated;

  TelemetrySnapshot get current;
  ConnectionStatus get status;

  /// Emits whenever any section changes.
  Stream<TelemetrySnapshot> get snapshots;
  Stream<ConnectionStatus> get statusChanges;

  /// Starts producing data (connects to the broker in REAL mode).
  Future<void> start();

  /// Stops producing data (disconnects in REAL mode). Last values are kept.
  Future<void> stop();

  Future<void> dispose();
}
