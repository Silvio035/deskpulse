import 'package:mqtt_client/mqtt_client.dart';

import '../../domain/entities/app_settings.dart';
import 'mqtt_service.dart';

class ConnectionTestResult {
  const ConnectionTestResult(this.ok, this.message, this.elapsed);
  final bool ok;
  final String message;
  final Duration elapsed;
}

/// Opens a short-lived connection with a separate client id, so testing does
/// not drop the live connection.
abstract final class MqttConnectionTester {
  static Future<ConnectionTestResult> test(MqttSettings settings) async {
    if (!settings.isConfigured) {
      return const ConnectionTestResult(false, 'Set the broker address first.', Duration.zero);
    }
    final sw = Stopwatch()..start();
    final client = MqttService.buildClient(settings, clientIdSuffix: 'test');
    try {
      await client.connect(
        settings.username.isEmpty ? null : settings.username,
        settings.password.isEmpty ? null : settings.password,
      );
      final ok = client.connectionStatus?.state == MqttConnectionState.connected;
      return ConnectionTestResult(
        ok,
        ok ? 'Connected in ${sw.elapsedMilliseconds} ms' : 'Connection failed.',
        sw.elapsed,
      );
    } catch (e) {
      return ConnectionTestResult(false, MqttService.describeFailure(e, client), sw.elapsed);
    } finally {
      try {
        client.disconnect();
      } catch (_) {}
    }
  }
}
