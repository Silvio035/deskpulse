import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/broker_defaults.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/entities/app_settings.dart';

/// Persists [AppSettings]. Username and password go to the Android keystore
/// backed secure storage; everything else goes to shared preferences.
class SettingsStore {
  SettingsStore({SharedPreferencesAsync? prefs, FlutterSecureStorage? secure})
      : _prefs = prefs ?? SharedPreferencesAsync(),
        _secure = secure ?? const FlutterSecureStorage();

  final SharedPreferencesAsync _prefs;
  final FlutterSecureStorage _secure;

  static const _kSettings = 'settings.v1';
  static const _kClientId = 'mqtt.clientId';
  static const _kUser = 'mqtt.username';
  static const _kPass = 'mqtt.password';

  Future<String?> _readSecure(String key) async {
    try {
      return await _secure.read(key: key);
    } catch (e) {
      dev.log('Secure storage read failed for $key', name: 'deskpulse.settings');
      return null;
    }
  }

  Future<void> _writeSecure(String key, String value) async {
    try {
      await _secure.write(key: key, value: value);
    } catch (e) {
      dev.log('Secure storage write failed for $key', name: 'deskpulse.settings');
    }
  }

  Future<String> _clientId() async {
    final existing = await _prefs.getString(_kClientId);
    if (existing != null && existing.isNotEmpty) return existing;
    final r = Random.secure();
    final id = 'deskpulse-${List.generate(6, (_) => r.nextInt(16).toRadixString(16)).join()}';
    await _prefs.setString(_kClientId, id);
    return id;
  }

  Future<AppSettings> load() async {
    final clientId = await _clientId();
    final defaults = AppSettings.defaults(clientId);
    final raw = await _prefs.getString(_kSettings);
    final user = await _readSecure(_kUser);
    final pass = await _readSecure(_kPass);

    if (raw == null) {
      return defaults;
    }
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final m = (j['mqtt'] as Map?)?.cast<String, dynamic>() ?? const {};
      T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
          values.where((v) => v.name == name).firstOrNull ?? fallback;

      return AppSettings(
        mode: pick(DataMode.values, j['mode'], defaults.mode),
        currency: pick(Currency.values, j['currency'], defaults.currency),
        usdToBrl: (j['usdToBrl'] as num?)?.toDouble() ?? defaults.usdToBrl,
        updateIntervalMs: (j['updateIntervalMs'] as num?)?.toInt() ?? defaults.updateIntervalMs,
        keepScreenOn: j['keepScreenOn'] as bool? ?? defaults.keepScreenOn,
        accent: pick(AccentChoice.values, j['accent'], defaults.accent),
        amoled: j['amoled'] as bool? ?? defaults.amoled,
        claudeModel: j['claudeModel'] as String? ?? defaults.claudeModel,
        mqtt: MqttSettings(
          host: m['host'] as String? ?? BrokerDefaults.host,
          port: (m['port'] as num?)?.toInt() ?? BrokerDefaults.port,
          useTls: m['useTls'] as bool? ?? BrokerDefaults.useTls,
          username: user ?? BrokerDefaults.username,
          password: pass ?? BrokerDefaults.password,
          clientId: m['clientId'] as String? ?? clientId,
          topics: TopicConfig.fromMap((m['topics'] as Map?)?.cast<String, dynamic>() ?? const {}),
          staleAfterSeconds:
              (m['staleAfterSeconds'] as num?)?.toInt() ?? defaults.mqtt.staleAfterSeconds,
        ),
      );
    } catch (e) {
      dev.log('Settings were unreadable, using defaults', name: 'deskpulse.settings');
      return defaults;
    }
  }

  Future<void> save(AppSettings s) async {
    final j = {
      'mode': s.mode.name,
      'currency': s.currency.name,
      'usdToBrl': s.usdToBrl,
      'updateIntervalMs': s.updateIntervalMs,
      'keepScreenOn': s.keepScreenOn,
      'accent': s.accent.name,
      'amoled': s.amoled,
      'claudeModel': s.claudeModel,
      'mqtt': {
        'host': s.mqtt.host,
        'port': s.mqtt.port,
        'useTls': s.mqtt.useTls,
        'clientId': s.mqtt.clientId,
        'topics': s.mqtt.topics.toMap(),
        'staleAfterSeconds': s.mqtt.staleAfterSeconds,
      },
    };
    await _prefs.setString(_kSettings, jsonEncode(j));
    await _writeSecure(_kUser, s.mqtt.username);
    await _writeSecure(_kPass, s.mqtt.password);
  }
}
