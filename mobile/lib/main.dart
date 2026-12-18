import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/config/flavor.dart';
import 'core/storage/key_value_store.dart';
import 'core/widgets/restart_scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Dev flavor: a server address saved on the phone wins over the one in
  // the build, so a build made without config/dev.json still reaches the
  // laptop. Staging and prod always use the address they were built with.
  if (kDevTools) AppConfig.useSavedBaseUrl(await _savedServerAddress());
  runApp(
    // "Change server address" starts everything below over.
    RestartScope(
      child: ProviderScope(
        // No automatic retries: every error screen has its own "Try again"
        // button, and silent retries would hide connection problems.
        retry: (retryCount, error) => null,
        child: const BhetApp(),
      ),
    ),
  );
}

Future<String?> _savedServerAddress() async {
  try {
    final saved = await SecureKeyValueStore()
        .read(AppConfig.savedAddressKey)
        .timeout(const Duration(seconds: 3));
    return saved == null ? null : AppConfig.normalizeServerAddress(saved);
  } catch (_) {
    return null; // Unreadable storage: use the built-in address.
  }
}
