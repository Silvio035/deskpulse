import 'dart:convert';
import 'dart:io';

import 'package:deskpulse/data/models/claude_json.dart';
import 'package:deskpulse/data/models/hardware_json.dart';
import 'package:deskpulse/data/models/json_utils.dart';
import 'package:deskpulse/data/mock/mock_telemetry_generator.dart';
import 'package:deskpulse/domain/entities/claude.dart';
import 'package:deskpulse/domain/entities/telemetry_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

Json _example(String name) =>
    jsonDecode(File('agent/examples/$name.json').readAsStringSync()) as Json;

void main() {
  group('example payloads in agent/examples parse', () {
    test('hardware', () {
      expect(HardwareJson.cpuFromJson(_example('cpu')).usagePercent, 42.5);
      expect(HardwareJson.gpuFromJson(_example('gpu')).vramPercent, closeTo(59.2, 0.1));
      expect(HardwareJson.ramFromJson(_example('ram')).percent, closeTo(57.5, 0.1));
      expect(HardwareJson.storageFromJson(_example('storage')).drives, hasLength(2));
      expect(HardwareJson.networkFromJson(_example('network')).downloadMBps, 24.8);
    });

    test('claude usage', () {
      final u = ClaudeJson.usageFromJson(_example('claude_usage'), fallbackModel: 'x');
      expect(u.model, 'claude-opus-5-5');
      expect(u.of(UsagePeriod.today).total, 1240000);
      // Reported cost wins over the estimate.
      expect(u.costOf(UsagePeriod.month), 189.2);
      // Today is estimated per model: Opus 690K/196K + Sonnet 278K/76K.
      expect(u.costOf(UsagePeriod.today), closeTo(0.69 * 4 + 0.196 * 20 + 0.278 * 2 + 0.076 * 10, 1e-9));
    });

    test('claude session keeps unknown fields', () {
      final s = ClaudeJson.sessionsFromJson(_example('claude_session')).single;
      expect(s.active, isTrue);
      expect(s.extra['tool_calls'], 214);
    });

    test('claude limits', () {
      final l = ClaudeJson.limitsFromJson(_example('claude_limits'));
      expect(l.windows.first.usedPercent, 34);
      expect(l.windows.first.resetsAt, isNotNull);
    });

    test('agent status as text or JSON', () {
      expect(ClaudeJson.agentFromPayload('offline', null).state, AgentState.offline);
      final j = _example('agent_status');
      expect(ClaudeJson.agentFromPayload(jsonEncode(j), j).hostname, 'SILVIO-PC');
    });
  });

  group('invalid payloads are rejected', () {
    test('missing required field', () {
      expect(() => HardwareJson.cpuFromJson({'temp': 50}), throwsA(isA<PayloadException>()));
      expect(() => HardwareJson.ramFromJson({'used_gb': 4, 'total_gb': 0}), throwsA(isA<PayloadException>()));
      expect(() => ClaudeJson.limitsFromJson({'windows': 'nope'}), throwsA(isA<PayloadException>()));
      expect(() => ClaudeJson.agentFromPayload('banana', null), throwsA(isA<PayloadException>()));
    });

    test('numbers as strings and out of range values are tolerated', () {
      final c = HardwareJson.cpuFromJson({'usage': '140', 'temp': '55.5'});
      expect(c.usagePercent, 100);
      expect(c.temperatureC, 55.5);
    });
  });

  test('round trip through toJson', () {
    final u = ClaudeJson.usageFromJson(_example('claude_usage'), fallbackModel: 'x');
    final again = ClaudeJson.usageFromJson(ClaudeJson.usageToJson(u), fallbackModel: 'x');
    expect(again.of(UsagePeriod.week).total, u.of(UsagePeriod.week).total);
  });

  test('mock generator stays within physical bounds', () {
    final g = MockTelemetryGenerator(model: 'claude-opus-5-5', seed: 1);
    var t = DateTime(2026, 12, 8, 10);
    TelemetrySnapshot? s;
    for (var i = 0; i < 2000; i++) {
      t = t.add(const Duration(seconds: 1));
      s = g.tick(1, t);
      expect(s.cpu!.usagePercent, inInclusiveRange(0, 100));
      expect(s.gpu!.usagePercent, inInclusiveRange(0, 100));
      expect(s.ram!.usedGb, lessThanOrEqualTo(s.ram!.totalGb));
      for (final w in s.claudeLimits!.windows) {
        expect(w.usedPercent, inInclusiveRange(0, 100));
      }
    }
    final u = s!.claudeUsage!;
    expect(u.of(UsagePeriod.week).total, greaterThanOrEqualTo(u.of(UsagePeriod.today).total));
    expect(u.of(UsagePeriod.month).total, greaterThanOrEqualTo(u.of(UsagePeriod.week).total));
  });
}
