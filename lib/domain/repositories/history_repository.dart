import '../entities/history.dart';

/// Where a sample came from. Demo and real history never mix.
enum HistorySource { demo, real }

abstract interface class HistoryRepository {
  Future<void> init();

  /// Stores one sample of several metrics taken at [time].
  Future<void> record(HistorySource source, DateTime time, Map<HistoryMetric, double> values);

  /// Stores per-minute aggregates used by the long ranges.
  Future<void> recordMinute(HistorySource source, DateTime minute, Map<HistoryMetric, double> values);

  /// Points of [metric] over [range], aggregated into [bucket] (defaults to
  /// the range's own bucket width).
  Future<List<MetricPoint>> query(
    HistorySource source,
    HistoryMetric metric,
    HistoryRange range, {
    Duration? bucket,
  });

  /// Fills the demo history so the long ranges have something to show.
  Future<void> seedDemoIfEmpty();

  /// Removes data past the retention windows.
  Future<void> prune();

  Future<void> clear(HistorySource source);
}
