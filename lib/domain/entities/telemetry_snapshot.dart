import 'claude.dart';
import 'hardware.dart';

/// Independent parts of the telemetry, each with its own "last received" time.
enum TelemetrySection { cpu, gpu, ram, storage, network, claudeUsage, claudeSessions, claudeLimits, agent }

enum AgentState { online, offline, simulated, unknown }

class AgentStatus {
  const AgentStatus({this.state = AgentState.unknown, this.hostname, this.version});

  final AgentState state;
  final String? hostname;
  final String? version;
}

/// The latest valid value of every section. A section stays at its last value
/// until a new valid message replaces it; invalid payloads never clear it.
class TelemetrySnapshot {
  const TelemetrySnapshot({
    this.cpu,
    this.gpu,
    this.ram,
    this.storage,
    this.network,
    this.claudeUsage,
    this.claudeSessions = const [],
    this.claudeLimits,
    this.agent = const AgentStatus(),
    this.receivedAt = const {},
  });

  static const empty = TelemetrySnapshot();

  final CpuStats? cpu;
  final GpuStats? gpu;
  final RamStats? ram;
  final StorageStats? storage;
  final NetworkStats? network;
  final ClaudeUsage? claudeUsage;
  final List<ClaudeSession> claudeSessions;
  final ClaudeLimits? claudeLimits;
  final AgentStatus agent;
  final Map<TelemetrySection, DateTime> receivedAt;

  /// Most recent message of any section.
  DateTime? get lastUpdate {
    DateTime? last;
    for (final t in receivedAt.values) {
      if (last == null || t.isAfter(last)) last = t;
    }
    return last;
  }

  bool get hasClaudeData =>
      claudeUsage != null || claudeLimits != null || claudeSessions.isNotEmpty;

  TelemetrySnapshot copyWith({
    CpuStats? cpu,
    GpuStats? gpu,
    RamStats? ram,
    StorageStats? storage,
    NetworkStats? network,
    ClaudeUsage? claudeUsage,
    List<ClaudeSession>? claudeSessions,
    ClaudeLimits? claudeLimits,
    AgentStatus? agent,
    Map<TelemetrySection, DateTime>? receivedAt,
  }) {
    return TelemetrySnapshot(
      cpu: cpu ?? this.cpu,
      gpu: gpu ?? this.gpu,
      ram: ram ?? this.ram,
      storage: storage ?? this.storage,
      network: network ?? this.network,
      claudeUsage: claudeUsage ?? this.claudeUsage,
      claudeSessions: claudeSessions ?? this.claudeSessions,
      claudeLimits: claudeLimits ?? this.claudeLimits,
      agent: agent ?? this.agent,
      receivedAt: receivedAt ?? this.receivedAt,
    );
  }

  /// Returns a copy with [section] marked as received at [at].
  TelemetrySnapshot touch(TelemetrySection section, DateTime at) =>
      copyWith(receivedAt: {...receivedAt, section: at});
}
