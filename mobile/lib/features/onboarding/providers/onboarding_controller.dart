import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/key_value_store.dart';

/// Whether the welcome pages were completed on this device (then the app
/// opens on the login screen instead).
class OnboardingController extends AsyncNotifier<bool> {
  static const _key = 'onboarding.seen';

  @override
  Future<bool> build() async =>
      (await ref.read(keyValueStoreProvider).read(_key)) == 'true';

  Future<void> markSeen() async {
    await ref.read(keyValueStoreProvider).write(_key, 'true');
    state = const AsyncData(true);
  }
}

final onboardingControllerProvider =
    AsyncNotifierProvider<OnboardingController, bool>(OnboardingController.new);
