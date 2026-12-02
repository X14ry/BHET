import 'package:bhet/core/config/app_config.dart';
import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/network/api_exception.dart';
import 'package:bhet/core/router/app_router.dart';
import 'package:bhet/features/auth/data/models/auth_models.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

DioException _dio(DioExceptionType type, {int? status, Object? data}) {
  final request = RequestOptions(path: '/x');
  return DioException(
    requestOptions: request,
    type: type,
    response: status == null
        ? null
        : Response(requestOptions: request, statusCode: status, data: data),
  );
}

void main() {
  group('ApiException.fromDio', () {
    test('maps connectivity problems to friendly messages', () {
      final offline = ApiException.fromDio(
        _dio(DioExceptionType.connectionError),
      );
      expect(offline.kind, ApiErrorKind.network);
      expect(offline.message, S.networkError);
      expect(offline.isConnectivity, isTrue);
      // The connection never opened: unreachable, not slow. Debug builds
      // name the address and how to change it.
      final unreachable = ApiException.fromDio(
        _dio(DioExceptionType.connectionTimeout),
      );
      expect(unreachable.kind, ApiErrorKind.network);
      expect(unreachable.isConnectivity, isTrue);
      expect(unreachable.message, startsWith(S.cantReachServer));
      expect(unreachable.message, contains('10.0.2.2'));
      expect(unreachable.message, contains('--dart-define-from-file'));
      expect(AppConfig.unreachableHint(debug: false), isNull);
      for (final type in [
        DioExceptionType.receiveTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.transformTimeout,
      ]) {
        expect(ApiException.fromDio(_dio(type)).kind, ApiErrorKind.timeout);
      }
    });

    test('uses the server envelope: code, message and field details', () {
      final error = ApiException.fromDio(
        _dio(
          DioExceptionType.badResponse,
          status: 422,
          data: {
            'error': {
              'code': 'VALIDATION_ERROR',
              'message': 'Some fields are invalid',
              'details': [
                {'path': 'email', 'message': 'Enter a valid email address'},
              ],
            },
          },
        ),
      );
      expect(error.kind, ApiErrorKind.client);
      expect(error.code, 'VALIDATION_ERROR');
      expect(error.statusCode, 422);
      expect(error.fieldError('email'), 'Enter a valid email address');
      expect(error.fieldError('password'), isNull);
    });

    test(
      'never shows server internals for 5xx, and copes with non-JSON bodies',
      () {
        final server = ApiException.fromDio(
          _dio(
            DioExceptionType.badResponse,
            status: 500,
            data: {
              'error': {
                'code': 'INTERNAL_ERROR',
                'message': 'stack trace here',
              },
            },
          ),
        );
        expect(server.kind, ApiErrorKind.server);
        expect(server.message, S.serverError);

        final html = ApiException.fromDio(
          _dio(DioExceptionType.badResponse, status: 502, data: '<html>'),
        );
        expect(html.code, 'HTTP_502');
        final unauthorized = ApiException.fromDio(
          _dio(DioExceptionType.badResponse, status: 401),
        );
        expect(unauthorized.kind, ApiErrorKind.unauthorized);
      },
    );
  });

  group('resolveRedirect', () {
    const signedIn = AuthSignedIn(user: _user, profileComplete: false);
    String? go(
      String location,
      AuthState auth, {
      bool seen = true,
      bool loading = false,
    }) => resolveRedirect(
      location: location,
      auth: auth,
      onboardingSeen: loading ? const AsyncLoading<bool>() : AsyncData(seen),
    );

    test('shows the splash screen while the session is being restored', () {
      expect(go(AppRoutes.login, const AuthRestoring()), AppRoutes.splash);
      expect(go(AppRoutes.splash, const AuthRestoring()), isNull);
      expect(
        go(AppRoutes.home, const AuthSignedOut(), loading: true),
        AppRoutes.splash,
      );
    });

    test('signed out: public pages only; first launch starts with the welcome pages', () {
      expect(
        go(AppRoutes.home, const AuthSignedOut(), seen: false),
        AppRoutes.welcome,
      );
      expect(go(AppRoutes.home, const AuthSignedOut()), AppRoutes.login);
      expect(go(AppRoutes.splash, const AuthSignedOut()), AppRoutes.login);
      for (final page in AppRoutes.public) {
        expect(go(page, const AuthSignedOut()), isNull, reason: page);
      }
    });

    test(
      'a moderator-only account (no profile) opens only the admin panel',
      () {
        const moderator = AuthSignedIn(
          user: AuthUser(
            id: 9,
            email: 'admin@bhet.local',
            role: 'ADMIN',
            status: 'ACTIVE',
            emailVerified: true,
            dateOfBirth: '1990-01-01',
            age: 36,
          ),
          profileComplete: false,
        );
        expect(go(AppRoutes.adminPanel, moderator), isNull);
        for (final page in [
          AppRoutes.login,
          AppRoutes.splash,
          AppRoutes.setup,
          AppRoutes.discover,
          AppRoutes.settings,
        ]) {
          expect(go(page, moderator), AppRoutes.adminPanel, reason: page);
        }
      },
    );

    test('signed in, incomplete profile: everything leads to setup', () {
      expect(go(AppRoutes.login, signedIn), AppRoutes.setup);
      expect(go(AppRoutes.splash, signedIn), AppRoutes.setup);
      expect(go(AppRoutes.setup, signedIn), isNull);
      expect(go(AppRoutes.changePassword, signedIn), isNull);
      for (final page in [
        AppRoutes.discover,
        AppRoutes.discoverProfile,
        AppRoutes.connections,
        AppRoutes.connectionDetail(7),
        AppRoutes.profile,
        AppRoutes.editProfile,
        AppRoutes.preferences,
        AppRoutes.mutual(7),
      ]) {
        expect(go(page, signedIn), AppRoutes.setup, reason: page);
      }
    });

    test('signed in, complete profile: auth pages lead to Discover', () {
      const complete = AuthSignedIn(user: _user, profileComplete: true);
      expect(go(AppRoutes.login, complete), AppRoutes.discover);
      expect(go(AppRoutes.welcome, complete), AppRoutes.discover);
      expect(go(AppRoutes.splash, complete), AppRoutes.discover);
      for (final page in [
        AppRoutes.discover,
        AppRoutes.connections,
        AppRoutes.connectionDetail(7),
        AppRoutes.profile,
        AppRoutes.editProfile,
        AppRoutes.editPreferences,
        AppRoutes.preferences,
        AppRoutes.mutual(7),
        // Setup stays reachable: it hands over to the preferences step.
        AppRoutes.setup,
      ]) {
        expect(go(page, complete), isNull, reason: page);
      }
    });
  });
}

const _user = AuthUser(
  id: 1,
  email: 'a@b.co',
  role: 'USER',
  status: 'ACTIVE',
  emailVerified: true,
  dateOfBirth: '2000-01-01',
  age: 26,
);
