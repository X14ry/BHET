import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/storage/key_value_store.dart';
import '../../../core/utils/submit_notifier.dart';
import '../../auth/providers/auth_controller.dart';
import '../../notifications/providers/notification_providers.dart';
import '../data/models/data_export.dart';
import '../data/repository/account_repository.dart';

/// Light, dark, or follow the phone (the default). Saved on this phone.
class ThemeModeController extends Notifier<ThemeMode> {
  static const storageKey = 'settings.theme_mode';

  @override
  ThemeMode build() {
    _load();
    return ThemeMode.system;
  }

  Future<void> _load() async {
    final saved = await ref.read(keyValueStoreProvider).read(storageKey);
    final mode = ThemeMode.values.where((m) => m.name == saved).firstOrNull;
    if (mode != null && ref.mounted) state = mode;
  }

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ref.read(keyValueStoreProvider).write(storageKey, mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

/// Downloads the user's data for the share sheet.
class DataExporter extends SubmitNotifier<DataExport> {
  Future<DataExport?> download() => run(() async {
    final data = await ref.read(accountRepositoryProvider).exportData();
    return DataExport.fromJson(data, DateTime.now());
  });
}

final dataExporterProvider =
    NotifierProvider.autoDispose<DataExporter, AsyncValue<DataExport?>>(
      DataExporter.new,
    );

/// Deletes the account, then ends the session on this phone. The server
/// already removed the push token, connections and everything else.
class AccountDeleter extends SubmitNotifier<bool> {
  Future<bool?> delete(String password) => run(() async {
    await ref.read(accountRepositoryProvider).deleteAccount(password);
    ref.read(pushRegistrarProvider.notifier).forget();
    await ref
        .read(authControllerProvider.notifier)
        .signOutLocally(notice: S.accountDeleted);
    return true;
  });
}

final accountDeleterProvider =
    NotifierProvider.autoDispose<AccountDeleter, AsyncValue<bool?>>(
      AccountDeleter.new,
    );
