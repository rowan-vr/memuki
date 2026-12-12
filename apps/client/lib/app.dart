import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'l10n/generated/app_localizations.dart';
import 'presentation/routing/router.dart';
import 'presentation/settings/appearance_settings.dart';
import 'presentation/shell/native_top_bar.dart';
import 'sync/sync_engine.dart';

class MemukiApp extends ConsumerWidget {
  const MemukiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    // Keeps the sync engine running for the app's lifetime.
    ref.listen(syncEngineProvider, (_, _) {});
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: appearance.theme,
      darkTheme: appearance.darkTheme,
      themeMode: appearance.themeMode,
      // Used when the platform asks for high contrast.
      highContrastTheme: appearance.highContrastTheme,
      highContrastDarkTheme: appearance.highContrastDarkTheme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => NativeTopBarInset(child: child!),
    );
  }
}
