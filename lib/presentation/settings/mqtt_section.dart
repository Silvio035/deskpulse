import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../data/mqtt/mqtt_connection_tester.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/connection_status.dart';
import '../providers/app_providers.dart';
import '../providers/telemetry_controller.dart';
import '../widgets/status_widgets.dart';
import 'settings_widgets.dart';

/// Broker form with Connect / Disconnect / Test. The values are saved when
/// the user connects, tests or taps Save, and survive app restarts
/// (credentials in secure storage).
class MqttSection extends ConsumerStatefulWidget {
  const MqttSection({super.key});

  @override
  ConsumerState<MqttSection> createState() => _MqttSectionState();
}

class _MqttSectionState extends ConsumerState<MqttSection> {
  late final _host = TextEditingController();
  late final _port = TextEditingController();
  late final _user = TextEditingController();
  late final _pass = TextEditingController();
  late final _clientId = TextEditingController();
  bool _tls = true;
  bool _showPass = false;
  bool _testing = false;
  String? _testResult;
  bool? _testOk;

  @override
  void initState() {
    super.initState();
    _load(ref.read(settingsProvider).mqtt);
  }

  void _load(MqttSettings m) {
    _host.text = m.host;
    _port.text = '${m.port}';
    _user.text = m.username;
    _pass.text = m.password;
    _clientId.text = m.clientId;
    _tls = m.useTls;
  }

  @override
  void dispose() {
    for (final c in [_host, _port, _user, _pass, _clientId]) {
      c.dispose();
    }
    super.dispose();
  }

  MqttSettings _fromForm(MqttSettings base) => base.copyWith(
        host: _host.text.trim(),
        port: int.tryParse(_port.text.trim()) ?? base.port,
        useTls: _tls,
        username: _user.text.trim(),
        password: _pass.text,
        clientId: _clientId.text.trim().isEmpty ? base.clientId : _clientId.text.trim(),
      );

  bool _same(MqttSettings a, MqttSettings b) =>
      a.host == b.host &&
      a.port == b.port &&
      a.useTls == b.useTls &&
      a.username == b.username &&
      a.password == b.password &&
      a.clientId == b.clientId;

  String? _validate() {
    if (_host.text.trim().isEmpty) return 'Enter the broker address.';
    final port = int.tryParse(_port.text.trim());
    if (port == null || port < 1 || port > 65535) return 'Port must be between 1 and 65535.';
    return null;
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Saves the form; returns true when the MQTT settings actually changed.
  Future<bool> _save() async {
    final current = ref.read(settingsProvider);
    final next = _fromForm(current.mqtt);
    if (_same(current.mqtt, next)) return false;
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(mqtt: next));
    return true;
  }

  Future<void> _connect() async {
    final err = _validate();
    if (err != null) return _snack(err);
    final changed = await _save();
    final s = ref.read(settingsProvider);
    if (s.mode != DataMode.real) {
      // Switching mode rebuilds the data source, which connects by itself.
      await ref.read(settingsProvider.notifier).update((s) => s.copyWith(mode: DataMode.real));
      _snack('Switched to REAL mode');
      return;
    }
    // A changed configuration also rebuilds the source and auto-connects.
    if (!changed) await ref.read(telemetryProvider.notifier).connect();
  }

  Future<void> _disconnect() async {
    if (ref.read(telemetryProvider).simulated) {
      _snack('DEMO mode has no broker connection. The simulation is paused.');
    }
    await ref.read(telemetryProvider.notifier).disconnect();
  }

  Future<void> _test() async {
    final err = _validate();
    if (err != null) return _snack(err);
    await _save();
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final r = await MqttConnectionTester.test(ref.read(settingsProvider).mqtt);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testOk = r.ok;
      _testResult = r.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.dp;
    final t = ref.watch(telemetryProvider);
    final real = !t.simulated;
    final state = t.status.state;
    final statusText = real ? state.label : 'Not used in DEMO mode';
    final statusColor = real ? linkColor(p, state) : p.textSecondary;

    InputDecoration deco(String label, {Widget? suffix, String? hint}) =>
        InputDecoration(labelText: label, suffixIcon: suffix, hintText: hint);

    return SettingsSection(
      title: 'MQTT connection',
      trailing: StatusPill(
        text: statusText,
        color: statusColor,
        pulse: real && state == LinkState.connected,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: _host,
              decoration: deco('Broker address', hint: 'xxxx.s1.eu.hivemq.cloud'),
              keyboardType: TextInputType.url,
              autocorrect: false,
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _port,
                  decoration: deco('Port'),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(children: [
                  const Text('TLS'),
                  const Spacer(),
                  Switch(
                    value: _tls,
                    onChanged: (v) => setState(() {
                      _tls = v;
                      // Suggest the matching standard port.
                      if (_port.text == '1883' && v) _port.text = '8883';
                      if (_port.text == '8883' && !v) _port.text = '1883';
                    }),
                  ),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            TextField(controller: _user, decoration: deco('Username'), autocorrect: false),
            const SizedBox(height: 10),
            TextField(
              controller: _pass,
              obscureText: !_showPass,
              autocorrect: false,
              enableSuggestions: false,
              decoration: deco(
                'Password',
                suffix: IconButton(
                  icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility, size: 19),
                  onPressed: () => setState(() => _showPass = !_showPass),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(controller: _clientId, decoration: deco('Client ID'), autocorrect: false),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: FilledButton(onPressed: _connect, style: _compact, child: const _OneLine('Connect')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: _testing ? null : _test,
                  style: _compact,
                  child: _testing
                      ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const _OneLine('Test'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(onPressed: _disconnect, style: _compact, child: const _OneLine('Disconnect')),
              ),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: _testResult == null
                    ? (t.status.message != null && real
                        ? Text(t.status.message!, style: TextStyle(color: p.error, fontSize: 12))
                        : const SizedBox.shrink())
                    : Row(children: [
                        Icon(_testOk! ? Icons.check_circle : Icons.error_outline,
                            size: 15, color: _testOk! ? p.success : p.error),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(_testResult!,
                              style: TextStyle(color: _testOk! ? p.success : p.error, fontSize: 12)),
                        ),
                      ]),
              ),
              TextButton(
                onPressed: () async {
                  final err = _validate();
                  if (err != null) return _snack(err);
                  final changed = await _save();
                  _snack(changed ? 'Connection settings saved' : 'Nothing to save');
                },
                child: const Text('Save'),
              ),
            ]),
          ]),
        ),
      ],
    );
  }
}

final _compact = ButtonStyle(
  padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 6, vertical: 12)),
);

/// Button label that shrinks instead of wrapping on narrow screens.
class _OneLine extends StatelessWidget {
  const _OneLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
}
