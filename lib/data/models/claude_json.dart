import '../../domain/entities/claude.dart';
import '../../domain/entities/telemetry_snapshot.dart';
import 'json_utils.dart';

/// JSON codecs for the `<prefix>/claude/*` and `<prefix>/agent/status` topics.
abstract final class ClaudeJson {
  static TokenTotals totalsFromJson(Object? v) {
    if (v == null) return TokenTotals.zero;
    final j = asJson(v, 'token totals');
    return TokenTotals(
      input: reqInt(j, 'input'),
      output: reqInt(j, 'output'),
      cacheRead: optInt(j, 'cache_read') ?? 0,
      costUsd: optDouble(j, 'cost_usd'),
    );
  }

  static Json totalsToJson(TokenTotals t) => {
        'input': t.input,
        'output': t.output,
        if (t.cacheRead > 0) 'cache_read': t.cacheRead,
        if (t.costUsd != null) 'cost_usd': t.costUsd,
      };

  static Map<UsagePeriod, TokenTotals> _periods(Object? v) {
    if (v == null) return const {};
    final j = asJson(v, 'periods');
    return {
      for (final p in UsagePeriod.values)
        if (j[p.key] != null) p: totalsFromJson(j[p.key]),
    };
  }

  /// [fallbackModel] is the model configured in Settings, used when the
  /// payload does not name one.
  static ClaudeUsage usageFromJson(Json j, {required String fallbackModel}) {
    final current = _periods(j['periods']);
    if (current.isEmpty) throw PayloadException('usage has no periods');

    final byModel = <UsagePeriod, Map<String, TokenTotals>>{};
    final bm = j['by_model'];
    if (bm != null) {
      final m = asJson(bm, 'by_model');
      for (final p in UsagePeriod.values) {
        final models = m[p.key];
        if (models == null) continue;
        byModel[p] = asJson(models, 'by_model.${p.key}')
            .map((model, totals) => MapEntry(model, totalsFromJson(totals)));
      }
    }

    final hourly = j['hourly_today'];
    return ClaudeUsage(
      model: optString(j, 'model') ?? fallbackModel,
      current: current,
      previous: _periods(j['previous']),
      byModel: byModel,
      hourlyToday: hourly is List ? hourly.map(totalsFromJson).toList() : const [],
    );
  }

  static Json usageToJson(ClaudeUsage u) => {
        'model': u.model,
        'periods': {for (final e in u.current.entries) e.key.key: totalsToJson(e.value)},
        'previous': {for (final e in u.previous.entries) e.key.key: totalsToJson(e.value)},
        'by_model': {
          for (final e in u.byModel.entries)
            e.key.key: {for (final m in e.value.entries) m.key: totalsToJson(m.value)},
        },
        'hourly_today': u.hourlyToday.map(totalsToJson).toList(),
      };

  static const _known = {
    'id', 'project', 'model', 'started_at', 'last_activity_at', 'active',
    'input', 'output', 'cache_read', 'cost_usd', 'ts',
  };

  static ClaudeSession sessionFromJson(Json j) {
    final id = optString(j, 'id') ?? (throw PayloadException('session without id'));
    return ClaudeSession(
      id: id,
      project: optString(j, 'project'),
      model: optString(j, 'model'),
      startedAt: optTime(j, 'started_at') ?? DateTime.now(),
      lastActivityAt: optTime(j, 'last_activity_at'),
      active: j['active'] == true,
      tokens: TokenTotals(
        input: reqInt(j, 'input'),
        output: reqInt(j, 'output'),
        cacheRead: optInt(j, 'cache_read') ?? 0,
        costUsd: optDouble(j, 'cost_usd'),
      ),
      extra: {
        for (final e in j.entries)
          if (!_known.contains(e.key)) e.key: e.value,
      },
    );
  }

  static Json sessionToJson(ClaudeSession s) => {
        'id': s.id,
        'project': s.project,
        'model': s.model,
        'started_at': s.startedAt.toUtc().toIso8601String(),
        'last_activity_at': s.lastActivityAt?.toUtc().toIso8601String(),
        'active': s.active,
        ...totalsToJson(s.tokens),
        ...s.extra,
      };

  /// The session topic accepts one session object or `{"sessions": [...]}`.
  static List<ClaudeSession> sessionsFromJson(Json j) {
    final list = j['sessions'];
    if (list is List) return list.map((e) => sessionFromJson(asJson(e, 'session'))).toList();
    return [sessionFromJson(j)];
  }

  static ClaudeLimits limitsFromJson(Json j) {
    final list = j['windows'];
    if (list is! List) throw PayloadException('windows is not a list');
    return ClaudeLimits(
      plan: optString(j, 'plan'),
      windows: [
        for (final w in list)
          () {
            final m = asJson(w, 'window');
            return UsageWindow(
              id: optString(m, 'id') ?? optString(m, 'label') ?? '?',
              label: optString(m, 'label') ?? optString(m, 'id') ?? 'Usage',
              usedPercent: clampPercent(reqDouble(m, 'used_percent')),
              resetsAt: optTime(m, 'resets_at'),
            );
          }(),
      ],
    );
  }

  static Json limitsToJson(ClaudeLimits l) => {
        'plan': l.plan,
        'windows': [
          for (final w in l.windows)
            {
              'id': w.id,
              'label': w.label,
              'used_percent': w.usedPercent,
              'resets_at': w.resetsAt?.toUtc().toIso8601String(),
            },
        ],
      };

  /// Plain text (`online` / `offline` / `simulated`, like robotcell) or JSON.
  static AgentStatus agentFromPayload(String payload, Object? decoded) {
    AgentState parse(String? s) => switch (s?.toLowerCase().trim()) {
          'online' => AgentState.online,
          'offline' => AgentState.offline,
          'simulated' => AgentState.simulated,
          _ => AgentState.unknown,
        };
    if (decoded is Map) {
      final j = asJson(decoded, 'agent status');
      return AgentStatus(
        state: parse(optString(j, 'state')),
        hostname: optString(j, 'hostname'),
        version: optString(j, 'version'),
      );
    }
    final state = parse(payload);
    if (state == AgentState.unknown) throw PayloadException('unknown agent state');
    return AgentStatus(state: state);
  }
}
