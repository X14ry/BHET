import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/screens/change_password_screen.dart';
import '../../features/chat/presentation/screens/chat_screen.dart';
import '../../features/meetups/presentation/screens/checkin_screen.dart';
import '../../features/meetups/presentation/screens/meetup_detail_screen.dart';
import '../../features/notifications/presentation/screens/notification_settings_screen.dart';
import '../../features/meetups/presentation/screens/plan_meetup_screen.dart';
import '../../features/meetups/presentation/screens/plans_screen.dart';
import '../../features/safety/data/models/safety_models.dart';
import '../../features/safety/presentation/screens/blocked_users_screen.dart';
import '../../features/safety/presentation/screens/report_screen.dart';
import '../../features/safety/presentation/screens/safety_center_screen.dart';
import '../../features/safety/presentation/screens/trusted_contacts_screen.dart';
import '../../features/settings/presentation/screens/about_screen.dart';
import '../../features/settings/presentation/screens/delete_account_screen.dart';
import '../../features/settings/presentation/screens/export_data_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/reset_password_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/auth/presentation/screens/verify_email_screen.dart';
import '../../features/auth/providers/auth_controller.dart';
import '../../features/connections/data/models/connection_models.dart';
import '../../features/connections/presentation/screens/connection_detail_screen.dart';
import '../../features/connections/presentation/screens/connections_screen.dart';
import '../../features/connections/presentation/screens/mutual_screen.dart';
import '../../features/discovery/data/models/discovery_models.dart';
import '../../features/discovery/presentation/screens/discover_screen.dart';
import '../../features/discovery/presentation/screens/profile_detail_screen.dart';
import '../../features/onboarding/presentation/screens/age_gate_screen.dart';
import '../../features/onboarding/presentation/screens/onboarding_screen.dart';
import '../../features/onboarding/presentation/screens/under_age_screen.dart';
import '../../features/onboarding/providers/onboarding_controller.dart';
import '../../features/preferences/presentation/screens/preferences_screen.dart';
import '../../features/profile/presentation/screens/profile_setup_screen.dart';
import '../../features/profile/presentation/screens/profile_tab_screen.dart';
import 'home_shell.dart';

/// Route paths. Query parameters carry small, non-secret values only.
abstract final class AppRoutes {
  static const splash = '/splash';
  static const welcome = '/welcome';
  static const ageCheck = '/age-check';
  static const underAge = '/under-18';
  static const register = '/register'; // ?dob=YYYY-MM-DD
  static const login = '/login'; // ?email=&notice=verified|reset
  static const verifyEmail = '/verify-email'; // ?email=
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password'; // ?email=

  /// Signed in, profile not complete yet.
  static const setup = '/setup';
  static const preferences = '/preferences'; // ?setup=1

  /// Tabs (need a complete profile).
  static const discover = '/discover';
  static const discoverProfile = '/discover/profile'; // extra: DiscoveryCard
  static const connections = '/connections';

  /// The chat with one connection.
  static String connectionDetail(int id) => '/connections/$id';
  static String chat(int id) => connectionDetail(id);
  static String connectionProfile(int id) => '/connections/$id/profile';
  static String planMeetup(int connectionId, {int? replaces}) => withQuery(
    '/plan-meetup/$connectionId',
    {'replaces': replaces?.toString()},
  );
  static const plans = '/plans';
  static String meetup(int id) => '/meetups/$id';
  static const report = '/report'; // extra: SafetyTarget
  static const safetyCenter = '/safety'; // ?meetup= (help for that plan)
  static String safetyHelp(int meetupId) =>
      withQuery(safetyCenter, {'meetup': '$meetupId'});

  /// "Are you safe?" after a meetup has started.
  static String checkin(int meetupId) => '/checkin/$meetupId';
  static const trustedContacts = '/trusted-contacts';
  static const notificationSettings = '/notification-settings';
  static const exportData = '/export-data';
  static const deleteAccount = '/delete-account';
  static const about = '/about';
  // Full-screen routes (outside the tabs), so they can be opened from any
  // screen, including each other, without stacking the tab shell twice.
  static const blockedUsers = '/blocked-users';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const editPreferences = '/profile/preferences';
  static const changePassword = '/profile/change-password';
  static const settings = '/profile/settings';
  static String mutual(int connectionId) =>
      '/mutual/$connectionId'; // extra: ConnectionDetail

  /// The signed-in start page (kept for older links).
  static const home = discover;

  /// Reachable while signed out.
  static const public = {
    welcome,
    ageCheck,
    underAge,
    register,
    login,
    verifyEmail,
    forgotPassword,
    resetPassword,
  };

  /// Reachable while signed in with an incomplete profile.
  static const beforeProfileComplete = {setup, changePassword};

  /// Whether [location] is inside the tab shell (then it is opened with
  /// `go`, which selects the tab; other screens are pushed on top).
  static bool isInTabs(String location) {
    final path = Uri.parse(location).path;
    return [
      discover,
      connections,
      plans,
      profile,
    ].any((tab) => path == tab || path.startsWith('$tab/'));
  }

  static String withQuery(String path, Map<String, String?> query) {
    final params = {
      for (final entry in query.entries)
        if (entry.value != null && entry.value!.isNotEmpty)
          entry.key: entry.value!,
    };
    return params.isEmpty
        ? path
        : Uri(path: path, queryParameters: params).toString();
  }
}

