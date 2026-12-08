import '../../core/config/model_pricing.dart';

/// Claude usage entities. In REAL mode these only exist once a source (the
/// desktop agent) publishes them; nothing here is fetched from Anthropic.

enum UsagePeriod {
  session('Session', 'session'),
  today('Today', 'today'),
  week('Week', 'week'),
  month('Month', 'month');

  const UsagePeriod(this.label, this.key);
  final String label;

  /// Key used in the JSON payloads.
  final String key;

  /// Label for the comparison period ("vs yesterday").
  String get previousLabel => switch (this) {
        UsagePeriod.session => 'previous session',
        UsagePeriod.today => 'yesterday',
        UsagePeriod.week => 'last week',
        UsagePeriod.month => 'last month',
      };
}

class TokenTotals {
  const TokenTotals({
    this.input = 0,
    this.output = 0,
    this.cacheRead = 0,
    this.costUsd,
  });

  static const zero = TokenTotals();

  final int input;
  final int output;
  final int cacheRead;

  /// Cost reported by the source. When null, the app estimates it.
  final double? costUsd;

  int get total => input + output;

  double inputShare() => total == 0 ? 0 : input / total;

  /// Reported cost, or an estimate for [model].
  double costFor(String model) =>
      costUsd ?? ModelPricing.of(model).cost(input, output);

  TokenTotals operator +(TokenTotals o) => TokenTotals(
        input: input + o.input,
        output: output + o.output,
        cacheRead: cacheRead + o.cacheRead,
        costUsd: (costUsd == null && o.costUsd == null)
            ? null
            : (costUsd ?? 0) + (o.costUsd ?? 0),
      );
}

class ClaudeUsage {
  const ClaudeUsage({
    required this.model,
    required this.current,
    this.previous = const {},
    this.byModel = const {},
    this.hourlyToday = const [],
  });

  /// Model currently in use (configurable fallback when the source omits it).
  final String model;
  final Map<UsagePeriod, TokenTotals> current;
  final Map<UsagePeriod, TokenTotals> previous;

  /// Per-period breakdown keyed by model id.
  final Map<UsagePeriod, Map<String, TokenTotals>> byModel;

  /// Token totals for each hour of today (index 0 = 00:00).
  final List<TokenTotals> hourlyToday;

  TokenTotals of(UsagePeriod p) => current[p] ?? TokenTotals.zero;
  TokenTotals previousOf(UsagePeriod p) => previous[p] ?? TokenTotals.zero;

  /// Cost for a period, summing per-model estimates when available.
  double costOf(UsagePeriod p, {bool previousPeriod = false}) {
    final totals = previousPeriod ? previousOf(p) : of(p);
    if (totals.costUsd != null) return totals.costUsd!;
    final models = previousPeriod ? null : byModel[p];
    if (models != null && models.isNotEmpty) {
      return models.entries.fold(0, (a, e) => a + e.value.costFor(e.key));
    }
    return totals.costFor(model);
  }
}

class ClaudeSession {
  const ClaudeSession({
    required this.id,
    required this.startedAt,
    required this.tokens,
    this.project,
    this.model,
    this.lastActivityAt,
    this.active = false,
    this.extra = const {},
  });

  final String id;
  final String? project;
  final String? model;
  final DateTime startedAt;
  final DateTime? lastActivityAt;
  final TokenTotals tokens;
  final bool active;

  /// Any additional fields the agent sends. Shown as key/value rows in the
  /// session details, so new fields appear without changing the UI.
  final Map<String, Object?> extra;

  double cost(String fallbackModel) => tokens.costFor(model ?? fallbackModel);
}

/// A plan usage window, like "Current session" or "Weekly - all models" in
/// the Claude desktop app.
class UsageWindow {
  const UsageWindow({
    required this.id,
    required this.label,
    required this.usedPercent,
    this.resetsAt,
  });

  final String id;
  final String label;
  final double usedPercent;
  final DateTime? resetsAt;
}

class ClaudeLimits {
  const ClaudeLimits({required this.windows, this.plan});

  final List<UsageWindow> windows;
  final String? plan;
}
