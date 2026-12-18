import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/flavor.dart';
import '../../features/auth/presentation/screens/change_password_screen.dart';
import '../../features/activities/presentation/screens/activities_screen.dart';
import '../../features/activities/presentation/screens/activity_detail_screen.dart';
import '../../features/activities/presentation/screens/availability_screen.dart';
import '../../features/activities/presentation/screens/booking_confirmed_screen.dart';
import '../../features/activities/presentation/screens/booking_detail_screen.dart';
import '../../features/activities/presentation/screens/booking_flow_screen.dart';
import '../../features/activities/presentation/screens/my_bookings_screen.dart';
import '../../features/activities/presentation/screens/wallet_screen.dart';
import '../../features/chat/presentation/screens/chat_screen.dart';
import '../../features/meetups/presentation/screens/checkin_screen.dart';
import '../../features/meetups/presentation/screens/meetup_detail_screen.dart';
import '../../features/notifications/presentation/screens/notification_settings_screen.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/meetups/presentation/screens/plan_meetup_screen.dart';
import '../../features/meetups/presentation/screens/plans_screen.dart';
import '../../features/safety/data/models/safety_models.dart';
import '../../features/safety/presentation/screens/blocked_users_screen.dart';
import '../../features/safety/presentation/screens/report_screen.dart';
import '../../features/safety/presentation/screens/safety_center_screen.dart';
import '../../features/safety/presentation/screens/trusted_contacts_screen.dart';
import '../../features/settings/presentation/screens/about_screen.dart';
import '../../features/settings/presentation/screens/admin_panel_screen.dart';
import '../../features/settings/presentation/screens/delete_account_screen.dart';
import '../../features/settings/presentation/screens/export_data_screen.dart';
import '../../features/settings/presentation/screens/privacy_security_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/verification/presentation/screens/verification_screen.dart';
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
import '../../features/dev/presentation/component_gallery_screen.dart';
import '../../features/onboarding/presentation/screens/age_gate_screen.dart';
import '../../features/onboarding/presentation/screens/onboarding_screen.dart';
import '../../features/onboarding/presentation/screens/ready_screen.dart';
import '../../features/onboarding/presentation/screens/under_age_screen.dart';
import '../../features/onboarding/providers/onboarding_controller.dart';
import '../../features/preferences/presentation/screens/preferences_screen.dart';
import '../../features/profile/presentation/screens/profile_setup_screen.dart';
import '../../features/profile/presentation/screens/profile_tab_screen.dart';
import 'home_shell.dart';
import '../theme/transitions.dart';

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

  /// "You're ready" after the last setup step.
  static const ready = '/ready';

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

  // Activities tab (STEP 7): Explore, Bookings and Plans share the tab.
  static const activities = '/activities';
  static const bookings = '/bookings';
  // Full-screen pages (outside the tabs).
  static String activity(int id) => '/activity/$id';
  static String bookActivity(int id) => '/activity/$id/book';
  static String booking(int id) => '/booking/$id';
  static String bookingConfirmed(int id) => '/booking/$id/confirmed';
  static const wallet = '/wallet';
  static const availability = '/availability';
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
  static const adminPanel = '/admin-panel';
  // Full-screen routes (outside the tabs), so they can be opened from any
  // screen, including each other, without stacking the tab shell twice.
  static const blockedUsers = '/blocked-users';
  static const privacy = '/privacy';
  static const notifications = '/notifications';
  static const verification = '/verification';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const editPreferences = '/profile/preferences';
  static const changePassword = '/profile/change-password';
  static const settings = '/profile/settings';
  static String mutual(int connectionId) =>
      '/mutual/$connectionId'; // extra: ConnectionDetail

  /// Component gallery (debug and profile builds only; see [devRoutesEnabled]).
  static const devComponents = '/dev/components';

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
      activities,
      bookings,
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

