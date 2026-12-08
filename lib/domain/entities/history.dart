enum Aggregation { avg, sum }

/// Metrics stored in the local history database.
enum HistoryMetric {
  cpuUsage('cpu_usage', 'CPU', '%', Aggregation.avg),
  gpuUsage('gpu_usage', 'GPU', '%', Aggregation.avg),
  ramUsage('ram_usage', 'RAM', '%', Aggregation.avg),
  cpuTemp('cpu_temp', 'CPU temp', '°C', Aggregation.avg),
  gpuTemp('gpu_temp', 'GPU temp', '°C', Aggregation.avg),
  netDown('net_down', 'Download', 'MB/s', Aggregation.avg),
  netUp('net_up', 'Upload', 'MB/s', Aggregation.avg),

  /// Tokens consumed since the previous sample (summed over buckets).
  tokensIn('tokens_in', 'Input tokens', 'tok', Aggregation.sum),
  tokensOut('tokens_out', 'Output tokens', 'tok', Aggregation.sum),

  /// Cost in USD since the previous sample (summed; charted cumulatively).
  costUsd('cost_usd', 'Cost', 'USD', Aggregation.sum);

  const HistoryMetric(this.key, this.label, this.unit, this.aggregation);
  final String key;
  final String label;
  final String unit;
  final Aggregation aggregation;
}

enum HistoryRange {
  hour1('1h', Duration(hours: 1), Duration(minutes: 1)),
  hours6('6h', Duration(hours: 6), Duration(minutes: 5)),
  hours24('24h', Duration(hours: 24), Duration(minutes: 15)),
  days7('7d', Duration(days: 7), Duration(hours: 2)),
  days30('30d', Duration(days: 30), Duration(hours: 6));

  const HistoryRange(this.label, this.span, this.bucket);
  final String label;
  final Duration span;

  /// Width of one chart point.
  final Duration bucket;
}

class MetricPoint {
  const MetricPoint(this.time, this.value);
  final DateTime time;
  final double value;
}
