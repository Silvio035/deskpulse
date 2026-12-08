import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'core/config/app_config.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/sqlite_history_repository.dart';
import 'data/services/settings_store.dart';
import 'presentation/providers/app_providers.dart';
import 'presentation/shell/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF141020),
  ));

  final store = SettingsStore();
  final settings = await store.load();
  final history = SqliteHistoryRepository();
  await history.init();
  DeskPulseApp.wakelock(settings.keepScreenOn);

  runApp(ProviderScope(
    overrides: [
      settingsStoreProvider.overrideWithValue(store),
      initialSettingsProvider.overrideWithValue(settings),
      historyRepositoryProvider.overrideWithValue(history),
    ],
    child: const DeskPulseApp(),
  ));

  // Seed the demo history after the first frame so startup stays fast.
  unawaited(Future<void>.delayed(const Duration(seconds: 2), () async {
    await history.seedDemoIfEmpty();
    await history.prune();
  }));
}

class DeskPulseApp extends ConsumerWidget {
  const DeskPulseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = ref.watch(settingsProvider.select((s) => s.accent));
    final amoled = ref.watch(settingsProvider.select((s) => s.amoled));

    ref.listen(settingsProvider.select((s) => s.keepScreenOn), (_, on) => wakelock(on));

    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(DpPalette.from(accent: accent, amoled: amoled)),
      home: const HomeShell(),
    );
  }

  static void wakelock(bool on) {
    unawaited((on ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {}));
  }
}