/// Developer screens exist in debug and profile builds of the dev and
/// staging flavors, never in release builds or the prod flavor.
const devRoutesEnabled = !kReleaseMode && Flavor.current != Flavor.prod;

/// Where a request for [location] should go, given the session. Pure, so
/// it is unit-tested on its own.
String? resolveRedirect({
  required String location,
  required AuthState auth,
  required AsyncValue<bool> onboardingSeen,
  bool allowDevRoutes = devRoutesEnabled,
}) {
  // The gallery needs no account, so it opens straight away.
  if (allowDevRoutes && location == AppRoutes.devComponents) return null;
  if (auth is AuthRestoring || onboardingSeen.isLoading) {
    return location == AppRoutes.splash ? null : AppRoutes.splash;
  }
  final isPublic = AppRoutes.public.contains(location);
  if (auth is AuthSignedIn) {
    // A moderator-only account (made with `npm run create-admin`; no dating
    // profile) opens only the admin panel.
    if (auth.user.isAdmin && !auth.profileComplete) {
      return location == AppRoutes.adminPanel ? null : AppRoutes.adminPanel;
    }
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
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const SplashScreen()),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const OnboardingScreen()),
      ),
      GoRoute(
        path: AppRoutes.ageCheck,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const AgeGateScreen()),
      ),
      GoRoute(
        path: AppRoutes.underAge,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const UnderAgeScreen()),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          RegisterScreen(dateOfBirth: state.uri.queryParameters['dob']),
        ),
      ),
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          LoginScreen(
            initialEmail: state.uri.queryParameters['email'],
            notice: state.uri.queryParameters['notice'],
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.verifyEmail,
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          VerifyEmailScreen(email: state.uri.queryParameters['email']),
        ),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          ResetPasswordScreen(email: state.uri.queryParameters['email']),
        ),
      ),
      GoRoute(
        path: AppRoutes.setup,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const ProfileSetupScreen()),
      ),
      GoRoute(
        path: AppRoutes.ready,
        pageBuilder: (context, state) =>
            BhetTransitions.fadeScale(state, const ReadyScreen()),
      ),
      GoRoute(
        path: AppRoutes.preferences,
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          PreferencesScreen(setup: state.uri.queryParameters['setup'] == '1'),
        ),
      ),
      GoRoute(
        path: '/meetups/:id',
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          MeetupDetailScreen(
            meetupId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
          ),
        ),
      ),
      GoRoute(
        path: '/plan-meetup/:id',
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          PlanMeetupScreen(
            connectionId: _id(state),
            replacesPlanId: int.tryParse(
              state.uri.queryParameters['replaces'] ?? '',
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.report,
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          ReportScreen(
            target: state.extra is SafetyTarget
                ? state.extra as SafetyTarget
                : null,
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.safetyCenter,
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          SafetyCenterScreen(
            helpForMeetupId: int.tryParse(
              state.uri.queryParameters['meetup'] ?? '',
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/checkin/:id',
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, CheckinScreen(meetupId: _id(state))),
      ),
      GoRoute(
        path: AppRoutes.trustedContacts,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const TrustedContactsScreen()),
      ),
      GoRoute(
        path: AppRoutes.notificationSettings,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const NotificationSettingsScreen()),
      ),
      GoRoute(
        path: AppRoutes.exportData,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const ExportDataScreen()),
      ),
      GoRoute(
        path: AppRoutes.deleteAccount,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const DeleteAccountScreen()),
      ),
      GoRoute(
        path: AppRoutes.adminPanel,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const AdminPanelScreen()),
      ),
      GoRoute(
        path: AppRoutes.about,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const AboutScreen()),
      ),
      GoRoute(
        path: AppRoutes.blockedUsers,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const BlockedUsersScreen()),
      ),
      GoRoute(
        path: '/activity/:id',
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          ActivityDetailScreen(activityId: _id(state)),
        ),
        routes: [
          GoRoute(
            path: 'book',
            pageBuilder: (context, state) => BhetTransitions.page(
              state,
              BookingFlowScreen(activityId: _id(state)),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/booking/:id',
        pageBuilder: (context, state) => BhetTransitions.page(
          state,
          BookingDetailScreen(bookingId: _id(state)),
        ),
        routes: [
          GoRoute(
            path: 'confirmed',
            pageBuilder: (context, state) => BhetTransitions.fadeScale(
              state,
              BookingConfirmedScreen(bookingId: _id(state)),
            ),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.wallet,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const WalletScreen()),
      ),
      GoRoute(
        path: AppRoutes.availability,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const AvailabilityScreen()),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const NotificationsScreen()),
      ),
      GoRoute(
        path: AppRoutes.privacy,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const PrivacySecurityScreen()),
      ),
      GoRoute(
        path: AppRoutes.verification,
        pageBuilder: (context, state) =>
            BhetTransitions.page(state, const VerificationScreen()),
      ),
      if (devRoutesEnabled)
        GoRoute(
          path: AppRoutes.devComponents,
          pageBuilder: (context, state) =>
              BhetTransitions.page(state, const ComponentGalleryScreen()),
        ),
      GoRoute(
        path: '/mutual/:id',
        pageBuilder: (context, state) => BhetTransitions.fadeScale(
          state,
          MutualScreen(
            connectionId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
            connection: state.extra is ConnectionDetail
                ? state.extra as ConnectionDetail
                : null,
          ),
        ),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, navigationShell) => BhetTransitions.page(
          state,
          HomeShell(navigationShell: navigationShell),
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.discover,
                pageBuilder: (context, state) =>
                    BhetTransitions.page(state, const DiscoverScreen()),
                routes: [
                  GoRoute(
                    path: 'profile',
                    pageBuilder: (context, state) => BhetTransitions.page(
                      state,
                      ProfileDetailScreen(
                        card: state.extra is DiscoveryCard
                            ? state.extra as DiscoveryCard
                            : null,
                      ),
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
                pageBuilder: (context, state) =>
                    BhetTransitions.page(state, const ConnectionsScreen()),
                routes: [
                  GoRoute(
                    path: ':id',
                    pageBuilder: (context, state) => BhetTransitions.page(
                      state,
                      ChatScreen(connectionId: _id(state)),
                    ),
                    routes: [
                      GoRoute(
                        path: 'profile',
                        pageBuilder: (context, state) => BhetTransitions.page(
                          state,
                          ConnectionDetailScreen(connectionId: _id(state)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          // Activities tab: Explore (first, the tab's start), Bookings, Plans.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.activities,
                pageBuilder: (context, state) =>
                    BhetTransitions.instant(state, const ActivitiesScreen()),
              ),
              GoRoute(
                path: AppRoutes.bookings,
                pageBuilder: (context, state) =>
                    BhetTransitions.instant(state, const MyBookingsScreen()),
              ),
              GoRoute(
                path: AppRoutes.plans,
                pageBuilder: (context, state) =>
                    BhetTransitions.instant(state, const PlansScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                pageBuilder: (context, state) =>
                    BhetTransitions.page(state, const ProfileTabScreen()),
                routes: [
                  GoRoute(
                    path: 'edit',
                    pageBuilder: (context, state) => BhetTransitions.page(
                      state,
                      const ProfileSetupScreen(editing: true),
                    ),
                  ),
                  GoRoute(
                    path: 'preferences',
                    pageBuilder: (context, state) =>
                        BhetTransitions.page(state, const PreferencesScreen()),
                  ),
                  GoRoute(
                    path: 'change-password',
                    pageBuilder: (context, state) => BhetTransitions.page(
                      state,
                      const ChangePasswordScreen(),
                    ),
                  ),
                  GoRoute(
                    path: 'settings',
                    pageBuilder: (context, state) =>
                        BhetTransitions.page(state, const SettingsScreen()),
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
