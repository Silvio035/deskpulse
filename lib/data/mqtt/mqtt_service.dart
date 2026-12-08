import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

import '../../domain/entities/app_settings.dart';
import '../../domain/entities/connection_status.dart';

class MqttTextMessage {
  const MqttTextMessage(this.topic, this.payload);
  final String topic;
  final String payload;
}

/// One reusable MQTT connection. It only subscribes: the phone never publishes,
/// so the dashboard cannot affect the PC (same rule as robotcell-twin).
///
/// Credentials are never logged; error messages only carry the broker reply.
class MqttService {
  MqttService(this._settings);

  final MqttSettings _settings;
  MqttServerClient? _client;
  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? _updates;
  Timer? _retry;
  bool _wanted = false;

  final _messages = StreamController<MqttTextMessage>.broadcast();
  final _status = StreamController<ConnectionStatus>.broadcast();
  ConnectionStatus _current = ConnectionStatus.disconnected;

  Stream<MqttTextMessage> get messages => _messages.stream;
  Stream<ConnectionStatus> get statusChanges => _status.stream;
  ConnectionStatus get status => _current;

  static const _retryDelay = Duration(seconds: 5);

  void _emit(ConnectionStatus s) {
    _current = s;
    if (!_status.isClosed) _status.add(s);
  }

  static MqttServerClient buildClient(MqttSettings s, {String? clientIdSuffix}) {
    final id = clientIdSuffix == null ? s.clientId : '${s.clientId}-$clientIdSuffix';
    final c = MqttServerClient.withPort(s.host.trim(), id, s.port)
      ..secure = s.useTls
      ..keepAlivePeriod = 15
      ..connectTimeoutPeriod = 10000
      ..disconnectOnNoResponsePeriod = 20
      ..logging(on: false);
    c.setProtocolV311();
    c.connectionMessage = MqttConnectMessage()
        .withClientIdentifier(id)
        .startClean();
    return c;
  }

  /// Maps a failed connection to a message without credentials.
  static String describeFailure(Object error, MqttServerClient client) {
    final code = client.connectionStatus?.returnCode;
    if (code == MqttConnectReturnCode.badUsernameOrPassword ||
        code == MqttConnectReturnCode.notAuthorized) {
      return 'Broker rejected the credentials.';
    }
    if (code == MqttConnectReturnCode.identifierRejected) {
      return 'Broker rejected the client ID.';
    }
    if (code == MqttConnectReturnCode.brokerUnavailable) {
      return 'Broker unavailable.';
    }
    final text = error.toString();
    if (text.contains('SocketException') || text.contains('Failed host lookup')) {
      return 'Cannot reach the broker. Check host, port and network.';
    }
    if (text.contains('HandshakeException')) return 'TLS handshake failed. Check the TLS option and port.';
    return 'Connection failed.';
  }

  static bool isAuthFailure(MqttServerClient client) {
    final code = client.connectionStatus?.returnCode;
    return code == MqttConnectReturnCode.badUsernameOrPassword ||
        code == MqttConnectReturnCode.notAuthorized;
  }

  Future<void> connect() async {
    _wanted = true;
    _retry?.cancel();
    if (!_settings.isConfigured) {
      _emit(const ConnectionStatus(LinkState.error, message: 'Set the broker address in Settings.'));
      return;
    }
    await _teardown();
    _emit(const ConnectionStatus(LinkState.connecting));

    final c = buildClient(_settings);
    c.autoReconnect = true;
    c.resubscribeOnAutoReconnect = true;
    c.onAutoReconnect = () => _emit(const ConnectionStatus(LinkState.reconnecting));
    c.onAutoReconnected = () => _emit(const ConnectionStatus(LinkState.connected));
    c.onDisconnected = () {
      if (_client == c && _wanted) {
        _emit(const ConnectionStatus(LinkState.reconnecting));
      }
    };
    _client = c;

    try {
      await c.connect(
        _settings.username.isEmpty ? null : _settings.username,
        _settings.password.isEmpty ? null : _settings.password,
      );
    } catch (e) {
      final msg = describeFailure(e, c);
      dev.log('MQTT connect failed: $msg', name: 'deskpulse.mqtt');
      final auth = isAuthFailure(c);
      await _teardown();
      _emit(ConnectionStatus(LinkState.error, message: msg));
      // Retrying with wrong credentials only spams the broker.
      if (_wanted && !auth) _retry = Timer(_retryDelay, connect);
      return;
    }

    if (c.connectionStatus?.state != MqttConnectionState.connected) {
      await _teardown();
      _emit(const ConnectionStatus(LinkState.error, message: 'Connection failed.'));
      if (_wanted) _retry = Timer(_retryDelay, connect);
      return;
    }

    for (final topic in _settings.topics.all.toSet()) {
      c.subscribe(topic, MqttQos.atLeastOnce);
    }
    _updates = c.updates?.listen(_onUpdates);
    _emit(const ConnectionStatus(LinkState.connected));
  }

  void _onUpdates(List<MqttReceivedMessage<MqttMessage>> batch) {
    for (final m in batch) {
      final msg = m.payload;
      if (msg is! MqttPublishMessage) continue;
      try {
        final text = utf8.decode(msg.payload.message, allowMalformed: true);
        _messages.add(MqttTextMessage(m.topic, text));
      } catch (e) {
        dev.log('Dropping undecodable payload on ${m.topic}', name: 'deskpulse.mqtt');
      }
    }
  }

  Future<void> disconnect() async {
    _wanted = false;
    _retry?.cancel();
    await _teardown();
    _emit(ConnectionStatus.disconnected);
  }

  Future<void> _teardown() async {
    await _updates?.cancel();
    _updates = null;
    final c = _client;
    _client = null;
    if (c != null) {
      c.autoReconnect = false;
      c.onDisconnected = null;
      try {
        c.disconnect();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    await disconnect();
    await _messages.close();
    await _status.close();
  }
}
