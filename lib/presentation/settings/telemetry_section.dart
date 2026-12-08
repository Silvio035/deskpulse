import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/app_settings.dart';
import '../providers/app_providers.dart';
import 'settings_widgets.dart';

/// Topic prefix, per-topic overrides and the stale timeout.
class TelemetrySection extends ConsumerWidget {
  const TelemetrySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final topics = s.mqtt.topics;
    final p = context.dp;
    Future<void> setTopics(TopicConfig t) =>
        ref.read(settingsProvider.notifier).update((s) => s.copyWith(mqtt: s.mqtt.copyWith(topics: t)));

    Future<void> editTopic(String label, String key, String value) async {
      final v = await promptText(
        context,
        title: label,
        initial: value,
        validate: (v) => v.isEmpty || v.contains('#') || v.contains('+') ? 'Use a full topic without wildcards.' : null,
      );
      if (v == null) return;
      await setTopics(TopicConfig.fromMap({...topics.toMap(), key: v}));
    }

    Widget topicTile(String label, String key, String value) => SettingsTile(
          title: label,
          subtitle: value,
          trailing: Icon(Icons.edit_outlined, size: 17, color: p.textSecondary),
          onTap: () => editTopic(label, key, value),
        );

    Widget group(String title, IconData icon, List<Widget> tiles) => Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            leading: Icon(icon, size: 19, color: p.textSecondary),
            title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            iconColor: p.accent,
            collapsedIconColor: p.textSecondary,
            childrenPadding: const EdgeInsets.only(left: 18),
            children: tiles,
          ),
        );

    return SettingsSection(title: 'Telemetry', children: [
      SettingsTile(
        icon: Icons.timer_outlined,
        title: 'Stale after',
        subtitle: 'Max gap between messages',
        trailing: Segmented<int>(
          values: const [3, 5, 10, 30],
          selected: s.mqtt.staleAfterSeconds,
          label: (v) => '${v}s',
          onChanged: (v) => ref
              .read(settingsProvider.notifier)
              .update((s) => s.copyWith(mqtt: s.mqtt.copyWith(staleAfterSeconds: v))),
        ),
      ),
      SettingsTile(
        icon: Icons.account_tree_outlined,
        title: 'Topic prefix',
        subtitle: '${topics.prefix}/…  ·  tap to change and regenerate all topics',
        onTap: () async {
          final v = await promptText(
            context,
            title: 'Topic prefix',
            initial: topics.prefix,
            validate: (v) => v.isEmpty || v.contains('#') || v.contains('+') || v.endsWith('/')
                ? 'Use a plain prefix like "deskpulse".'
                : null,
          );
          if (v != null) await setTopics(TopicConfig.fromPrefix(v));
        },
      ),
      group('Hardware topics', Icons.memory, [
        topicTile('CPU', 'cpu', topics.cpu),
        topicTile('GPU', 'gpu', topics.gpu),
        topicTile('RAM', 'ram', topics.ram),
        topicTile('Storage', 'storage', topics.storage),
        topicTile('Network', 'network', topics.network),
      ]),
      group('Claude usage topics', Icons.auto_awesome_outlined, [
        topicTile('Usage', 'claudeUsage', topics.claudeUsage),
        topicTile('Sessions', 'claudeSession', topics.claudeSession),
        topicTile('Plan limits', 'claudeLimits', topics.claudeLimits),
      ]),
      group('Agent status topic', Icons.computer, [
        topicTile('Agent status', 'agentStatus', topics.agentStatus),
      ]),
    ]);
  }
}
