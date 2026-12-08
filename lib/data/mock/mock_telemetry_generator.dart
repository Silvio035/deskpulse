import 'dart:math';

import '../../core/config/model_pricing.dart';
import '../../domain/entities/claude.dart';
import '../../domain/entities/hardware.dart';
import '../../domain/entities/telemetry_snapshot.dart';

/// Load profile the simulated PC is in. The generator drifts towards the
/// profile's targets and switches profile every 30 s to 2 min.
enum MockScenario {
  idle(cpu: 6, gpu: 3, net: 0.15, tokensPerSec: 0),
  moderate(cpu: 32, gpu: 22, net: 2.5, tokensPerSec: 260),
  heavy(cpu: 78, gpu: 88, net: 14, tokensPerSec: 900);

  const MockScenario({required this.cpu, required this.gpu, required this.net, required this.tokensPerSec});
  final double cpu;
  final double gpu;
  final double net;

  /// Claude input tokens per second while in this profile.
  final double tokensPerSec;
}

/// Produces coherent, slowly varying fake telemetry for DEMO mode.
class MockTelemetryGenerator {
  MockTelemetryGenerator({required this.model, int? seed}) : _rng = Random(seed) {
    _initClaude(DateTime.now());
  }

  String model;
  final Random _rng;

  MockScenario scenario = MockScenario.moderate;
  double _scenarioLeft = 45;

  double _cpu = 20, _gpu = 12, _cpuTemp = 48, _gpuTemp = 42;
  double _ramUsed = 14.2, _vram = 3.1;
  double _down = 1, _up = 0.2, _sessionDown = 3.4, _sessionUp = 0.6;
  double _burst = 0;
  final _perCore = List<double>.filled(16, 10);

  // Claude counters.
  late Map<UsagePeriod, TokenTotals> _totals;
  late Map<UsagePeriod, TokenTotals> _previous;
  late Map<UsagePeriod, Map<String, TokenTotals>> _byModelBase;
  late List<TokenTotals> _hourly;
  late List<ClaudeSession> _sessions;
  late DateTime _windowStart;
  double _carryIn = 0, _carryOut = 0;

  static const _sessionCapTokens = 650e3;
  static const _weeklyCapTokens = 9e6;
  static const _opusWeeklyCapTokens = 6e6;

  double _noise(double amp) => (_rng.nextDouble() * 2 - 1) * amp;
  double _approach(double v, double target, double rate) => v + (target - v) * rate;

  /// Advances the simulation by [dt] seconds and returns the new snapshot.
  TelemetrySnapshot tick(double dt, DateTime now) {
    _scenarioLeft -= dt;
    if (_scenarioLeft <= 0) {
      final r = _rng.nextDouble();
      scenario = r < 0.3 ? MockScenario.idle : (r < 0.72 ? MockScenario.moderate : MockScenario.heavy);
      _scenarioLeft = 30 + _rng.nextDouble() * 90;
    }

    final k = (dt * 0.6).clamp(0.05, 1.0);
    _cpu = _approach(_cpu, scenario.cpu + _noise(scenario.cpu * 0.35 + 3), k).clamp(1, 100);
    _gpu = _approach(_gpu, scenario.gpu + _noise(scenario.gpu * 0.25 + 2), k).clamp(0, 100);
    _cpuTemp = _approach(_cpuTemp, 40 + _cpu * 0.48 + _noise(1.2), dt * 0.12);
    _gpuTemp = _approach(_gpuTemp, 36 + _gpu * 0.42 + _noise(1), dt * 0.08);
    _ramUsed = _approach(_ramUsed, 11 + _cpu * 0.13 + _noise(0.3), dt * 0.05).clamp(6, 31);
    _vram = _approach(_vram, 1.8 + _gpu * 0.085, dt * 0.1).clamp(0.5, 11.8);
    for (var i = 0; i < _perCore.length; i++) {
      _perCore[i] = _approach(_perCore[i], (_cpu + _noise(_cpu * 0.6 + 4)).clamp(0, 100), k);
    }

    if (_burst <= 0 && _rng.nextDouble() < 0.02 * dt) _burst = 3 + _rng.nextDouble() * 8;
    _burst = max(0, _burst - dt);
    final downTarget = scenario.net + (_burst > 0 ? 28 + _noise(8) : 0);
    _down = _approach(_down, max(0.02, downTarget + _noise(scenario.net * 0.4)), k);
    _up = _approach(_up, max(0.01, scenario.net * 0.18 + _noise(0.2)), k);
    _sessionDown += _down * dt / 1000;
    _sessionUp += _up * dt / 1000;

    _advanceClaude(dt, now);

    final at = {for (final s in TelemetrySection.values) s: now};
    return TelemetrySnapshot(
      cpu: CpuStats(
        usagePercent: _cpu,
        temperatureC: _cpuTemp,
        frequencyGhz: (3.8 + _cpu / 100 * 1.6 + _noise(0.05)).clamp(0.8, 5.6),
        cores: 8,
        threads: 16,
        name: 'AMD Ryzen 7 7700X',
        perCore: List.of(_perCore),
      ),
      gpu: GpuStats(
        usagePercent: _gpu,
        name: 'NVIDIA GeForce RTX 4070',
        temperatureC: _gpuTemp,
        vramUsedGb: _vram,
        vramTotalGb: 12,
        clockMhz: 900 + _gpu * 18 + _noise(25),
        powerW: 18 + _gpu * 1.9,
      ),
      ram: RamStats(usedGb: _ramUsed, totalGb: 32),
      storage: const StorageStats(drives: [
        DriveStats(name: 'C:', label: 'System', usedGb: 412, totalGb: 1000),
        DriveStats(name: 'D:', label: 'Projects', usedGb: 1610, totalGb: 2000),
        DriveStats(name: 'E:', label: 'Backup', usedGb: 2210, totalGb: 4000),
      ]),
      network: NetworkStats(
        downloadMBps: _down,
        uploadMBps: _up,
        sessionDownGb: _sessionDown,
        sessionUpGb: _sessionUp,
        interfaceName: 'Ethernet',
      ),
      claudeUsage: _usage(),
      claudeSessions: List.unmodifiable(_sessions),
      claudeLimits: _limits(now),
      agent: const AgentStatus(state: AgentState.simulated, hostname: 'DEMO-PC', version: 'demo'),
      receivedAt: at,
    );
  }

