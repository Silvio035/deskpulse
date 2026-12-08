import 'dart:math';

import '../../core/config/model_pricing.dart';
import '../../domain/entities/history.dart';

class SeedRow {
  const SeedRow(this.time, this.values);
  final DateTime time;
  final Map<HistoryMetric, double> values;
}

/// Builds a plausible past for DEMO mode so the 7 and 30 day charts are not
/// empty on first launch. Work hours are busier than nights and weekends.
abstract final class DemoHistorySeeder {
  static Iterable<SeedRow> generate({
    required DateTime from,
    required DateTime to,
    required Duration step,
    int seed = 7,
  }) sync* {
    final rng = Random(seed);
    final price = ModelPricing.of(ModelPricing.defaultModel);
    var walk = 0.0;
    for (var t = from; t.isBefore(to); t = t.add(step)) {
      walk = (walk + (rng.nextDouble() - 0.5) * 6).clamp(-15, 15);
      final h = t.hour + t.minute / 60;
      final weekend = t.weekday >= DateTime.saturday;
      final day = (h >= 9 && h < 12.5) || (h >= 14 && h < 19.5);
      final evening = h >= 20 && h < 23.5;
      final activity = weekend ? (day ? 0.35 : 0.1) : (day ? 1.0 : (evening ? 0.45 : 0.06));

      final cpu = (6 + activity * 38 + walk + rng.nextDouble() * 10).clamp(2, 100).toDouble();
      final gpu = (3 + activity * 30 * (rng.nextDouble() < 0.15 ? 2.4 : 1) + walk * 0.5)
          .clamp(0, 100)
          .toDouble();
      final minutes = step.inSeconds / 60;
      final tokIn = activity < 0.2
          ? 0.0
          : (activity * 9000 * (0.5 + rng.nextDouble())) * minutes;
      final tokOut = tokIn * (0.16 + rng.nextDouble() * 0.12);

      yield SeedRow(t, {
        HistoryMetric.cpuUsage: cpu,
        HistoryMetric.gpuUsage: gpu,
        HistoryMetric.ramUsage: (38 + activity * 22 + walk * 0.4).clamp(20, 98).toDouble(),
        HistoryMetric.cpuTemp: 40 + cpu * 0.45 + rng.nextDouble() * 2,
        HistoryMetric.gpuTemp: 36 + gpu * 0.4 + rng.nextDouble() * 2,
        HistoryMetric.netDown: max(0.02, activity * 3 + (rng.nextDouble() < 0.05 ? 25 : 0) + rng.nextDouble()),
        HistoryMetric.netUp: max(0.01, activity * 0.5 + rng.nextDouble() * 0.2),
        HistoryMetric.tokensIn: tokIn.roundToDouble(),
        HistoryMetric.tokensOut: tokOut.roundToDouble(),
        HistoryMetric.costUsd: price.cost(tokIn.round(), tokOut.round()),
      });
    }
  }
}
