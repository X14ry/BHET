import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/connections/providers/connections_providers.dart';
import '../../features/meetups/presentation/widgets/plan_picker_sheet.dart';
import '../l10n/app_strings.dart';
import '../realtime/realtime_providers.dart';
import '../widgets/bhet_bottom_nav.dart';

/// The signed-in app's bottom bar (Figma): Discover, Chats | pink "Plan to
/// meet" | Activities (Explore, Bookings, Plans), Profile. Each tab keeps its own history; tapping the
/// open tab goes back to its start. Being here keeps the live connection
/// open and the unread count current.
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(realtimeClientProvider);
    final unread = ref.watch(totalUnreadProvider);
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: BhetBottomNav(
        currentIndex: navigationShell.currentIndex,
        onSelected: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
        centerAction: BhetNavAction(
          icon: Icons.add_rounded,
          label: S.planToMeet,
          onPressed: () => showPlanPicker(context),
        ),
        items: [
          const BhetNavItem(
            icon: Icons.explore_outlined,
            activeIcon: Icons.explore_rounded,
            label: S.tabDiscover,
          ),
          BhetNavItem(
            icon: Icons.chat_bubble_outline_rounded,
            activeIcon: Icons.chat_bubble_rounded,
            label: S.tabConnections,
            badgeCount: unread,
            tooltip: unread > 0
                ? '${S.tabConnections}, ${S.unread(unread)}'
                : null,
          ),
          const BhetNavItem(
            icon: Icons.local_activity_outlined,
            activeIcon: Icons.local_activity_rounded,
            label: S.tabActivities,
          ),
          const BhetNavItem(
            icon: Icons.person_outline_rounded,
            activeIcon: Icons.person_rounded,
            label: S.tabProfile,
          ),
        ],
      ),
    );
  }
}
