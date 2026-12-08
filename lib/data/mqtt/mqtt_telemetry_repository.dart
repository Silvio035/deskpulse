import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;

import '../../domain/entities/app_settings.dart';
import '../../domain/entities/claude.dart';
import '../../domain/entities/connection_status.dart';
import '../../domain/entities/telemetry_snapshot.dart';
import '../../domain/repositories/telemetry_repository.dart';
import '../models/claude_json.dart';
import '../models/hardware_json.dart';
import '../models/json_utils.dart';
import 'mqtt_service.dart';

/// REAL data source: listens to the configured topics and keeps the last
/// valid value of each section. Invalid payloads are logged and ignored.
class MqttTelemetryRepository implements TelemetryRepository {
  MqttTelemetryRepository({required MqttSettings settings, required String fallbackModel})
      : _topics = settings.topics,
        _fallbackModel = fallbackModel, // ignore: prefer_initializing_formals
        _service = MqttService(settings) {
    _msgSub = _service.messages.listen(_handle);
    _statusSub = _service.statusChanges.listen((s) {
      if (!_statusCtrl.isClosed) _statusCtrl.add(s);
    });
  }

  final TopicConfig _topics;
  final String _fallbackModel;
  final MqttService _service;
  late final StreamSubscription<MqttTextMessage> _msgSub;
  late final StreamSubscription<ConnectionStatus> _statusSub;

  final _snapshotCtrl = StreamController<TelemetrySnapshot>.broadcast();
  final _statusCtrl = StreamController<ConnectionStatus>.broadcast();
  TelemetrySnapshot _current = TelemetrySnapshot.empty;

  /// Sessions are merged by id; the agent may send them one at a time.
  final Map<String, ClaudeSession> _sessions = {};

  /// Count of rejected payloads, shown in Settings for troubleshooting.
  int invalidPayloads = 0;

  @override
  bool get isSimulated => false;

  @override
  TelemetrySnapshot get current => _current;

  @override
  ConnectionStatus get status => _service.status;

  @override
  Stream<TelemetrySnapshot> get snapshots => _snapshotCtrl.stream;

  @override
  Stream<ConnectionStatus> get statusChanges => _statusCtrl.stream;

  @override
  Future<void> start() => _service.connect();

  @override
  Future<void> stop() => _service.disconnect();

  void _handle(MqttTextMessage m) {
    final now = DateTime.now();
    final t = m.topic;
    try {
      Object? decoded;
      try {
        decoded = jsonDecode(m.payload);
      } on FormatException {
        decoded = null;
      }
      Json obj() => asJson(decoded, 'payload');

      TelemetrySnapshot next;
      if (t == _topics.cpu) {
        next = _current.copyWith(cpu: HardwareJson.cpuFromJson(obj())).touch(TelemetrySection.cpu, now);
      } else if (t == _topics.gpu) {
        next = _current.copyWith(gpu: HardwareJson.gpuFromJson(obj())).touch(TelemetrySection.gpu, now);
      } else if (t == _topics.ram) {
        next = _current.copyWith(ram: HardwareJson.ramFromJson(obj())).touch(TelemetrySection.ram, now);
      } else if (t == _topics.storage) {
        next = _current
            .copyWith(storage: HardwareJson.storageFromJson(obj()))
            .touch(TelemetrySection.storage, now);
      } else if (t == _topics.network) {
        next = _current
            .copyWith(network: HardwareJson.networkFromJson(obj()))
            .touch(TelemetrySection.network, now);
      } else if (t == _topics.claudeUsage) {
        next = _current
            .copyWith(claudeUsage: ClaudeJson.usageFromJson(obj(), fallbackModel: _fallbackModel))
            .touch(TelemetrySection.claudeUsage, now);
      } else if (t == _topics.claudeSession) {
        for (final s in ClaudeJson.sessionsFromJson(obj())) {
          _sessions[s.id] = s;
        }
        final list = _sessions.values.toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
        if (list.length > 50) {
          for (final old in list.sublist(50)) {
            _sessions.remove(old.id);
          }
        }
        next = _current
            .copyWith(claudeSessions: List.unmodifiable(list.take(50)))
            .touch(TelemetrySection.claudeSessions, now);
      } else if (t == _topics.claudeLimits) {
        next = _current
            .copyWith(claudeLimits: ClaudeJson.limitsFromJson(obj()))
            .touch(TelemetrySection.claudeLimits, now);
      } else if (t == _topics.agentStatus) {
        next = _current
            .copyWith(agent: ClaudeJson.agentFromPayload(m.payload, decoded))
            .touch(TelemetrySection.agent, now);
      } else {
        return;
      }
      _current = next;
      if (!_snapshotCtrl.isClosed) _snapshotCtrl.add(next);
    } catch (e) {
      // Keep the last valid value; never let a bad payload reach the UI.
      invalidPayloads++;
      dev.log('Ignoring invalid payload on $t: $e', name: 'deskpulse.mqtt');
    }
  }

  @override
  Future<void> dispose() async {
    await _msgSub.cancel();
    await _statusSub.cancel();
    await _service.dispose();
    await _snapshotCtrl.close();
    await _statusCtrl.close();
  }
}
