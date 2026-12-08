/// Static application constants. Anything the user can change at runtime lives
/// in `AppSettings` instead; this file holds the defaults and fixed limits.
abstract final class AppConfig {
  static const appName = 'DeskPulse';
  static const version = '1.0.0';

  /// Root of every MQTT topic, mirroring the `robotcell` prefix convention.
  static const defaultTopicPrefix = 'deskpulse';

  /// Data older than this is shown as stale (the agent publishes a heartbeat).
  static const defaultStaleAfterSeconds = 5;

  /// How often the demo generator ticks, and the UI sampling cadence.
  static const defaultUpdateIntervalMs = 1000;

  /// Points kept in memory for the dashboard sparklines.
  static const sparklinePoints = 60;

  /// How often a live sample is written to the local history database.
  static const historySampleEvery = Duration(seconds: 5);

  /// Raw samples are kept this long; older data only survives as minute averages.
  static const rawRetention = Duration(hours: 24);

  /// Minute aggregates are kept this long.
  static const minuteRetention = Duration(days: 31);

  static const defaultUsdToBrl = 5.50;

  static const defaultMqttPort = 8883;
}
