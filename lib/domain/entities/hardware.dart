// Hardware telemetry entities. Optional fields are null when the source does
// not provide them; the UI shows "--" instead of inventing a value.

class CpuStats {
  const CpuStats({
    required this.usagePercent,
    this.temperatureC,
    this.frequencyGhz,
    this.cores,
    this.threads,
    this.name,
    this.perCore = const [],
  });

  final double usagePercent;
  final double? temperatureC;
  final double? frequencyGhz;
  final int? cores;
  final int? threads;
  final String? name;
  final List<double> perCore;
}

class GpuStats {
  const GpuStats({
    required this.usagePercent,
    this.name,
    this.temperatureC,
    this.vramUsedGb,
    this.vramTotalGb,
    this.clockMhz,
    this.powerW,
  });

  final double usagePercent;
  final String? name;
  final double? temperatureC;
  final double? vramUsedGb;
  final double? vramTotalGb;
  final double? clockMhz;
  final double? powerW;

  double? get vramPercent => (vramUsedGb != null && (vramTotalGb ?? 0) > 0)
      ? vramUsedGb! / vramTotalGb! * 100
      : null;
}

class RamStats {
  const RamStats({required this.usedGb, required this.totalGb});

  final double usedGb;
  final double totalGb;

  double get percent => totalGb > 0 ? usedGb / totalGb * 100 : 0;
  double get freeGb => (totalGb - usedGb).clamp(0, totalGb);
}

class DriveStats {
  const DriveStats({
    required this.name,
    required this.usedGb,
    required this.totalGb,
    this.label,
  });

  final String name;
  final String? label;
  final double usedGb;
  final double totalGb;

  double get freeGb => (totalGb - usedGb).clamp(0, totalGb);
  double get percent => totalGb > 0 ? usedGb / totalGb * 100 : 0;
}

class StorageStats {
  const StorageStats({required this.drives});

  final List<DriveStats> drives;

  double get usedGb => drives.fold(0, (a, d) => a + d.usedGb);
  double get totalGb => drives.fold(0, (a, d) => a + d.totalGb);
}

class NetworkStats {
  const NetworkStats({
    required this.downloadMBps,
    required this.uploadMBps,
    this.sessionDownGb,
    this.sessionUpGb,
    this.interfaceName,
  });

  /// Current speeds in megabytes per second.
  final double downloadMBps;
  final double uploadMBps;

  /// Traffic since the agent started, if known.
  final double? sessionDownGb;
  final double? sessionUpGb;
  final String? interfaceName;
}
