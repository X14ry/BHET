import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../connectivity/connectivity.dart';
import '../l10n/app_strings.dart';
import '../theme/colors.dart';
import '../theme/spacing.dart';

/// Wraps every screen (MaterialApp.builder). While the phone is offline a
/// banner sits above the screen, with icon + text (never colour alone),
/// and screen readers hear it once when it appears.
class OfflineAware extends ConsumerWidget {
  const OfflineAware({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(isOnlineProvider).value ?? true;
    // The same structure online and offline (the app is keyed), so going
    // offline never rebuilds the screens or loses what was typed.
    return Column(
      children: [
        if (!online) const OfflineBanner(),
        Expanded(
          key: const ValueKey('app'),
          // Its own semantics container: routes use BlockSemantics, which
          // would otherwise hide the banner (painted before them) from
          // screen readers.
          child: Semantics(
            container: true,
            // When shown, the banner covers the status bar area.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: !online,
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = theme.extension<StatusColors>() ?? StatusColors.light;
    return Material(
      color: status.warning,
      child: SafeArea(
        bottom: false,
        // Its own node (it sits outside every Scaffold), so screen readers
        // announce it as a live region.
        child: Semantics(
          container: true,
          liveRegion: true,
          label: S.offlineBanner,
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.md,
              vertical: Spacing.sm,
            ),
            child: Row(
              children: [
                Icon(Icons.wifi_off, color: status.onWarning),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Text(
                    S.offlineBanner,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: status.onWarning,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
