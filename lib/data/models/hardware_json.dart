import '../../domain/entities/hardware.dart';
import 'json_utils.dart';

/// JSON codecs for the `<prefix>/pc/*` topics. Field names are documented in
/// `docs/mqtt-contract.md`; examples are in `agent/examples/`.
abstract final class HardwareJson {
  static CpuStats cpuFromJson(Json j) => CpuStats(
        usagePercent: clampPercent(reqDouble(j, 'usage')),
        temperatureC: optDouble(j, 'temp'),
        frequencyGhz: optDouble(j, 'freq_ghz'),
        cores: optInt(j, 'cores'),
        threads: optInt(j, 'threads'),
        name: optString(j, 'name'),
        perCore: (j['per_core'] is List)
            ? (j['per_core'] as List)
                .whereType<num>()
                .map((e) => clampPercent(e.toDouble()))
                .toList()
            : const [],
      );

  static Json cpuToJson(CpuStats c) => {
        'usage': c.usagePercent,
        'temp': c.temperatureC,
        'freq_ghz': c.frequencyGhz,
        'cores': c.cores,
        'threads': c.threads,
        'name': c.name,
        if (c.perCore.isNotEmpty) 'per_core': c.perCore,
      };

  static GpuStats gpuFromJson(Json j) => GpuStats(
        usagePercent: clampPercent(reqDouble(j, 'usage')),
        name: optString(j, 'name'),
        temperatureC: optDouble(j, 'temp'),
        vramUsedGb: optDouble(j, 'vram_used_gb'),
        vramTotalGb: optDouble(j, 'vram_total_gb'),
        clockMhz: optDouble(j, 'clock_mhz'),
        powerW: optDouble(j, 'power_w'),
      );

  static Json gpuToJson(GpuStats g) => {
        'usage': g.usagePercent,
        'name': g.name,
        'temp': g.temperatureC,
        'vram_used_gb': g.vramUsedGb,
        'vram_total_gb': g.vramTotalGb,
        'clock_mhz': g.clockMhz,
        'power_w': g.powerW,
      };

  static RamStats ramFromJson(Json j) {
    final total = reqDouble(j, 'total_gb');
    if (total <= 0) throw PayloadException('total_gb must be > 0');
    return RamStats(usedGb: reqDouble(j, 'used_gb').clamp(0, total), totalGb: total);
  }

  static Json ramToJson(RamStats r) => {'used_gb': r.usedGb, 'total_gb': r.totalGb};

  static StorageStats storageFromJson(Json j) {
    final list = j['drives'];
    if (list is! List) throw PayloadException('drives is not a list');
    final drives = <DriveStats>[];
    for (final d in list) {
      final m = asJson(d, 'drive');
      final total = reqDouble(m, 'total_gb');
      drives.add(DriveStats(
        name: optString(m, 'name') ?? '?',
        label: optString(m, 'label'),
        usedGb: reqDouble(m, 'used_gb').clamp(0, total),
        totalGb: total,
      ));
    }
    return StorageStats(drives: drives);
  }

  static Json storageToJson(StorageStats s) => {
        'drives': [
          for (final d in s.drives)
            {'name': d.name, 'label': d.label, 'used_gb': d.usedGb, 'total_gb': d.totalGb},
        ],
      };

  static NetworkStats networkFromJson(Json j) => NetworkStats(
        downloadMBps: reqDouble(j, 'down_mb_s').clamp(0, double.infinity),
        uploadMBps: reqDouble(j, 'up_mb_s').clamp(0, double.infinity),
        sessionDownGb: optDouble(j, 'session_down_gb'),
        sessionUpGb: optDouble(j, 'session_up_gb'),
        interfaceName: optString(j, 'iface'),
      );

  static Json networkToJson(NetworkStats n) => {
        'down_mb_s': n.downloadMBps,
        'up_mb_s': n.uploadMBps,
        'session_down_gb': n.sessionDownGb,
        'session_up_gb': n.sessionUpGb,
        'iface': n.interfaceName,
      };
}
