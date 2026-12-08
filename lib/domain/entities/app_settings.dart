import '../../core/config/app_config.dart';
import '../../core/config/broker_defaults.dart';
import '../../core/config/model_pricing.dart';
import '../../core/theme/app_colors.dart';

enum DataMode {
  demo('Demo'),
  real('Real');

  const DataMode(this.label);
  final String label;
}

enum Currency {
  brl('BRL'),
  usd('USD');

  const Currency(this.label);
  final String label;
}

/// Every MQTT topic the app listens to. Derived from a prefix by default
/// (`deskpulse/pc/cpu`, ...) but each one can be overridden.
class TopicConfig {
  const TopicConfig({
    required this.prefix,
    required this.cpu,
    required this.gpu,
    required this.ram,
    required this.storage,
    required this.network,
    required this.claudeUsage,
    required this.claudeSession,
    required this.claudeLimits,
    required this.agentStatus,
  });

  factory TopicConfig.fromPrefix(String prefix) => TopicConfig(
        prefix: prefix,
        cpu: '$prefix/pc/cpu',
        gpu: '$prefix/pc/gpu',
        ram: '$prefix/pc/ram',
        storage: '$prefix/pc/storage',
        network: '$prefix/pc/network',
        claudeUsage: '$prefix/claude/usage',
        claudeSession: '$prefix/claude/session',
        claudeLimits: '$prefix/claude/limits',
        agentStatus: '$prefix/agent/status',
      );

  final String prefix;
  final String cpu;
  final String gpu;
  final String ram;
  final String storage;
  final String network;
  final String claudeUsage;
  final String claudeSession;
  final String claudeLimits;
  final String agentStatus;

  List<String> get hardware => [cpu, gpu, ram, storage, network];
  List<String> get claude => [claudeUsage, claudeSession, claudeLimits];
  List<String> get all => [...hardware, ...claude, agentStatus];

  Map<String, String> toMap() => {
        'prefix': prefix,
        'cpu': cpu,
        'gpu': gpu,
        'ram': ram,
        'storage': storage,
        'network': network,
        'claudeUsage': claudeUsage,
        'claudeSession': claudeSession,
        'claudeLimits': claudeLimits,
        'agentStatus': agentStatus,
      };

  factory TopicConfig.fromMap(Map<String, dynamic> m) {
    final d = TopicConfig.fromPrefix(
        (m['prefix'] as String?)?.trim().isNotEmpty == true
            ? m['prefix'] as String
            : AppConfig.defaultTopicPrefix);
    String v(String k, String fallback) {
      final s = m[k];
      return s is String && s.trim().isNotEmpty ? s.trim() : fallback;
    }

    return TopicConfig(
      prefix: d.prefix,
      cpu: v('cpu', d.cpu),
      gpu: v('gpu', d.gpu),
      ram: v('ram', d.ram),
      storage: v('storage', d.storage),
      network: v('network', d.network),
      claudeUsage: v('claudeUsage', d.claudeUsage),
      claudeSession: v('claudeSession', d.claudeSession),
      claudeLimits: v('claudeLimits', d.claudeLimits),
      agentStatus: v('agentStatus', d.agentStatus),
    );
  }
}

class MqttSettings {
  const MqttSettings({
    required this.host,
    required this.port,
    required this.useTls,
    required this.username,
    required this.password,
    required this.clientId,
    required this.topics,
    required this.staleAfterSeconds,
  });

  factory MqttSettings.defaults(String clientId) => MqttSettings(
        host: BrokerDefaults.host,
        port: BrokerDefaults.port,
        useTls: BrokerDefaults.useTls,
        username: BrokerDefaults.username,
        password: BrokerDefaults.password,
        clientId: clientId,
        topics: TopicConfig.fromPrefix(AppConfig.defaultTopicPrefix),
        staleAfterSeconds: AppConfig.defaultStaleAfterSeconds,
      );

  final String host;
  final int port;
  final bool useTls;
  final String username;
  final String password;
  final String clientId;
  final TopicConfig topics;
  final int staleAfterSeconds;

  bool get isConfigured => host.trim().isNotEmpty;

  MqttSettings copyWith({
    String? host,
    int? port,
    bool? useTls,
    String? username,
    String? password,
    String? clientId,
    TopicConfig? topics,
    int? staleAfterSeconds,
  }) {
    return MqttSettings(
      host: host ?? this.host,
      port: port ?? this.port,
      useTls: useTls ?? this.useTls,
      username: username ?? this.username,
      password: password ?? this.password,
      clientId: clientId ?? this.clientId,
      topics: topics ?? this.topics,
      staleAfterSeconds: staleAfterSeconds ?? this.staleAfterSeconds,
    );
  }
}

class AppSettings {
  const AppSettings({
    required this.mode,
    required this.currency,
    required this.usdToBrl,
    required this.updateIntervalMs,
    required this.keepScreenOn,
    required this.accent,
    required this.amoled,
    required this.claudeModel,
    required this.mqtt,
  });

  factory AppSettings.defaults(String clientId) => AppSettings(
        mode: DataMode.demo,
        currency: Currency.brl,
        usdToBrl: AppConfig.defaultUsdToBrl,
        updateIntervalMs: AppConfig.defaultUpdateIntervalMs,
        keepScreenOn: true,
        accent: AccentChoice.neonPurple,
        amoled: false,
        claudeModel: ModelPricing.defaultModel,
        mqtt: MqttSettings.defaults(clientId),
      );

  final DataMode mode;
  final Currency currency;
  final double usdToBrl;
  final int updateIntervalMs;
  final bool keepScreenOn;
  final AccentChoice accent;
  final bool amoled;
  final String claudeModel;
  final MqttSettings mqtt;

  bool get showBrl => currency == Currency.brl;

  AppSettings copyWith({
    DataMode? mode,
    Currency? currency,
    double? usdToBrl,
    int? updateIntervalMs,
    bool? keepScreenOn,
    AccentChoice? accent,
    bool? amoled,
    String? claudeModel,
    MqttSettings? mqtt,
  }) {
    return AppSettings(
      mode: mode ?? this.mode,
      currency: currency ?? this.currency,
      usdToBrl: usdToBrl ?? this.usdToBrl,
      updateIntervalMs: updateIntervalMs ?? this.updateIntervalMs,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      accent: accent ?? this.accent,
      amoled: amoled ?? this.amoled,
      claudeModel: claudeModel ?? this.claudeModel,
      mqtt: mqtt ?? this.mqtt,
    );
  }
}