  // ---------------------------------------------------------------- Claude

  void _initClaude(DateTime now) {
    final hour = now.hour + now.minute / 60;
    // Work-hours weighted baseline for today.
    _hourly = List.generate(24, (h) {
      if (h >= now.hour) return TokenTotals.zero;
      final work = (h >= 9 && h <= 12) || (h >= 14 && h <= 19);
      final input = work ? 60000 + _rng.nextInt(140000) : (h >= 20 ? _rng.nextInt(40000) : 0);
      return TokenTotals(input: input, output: (input * (0.18 + _rng.nextDouble() * 0.1)).round());
    });
    final today = _hourly.fold(TokenTotals.zero, (a, b) => a + b);
    // A typical full working day, used to build the longer periods.
    final typical = TokenTotals(
      input: 1100000 + _rng.nextInt(400000),
      output: 260000 + _rng.nextInt(80000),
    );
    final weekday = now.weekday; // 1 = Monday
    final week = today + _scaled(typical, (weekday - 1) * 0.85 + hour / 96);
    final month = week + _scaled(typical, (now.day - weekday).clamp(0, 31) * 0.7);

    _totals = {
      UsagePeriod.session: TokenTotals(input: 182000, output: 41000),
      UsagePeriod.today: today,
      UsagePeriod.week: week,
      UsagePeriod.month: month,
    };
    _previous = {
      UsagePeriod.session: const TokenTotals(input: 420000, output: 96000),
      UsagePeriod.today: _scaled(typical, 0.9 + _rng.nextDouble() * 0.3),
      UsagePeriod.week: _scaled(typical, 4.6 + _rng.nextDouble()),
      UsagePeriod.month: _scaled(typical, 19 + _rng.nextDouble() * 3),
    };
    // Other models' share stays fixed; the active model gets live growth.
    _byModelBase = {
      for (final p in UsagePeriod.values)
        p: {
          'claude-sonnet-5-5': _scaled(_totals[p]!, p == UsagePeriod.session ? 0 : 0.28),
          'claude-haiku-5-5': _scaled(_totals[p]!, p == UsagePeriod.session ? 0 : 0.04),
        },
    };

    _windowStart = now.subtract(Duration(minutes: 40 + _rng.nextInt(120)));
    final projects = ['deskpulse', 'robotcell-twin', 'fluxio-esp32', 'bolaburguer-app', 'curriculo'];
    _sessions = [
      for (var i = 0; i < projects.length; i++)
        () {
          final start = now.subtract(Duration(minutes: 25 + i * 170 + _rng.nextInt(60)));
          final input = i == 0 ? 182000 : 150000 + _rng.nextInt(600000);
          return ClaudeSession(
            id: 'demo-${i + 1}',
            project: projects[i],
            model: i == 2 ? 'claude-sonnet-5-5' : model,
            startedAt: start,
            lastActivityAt: i == 0 ? now : start.add(Duration(minutes: 30 + _rng.nextInt(90))),
            active: i == 0,
            tokens: TokenTotals(
              input: input,
              output: (input * 0.22).round(),
              cacheRead: input * 3,
            ),
            extra: {'tool_calls': 40 + _rng.nextInt(300), 'source': 'demo'},
          );
        }(),
    ];
  }