/// Where a request for [location] should go, given the session. Pure, so
/// it is unit-tested on its own.
String? resolveRedirect({
  required String location,
  required AuthState auth,
  required AsyncValue<bool> onboardingSeen,
}) {
  if (auth is AuthRestoring || onboardingSeen.isLoading) {
    return location == AppRoutes.splash ? null : AppRoutes.splash;
  }
  final isPublic = AppRoutes.public.contains(location);
  if (auth is AuthSignedIn) {
    final start = auth.profileComplete ? AppRoutes.discover : AppRoutes.setup;
    if (isPublic || location == AppRoutes.splash) return start;
    if (!auth.profileComplete &&
        !AppRoutes.beforeProfileComplete.contains(location)) {
      return AppRoutes.setup;
    }
    return null;
  }
  if (isPublic) return null;
  return (onboardingSeen.value ?? false) ? AppRoutes.login : AppRoutes.welcome;
}

int _id(GoRouterState state) =>
    int.tryParse(state.pathParameters['id'] ?? '') ?? 0;

class _RouterRefresh extends ChangeNotifier {
  void notify() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh();
  ref.listen(authControllerProvider, (_, _) => refresh.notify());
  ref.listen(onboardingControllerProvider, (_, _) => refresh.notify());

  final router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => resolveRedirect(
      location: state.matchedLocation,
      auth: ref.read(authControllerProvider),
      onboardingSeen: ref.read(onboardingControllerProvider),
    ),
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.ageCheck,
        builder: (context, state) => const AgeGateScreen(),
      ),
      GoRoute(
        path: AppRoutes.underAge,
        builder: (context, state) => const UnderAgeScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) =>
            RegisterScreen(dateOfBirth: state.uri.queryParameters['dob']),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => LoginScreen(
          initialEmail: state.uri.queryParameters['email'],
          notice: state.uri.queryParameters['notice'],
        ),
      ),
      GoRoute(
        path: AppRoutes.verifyEmail,
        builder: (context, state) =>
            VerifyEmailScreen(email: state.uri.queryParameters['email']),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (context, state) =>
            ResetPasswordScreen(email: state.uri.queryParameters['email']),
      ),
      GoRoute(
        path: AppRoutes.setup,
        builder: (context, state) => const ProfileSetupScreen(),
      ),
      GoRoute(
        path: AppRoutes.preferences,
        builder: (context, state) =>
            PreferencesScreen(setup: state.uri.queryParameters['setup'] == '1'),
      ),
      GoRoute(
        path: '/meetups/:id',
        builder: (context, state) => MeetupDetailScreen(
          meetupId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: '/plan-meetup/:id',
        builder: (context, state) => PlanMeetupScreen(
          connectionId: _id(state),
          replacesPlanId: int.tryParse(
            state.uri.queryParameters['replaces'] ?? '',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.report,
        builder: (context, state) => ReportScreen(
          target: state.extra is SafetyTarget
              ? state.extra as SafetyTarget
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.safetyCenter,
        builder: (context, state) => SafetyCenterScreen(
          helpForMeetupId: int.tryParse(
            state.uri.queryParameters['meetup'] ?? '',
          ),
        ),
      ),
      GoRoute(
        path: '/checkin/:id',
        builder: (context, state) => CheckinScreen(meetupId: _id(state)),
      ),
      GoRoute(
        path: AppRoutes.trustedContacts,
        builder: (context, state) => const TrustedContactsScreen(),
      ),
      GoRoute(
        path: AppRoutes.notificationSettings,
        builder: (context, state) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.exportData,
        builder: (context, state) => const ExportDataScreen(),
      ),
      GoRoute(
        path: AppRoutes.deleteAccount,
        builder: (context, state) => const DeleteAccountScreen(),
      ),
      GoRoute(
        path: AppRoutes.about,
        builder: (context, state) => const AboutScreen(),
      ),
      GoRoute(
        path: AppRoutes.blockedUsers,
        builder: (context, state) => const BlockedUsersScreen(),
      ),
      GoRoute(
        path: '/mutual/:id',
        builder: (context, state) => MutualScreen(
          connectionId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
          connection: state.extra is ConnectionDetail
              ? state.extra as ConnectionDetail
              : null,
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            HomeShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.discover,
                builder: (context, state) => const DiscoverScreen(),
                routes: [
                  GoRoute(
                    path: 'profile',
                    builder: (context, state) => ProfileDetailScreen(
                      card: state.extra is DiscoveryCard
                          ? state.extra as DiscoveryCard
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.connections,
                builder: (context, state) => const ConnectionsScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (context, state) =>
                        ChatScreen(connectionId: _id(state)),
                    routes: [
                      GoRoute(
                        path: 'profile',
                        builder: (context, state) =>
                            ConnectionDetailScreen(connectionId: _id(state)),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.plans,
                builder: (context, state) => const PlansScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfileTabScreen(),
                routes: [
                  GoRoute(
                    path: 'edit',
                    builder: (context, state) =>
                        const ProfileSetupScreen(editing: true),
                  ),
                  GoRoute(
                    path: 'preferences',
                    builder: (context, state) => const PreferencesScreen(),
                  ),
                  GoRoute(
                    path: 'change-password',
                    builder: (context, state) => const ChangePasswordScreen(),
                  ),
                  GoRoute(
                    path: 'settings',
                    builder: (context, state) => const SettingsScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});
