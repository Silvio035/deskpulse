import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/config/model_pricing.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/repositories/history_repository.dart';
import '../providers/app_providers.dart';
import 'mqtt_section.dart';
import 'settings_widgets.dart';
import 'telemetry_section.dart' as tele;

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final p = context.dp;
    void snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        Text('Settings', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        SettingsSection(title: 'General', children: [
          SettingsTile(
            icon: Icons.swap_horiz,
            title: 'Data mode',
            subtitle: s.mode == DataMode.demo ? 'Simulated data, no PC needed' : 'Live telemetry over MQTT',
            trailing: Segmented<DataMode>(
              values: DataMode.values,
              selected: s.mode,
              label: (v) => v.label,
              onChanged: (v) => ctrl.update((s) => s.copyWith(mode: v)),
            ),
          ),
          SettingsTile(
            icon: Icons.update,
            title: 'Update interval',
            subtitle: 'Demo generator and sparkline sampling',
            trailing: Segmented<int>(
              values: const [500, 1000, 2000, 5000],
              selected: s.updateIntervalMs,
              label: (v) => v < 1000 ? '${v / 1000}s' : '${v ~/ 1000}s',
              onChanged: (v) => ctrl.update((s) => s.copyWith(updateIntervalMs: v)),
            ),
          ),
          SettingsTile(
            icon: Icons.light_mode_outlined,
            title: 'Keep screen on',
            subtitle: 'For a phone used as a fixed panel',
            trailing: Switch(
              value: s.keepScreenOn,
              onChanged: (v) => ctrl.update((s) => s.copyWith(keepScreenOn: v)),
            ),
          ),
          SettingsTile(
            icon: Icons.payments_outlined,
            title: 'Cost currency',
            trailing: Segmented<Currency>(
              values: Currency.values,
              selected: s.currency,
              label: (v) => v.label,
              onChanged: (v) => ctrl.update((s) => s.copyWith(currency: v)),
            ),
          ),
          SettingsTile(
            icon: Icons.currency_exchange,
            title: 'USD → BRL rate',
            subtitle: s.usdToBrl.toStringAsFixed(2),
            onTap: () async {
              final v = await promptText(
                context,
                title: 'USD → BRL rate',
                initial: s.usdToBrl.toStringAsFixed(2),
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                validate: (v) {
                  final n = double.tryParse(v.replaceAll(',', '.'));
                  return n == null || n <= 0 || n > 100 ? 'Enter a rate like 5.50' : null;
                },
              );
              if (v != null) await ctrl.update((s) => s.copyWith(usdToBrl: double.parse(v.replaceAll(',', '.'))));
            },
          ),
          SettingsTile(
            icon: Icons.auto_awesome_outlined,
            title: 'Claude model',
            subtitle: '${ModelPricing.displayName(s.claudeModel)} · used when the source does not name one',
            onTap: () => _pickModel(context, ref, s.claudeModel),
          ),
        ]),
        SettingsSection(title: 'Theme', children: [
          SettingsTile(
            icon: Icons.palette_outlined,
            title: 'Accent',
            subtitle: s.accent.label,
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final a in AccentChoice.values)
                GestureDetector(
                  onTap: () => ctrl.update((s) => s.copyWith(accent: a)),
                  child: Container(
                    margin: const EdgeInsets.only(left: 8),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: DpPalette.from(accent: a, amoled: false).primary,
                      border: Border.all(color: a == s.accent ? p.textPrimary : Colors.transparent, width: 2),
                    ),
                  ),
                ),
            ]),
          ),
          SettingsTile(
            icon: Icons.contrast,
            title: 'AMOLED black',
            subtitle: 'Pure black background, saves power on OLED screens',
            trailing: Switch(value: s.amoled, onChanged: (v) => ctrl.update((s) => s.copyWith(amoled: v))),
          ),
        ]),
        const MqttSection(),
        const tele.TelemetrySection(),
        SettingsSection(title: 'Local data', children: [
          SettingsTile(
            icon: Icons.delete_sweep_outlined,
            title: 'Clear real history',
            subtitle: 'Removes stored samples received over MQTT',
            onTap: () async {
              if (!await confirm(context, 'Clear real history?', 'All stored real samples are deleted. This cannot be undone.', action: 'Clear')) {
                return;
              }
              await ref.read(historyRepositoryProvider).clear(HistorySource.real);
              ref.read(historyRefreshProvider.notifier).bump();
              snack('Real history cleared');
            },
          ),
          SettingsTile(
            icon: Icons.restart_alt,
            title: 'Regenerate demo history',
            subtitle: 'Rebuilds the simulated 30-day history',
            onTap: () async {
              final history = ref.read(historyRepositoryProvider);
              await history.clear(HistorySource.demo);
              await history.seedDemoIfEmpty();
              ref.read(historyRefreshProvider.notifier).bump();
              snack('Demo history regenerated');
            },
          ),
        ]),
        SettingsSection(title: 'About', children: [
          SettingsTile(
            icon: Icons.monitor_heart_outlined,
            title: AppConfig.appName,
            subtitle: 'Version ${AppConfig.version}',
            onTap: () => showAboutDialog(
              context: context,
              applicationName: AppConfig.appName,
              applicationVersion: AppConfig.version,
              applicationIcon: Icon(Icons.monitor_heart_outlined, color: p.primary, size: 36),
              children: const [
                Text(
                  'Turns an old Android phone into a second screen for your PC: hardware '
                  'telemetry and Claude token usage. Real data arrives over MQTT from a '
                  'desktop agent; DEMO mode simulates everything.',
                ),
              ],
            ),
          ),
          SettingsTile(
            icon: Icons.hub_outlined,
            title: 'Data contract',
            subtitle: 'Topics and payloads: docs/mqtt-contract.md in the repository',
          ),
        ]),
      ],
    );
  }

  Future<void> _pickModel(BuildContext context, WidgetRef ref, String current) async {
    final p = context.dp;
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final e in ModelPricing.table.entries)
            ListTile(
              title: Text(ModelPricing.displayName(e.key)),
              subtitle: Text('\$${e.value.inputPerMTok} in · \$${e.value.outputPerMTok} out per MTok',
                  style: TextStyle(color: p.textSecondary)),
              trailing: e.key == current ? Icon(Icons.check, color: p.primary) : null,
              onTap: () => Navigator.pop(ctx, e.key),
            ),
        ]),
      ),
    );
    if (picked != null) {
      await ref.read(settingsProvider.notifier).update((s) => s.copyWith(claudeModel: picked));
    }
  }
}
