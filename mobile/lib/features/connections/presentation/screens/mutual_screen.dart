import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/intention_badge.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/state_views.dart';
import '../../data/models/connection_models.dart';
import '../../providers/connections_providers.dart';
import '../widgets/connection_widgets.dart';

/// "It's mutual!" after both people liked each other: shared interests and
/// conversation starters. Uses the connection from the like response, or
/// loads it by id.
class MutualScreen extends ConsumerWidget {
  const MutualScreen({super.key, required this.connectionId, this.connection});

  final int connectionId;
  final ConnectionDetail? connection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final given = connection;
    final detail = given != null
        ? AsyncData(given)
        : ref.watch(connectionDetailProvider(connectionId));
    return Scaffold(
      appBar: AppBar(
        leading: CloseButton(onPressed: () => context.go(AppRoutes.discover)),
        title: const Text(S.itsMutual),
      ),
      body: detail.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(connectionDetailProvider(connectionId)),
        ),
        data: (detail) {
          final other = detail.otherUser;
          final theme = Theme.of(context);
          return FormPage(
            children: [
              const SizedBox(height: Spacing.md),
              Center(
                child: UserAvatar(
                  name: other.displayName,
                  photoUrl: other.photoUrl,
                  radius: 56,
                ),
              ),
              const SizedBox(height: Spacing.md),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  S.itsMutual,
                  style: theme.textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                S.mutualBody(other.displayName),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: Spacing.sm),
              Center(child: IntentionBadge(intention: detail.intention)),
              const SizedBox(height: Spacing.lg),
              SharedInterestChips(detail: detail),
              const SizedBox(height: Spacing.lg),
              IcebreakerList(icebreakers: detail.icebreakers),
              const SizedBox(height: Spacing.lg),
              PrimaryButton(
                label: S.sayHelloAction,
                onPressed: () =>
                    context.go(AppRoutes.connectionDetail(detail.id)),
              ),
              const SizedBox(height: Spacing.sm),
              OutlinedButton(
                onPressed: () => context.go(AppRoutes.discover),
                child: const Text(S.keepDiscovering),
              ),
            ],
          );
        },
      ),
    );
  }
}
