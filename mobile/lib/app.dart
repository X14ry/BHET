import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n/app_strings.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/offline_banner.dart';
import 'features/notifications/providers/notification_center.dart';
import 'features/notifications/providers/notification_providers.dart';
import 'features/settings/providers/settings_providers.dart';

class BhetApp extends ConsumerWidget {
  const BhetApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Started here so a tapped notification can open its screen even when
    // it launched the app, and so live alerts (the safety check-in) and the
    // push token work on every screen, not only inside the tabs.
    ref
      ..watch(notificationCenterProvider)
      ..watch(realtimeAlertsProvider)
      ..watch(pushRegistrationProvider);
    return MaterialApp.router(
      title: S.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) =>
          OfflineAware(child: child ?? const SizedBox.shrink()),
    );
  }
}
