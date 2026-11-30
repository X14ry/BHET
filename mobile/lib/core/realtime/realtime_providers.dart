import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/providers/auth_controller.dart';
import '../config/app_config.dart';
import '../network/dio_client.dart';
import '../storage/token_storage.dart';
import 'realtime_client.dart';
import 'socket_realtime_client.dart';

/// Builds the live connection for a signed-in user. Replaced in tests.
typedef RealtimeFactory = RealtimeClient Function(Ref ref);

final realtimeFactoryProvider = Provider<RealtimeFactory>(
  (ref) => (ref) {
    final storage = ref.read(tokenStorageProvider);
    final interceptor = ref.read(authInterceptorProvider);
    return SocketRealtimeClient(
      serverOrigin: AppConfig.serverOrigin,
      readToken: storage.readAccessToken,
      renewToken: interceptor.renewAccessToken,
    );
  },
);

/// One connection per signed-in account: opened at sign-in, closed at
/// sign-out or when another account signs in. Notifiers subscribe to
/// `events` directly (a provider would keep only the latest event).
final realtimeClientProvider = Provider<RealtimeClient>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  final RealtimeClient client = userId == null
      ? DisconnectedRealtimeClient()
      : ref.watch(realtimeFactoryProvider)(ref);
  ref.onDispose(client.dispose);
  client.connect();
  return client;
});

/// Connected / reconnecting, for the "Connecting..." banner in chat.
final realtimeStatusProvider = StreamProvider<RealtimeStatus>((ref) async* {
  final client = ref.watch(realtimeClientProvider);
  yield client.status;
  yield* client.statusChanges;
});

/// Re-runs the provider owning [ref] when one of [names] arrives (for
/// example the connections list on `chat:message`).
void refreshOnEvents(
  Ref ref,
  Set<String> names, {
  bool Function(RealtimeEvent event)? where,
}) {
  final subscription = ref
      .watch(realtimeClientProvider)
      .events
      .where((e) => names.contains(e.name) && (where?.call(e) ?? true))
      .listen((_) => ref.invalidateSelf());
  ref.onDispose(subscription.cancel);
}
