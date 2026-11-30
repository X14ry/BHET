import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/submit_notifier.dart';
import '../../discovery/providers/discovery_providers.dart';
import '../data/models/preferences.dart';
import '../data/repository/preferences_repository.dart';

/// The saved preferences (or the server's defaults before the first save).
final preferencesProvider = FutureProvider.autoDispose<DiscoveryPreferences>(
  (ref) => ref.watch(preferencesRepositoryProvider).fetch(),
);

class PreferencesSaver extends SubmitNotifier<DiscoveryPreferences> {
  Future<DiscoveryPreferences?> save(DiscoveryPreferences prefs) =>
      run(() async {
        final saved = await ref.read(preferencesRepositoryProvider).save(prefs);
        ref.invalidate(preferencesProvider);
        // New filters mean a different set of cards.
        ref.invalidate(discoveryFeedProvider);
        return saved;
      });
}

final preferencesSaverProvider =
    NotifierProvider.autoDispose<
      PreferencesSaver,
      AsyncValue<DiscoveryPreferences?>
    >(PreferencesSaver.new);
