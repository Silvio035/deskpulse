/// Initial MQTT broker values.
///
/// They are injected at build time from a git-ignored `secrets.json` with
/// `--dart-define-from-file=secrets.json`, so the broker address and the
/// credentials never land in the repository. Without that file every value is
/// empty and the user types them once in Settings; after that they are kept in
/// secure storage on the phone.
///
/// See `secrets.example.json` for the expected keys.
abstract final class BrokerDefaults {
  static const host = String.fromEnvironment('DP_MQTT_HOST');
  static const port = int.fromEnvironment('DP_MQTT_PORT', defaultValue: 8883);
  static const username = String.fromEnvironment('DP_MQTT_USERNAME');
  static const password = String.fromEnvironment('DP_MQTT_PASSWORD');
  static const useTls = bool.fromEnvironment('DP_MQTT_TLS', defaultValue: true);
}