  TokenTotals _scaled(TokenTotals t, double f) =>
      TokenTotals(input: (t.input * f).round(), output: (t.output * f).round());

  void _advanceClaude(double dt, DateTime now) {
    final rate = scenario.tokensPerSec * (0.6 + _rng.nextDouble() * 0.8);
    _carryIn += rate * dt;
    _carryOut += rate * dt * (0.16 + _rng.nextDouble() * 0.12);
    final dIn = _carryIn.floor();
    final dOut = _carryOut.floor();
    _carryIn -= dIn;
    _carryOut -= dOut;

    // Session window of 5 hours, as in the Claude plans.
    if (now.difference(_windowStart) >= const Duration(hours: 5)) {
      _windowStart = now;
      _previous[UsagePeriod.session] = _totals[UsagePeriod.session]!;
      _totals[UsagePeriod.session] = TokenTotals.zero;
    }
    if (dIn == 0 && dOut == 0) return;

    final delta = TokenTotals(input: dIn, output: dOut);
    for (final p in UsagePeriod.values) {
      _totals[p] = _totals[p]! + delta;
    }
    final h = now.hour;
    _hourly[h] = _hourly[h] + delta;

    final s = _sessions.first;
    _sessions[0] = ClaudeSession(
      id: s.id,
      project: s.project,
      model: model,
      startedAt: s.startedAt,
      lastActivityAt: now,
      active: true,
      tokens: TokenTotals(
        input: s.tokens.input + dIn,
        output: s.tokens.output + dOut,
        cacheRead: s.tokens.cacheRead + dIn * 3,
      ),
      extra: s.extra,
    );
  }

  ClaudeUsage _usage() {
    final byModel = <UsagePeriod, Map<String, TokenTotals>>{};
    for (final p in UsagePeriod.values) {
      final others = _byModelBase[p]!;
      final otherSum = others.values.fold(TokenTotals.zero, (a, b) => a + b);
      final total = _totals[p]!;
      byModel[p] = {
        model: TokenTotals(
          input: max(0, total.input - otherSum.input),
          output: max(0, total.output - otherSum.output),
        ),
        for (final e in others.entries)
          if (e.key != model && e.value.total > 0) e.key: e.value,
      };
    }
    return ClaudeUsage(
      model: model,
      current: Map.of(_totals),
      previous: Map.of(_previous),
      byModel: byModel,
      hourlyToday: List.of(_hourly),
    );
  }

  ClaudeLimits _limits(DateTime now) {
    // Weekly limits reset every Thursday at 09:00.
    var reset = DateTime(now.year, now.month, now.day, 9);
    while (reset.weekday != DateTime.thursday || !reset.isAfter(now)) {
      reset = reset.add(const Duration(days: 1));
    }
    final week = _totals[UsagePeriod.week]!;
    final opusWeek = (_usage().byModel[UsagePeriod.week]?['claude-opus-5-5']) ?? TokenTotals.zero;
    return ClaudeLimits(
      plan: 'Max (demo)',
      windows: [
        UsageWindow(
          id: 'session',
          label: 'Current session',
          usedPercent: (_totals[UsagePeriod.session]!.total / _sessionCapTokens * 100).clamp(0, 100),
          resetsAt: _windowStart.add(const Duration(hours: 5)),
        ),
        UsageWindow(
          id: 'weekly_all',
          label: 'Weekly · all models',
          usedPercent: (week.total / _weeklyCapTokens * 100).clamp(0, 100),
          resetsAt: reset,
        ),
        UsageWindow(
          id: 'weekly_opus',
          label: 'Weekly · ${ModelPricing.displayName('claude-opus-5-5')}',
          usedPercent: (opusWeek.total / _opusWeeklyCapTokens * 100).clamp(0, 100),
          resetsAt: reset,
        ),
      ],
    );
  }
}
