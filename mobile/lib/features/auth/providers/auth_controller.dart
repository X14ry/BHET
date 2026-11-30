import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/session_events.dart';
import '../../../core/storage/token_storage.dart';
import '../../notifications/providers/notification_providers.dart';
import '../data/models/auth_models.dart';
import '../data/repository/auth_repository.dart';

sealed class AuthState {
  const AuthState();
}

/// Reading the saved session at start-up (the splash screen shows).
final class AuthRestoring extends AuthState {
  const AuthRestoring();
}

final class AuthSignedOut extends AuthState {
  const AuthSignedOut({this.notice});

  /// Shown on the login screen, e.g. "Your session has ended".
  final String? notice;
}

final class AuthSignedIn extends AuthState {
  const AuthSignedIn({required this.user, required this.profileComplete});

  final AuthUser user;
  final bool profileComplete;
}

/// The app-wide session. Screens never touch tokens; they call [login],
/// [logout], and read the state.
class AuthController extends Notifier<AuthState> {
  static const _profileCompleteKey = 'profileComplete';

  TokenStorage get _storage => ref.read(tokenStorageProvider);
  AuthRepository get _repository => ref.read(authRepositoryProvider);

  @override
  AuthState build() {
    final subscription = ref
        .watch(sessionEventsProvider)
        .expired
        .listen((_) => _onSessionExpired());
    ref.onDispose(subscription.cancel);
    unawaited(_restore());
    return const AuthRestoring();
  }

  /// A saved session is trusted until the server says otherwise (the auth
  /// interceptor refreshes or ends it on the first request), so the app
  /// also opens without a connection.
  Future<void> _restore() async {
    final refreshToken = await _storage.readRefreshToken();
    final saved = await _storage.readUser();
    if (!ref.mounted) return;
    if (refreshToken == null || saved == null) {
      state = const AuthSignedOut();
      return;
    }
    try {
      state = AuthSignedIn(
        user: AuthUser.fromJson(saved),
        profileComplete: saved[_profileCompleteKey] == true,
      );
    } on Object {
      // Saved data from an older version that no longer parses.
      await _storage.clear();
      if (ref.mounted) state = const AuthSignedOut();
    }
  }

  /// Throws [ApiException] (for example code EMAIL_NOT_VERIFIED).
  Future<AuthSession> login(String email, String password) async {
    final session = await _repository.login(email: email, password: password);
    await _storage.saveTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    await _storage.saveUser({
      ...session.user.toJson(),
      _profileCompleteKey: session.profileComplete,
    });
    if (ref.mounted) {
      state = AuthSignedIn(
        user: session.user,
        profileComplete: session.profileComplete,
      );
    }
    return session;
  }

  /// Signs out locally even when the server can't be reached. The push
  /// token is removed first (that needs the session), so the next person
  /// on this phone gets no pushes meant for this account.
  Future<void> logout() async {
    await ref.read(pushRegistrarProvider.notifier).unregister();
    final refreshToken = await _storage.readRefreshToken();
    if (refreshToken != null) {
      try {
        await _repository.logout(refreshToken);
      } on ApiException {
        // The refresh token expires on its own; never keep the user signed in.
      }
    }
    await _storage.clear();
    if (ref.mounted) state = const AuthSignedOut();
  }

  /// Ends the session on this phone only, e.g. after the account was
  /// deleted (the server has already revoked everything).
  Future<void> signOutLocally({String? notice}) async {
    await _storage.clear();
    if (ref.mounted) state = AuthSignedOut(notice: notice);
  }

  /// Keeps the saved session in step with the server's profile completeness
  /// (the router sends incomplete profiles to the setup screens).
  Future<void> setProfileComplete(bool complete) async {
    final current = state;
    if (current is! AuthSignedIn || current.profileComplete == complete) return;
    state = AuthSignedIn(user: current.user, profileComplete: complete);
    await _storage.saveUser({
      ...current.user.toJson(),
      _profileCompleteKey: complete,
    });
  }

  /// After a password change the server issues a new pair for this device.
  Future<void> replaceTokens(TokenPair pair) => _storage.saveTokens(
    accessToken: pair.accessToken,
    refreshToken: pair.refreshToken,
  );

  Future<void> _onSessionExpired() async {
    if (state is! AuthSignedIn) return;
    await _storage.clear();
    if (ref.mounted) state = const AuthSignedOut(notice: S.sessionEnded);
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// The signed-in user's id, or null. Providers that keep one user's data
/// alive watch this, so a different account on the same phone never sees
/// the previous user's profile or cards. Changes only when the user does
/// (not when, say, profile completeness changes).
final sessionUserIdProvider = Provider<int?>((ref) {
  final auth = ref.watch(authControllerProvider);
  return auth is AuthSignedIn ? auth.user.id : null;
});
