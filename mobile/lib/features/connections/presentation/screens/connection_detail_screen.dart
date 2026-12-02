import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/intention_badge.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/photo_hero.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../safety/data/models/safety_models.dart';
import '../../../safety/presentation/widgets/safety_sheet.dart';
import '../../providers/connections_providers.dart';
import '../widgets/connection_widgets.dart';

/// The other person of a connection: photos, intention, area, shared
/// interests and conversation starters, with the shield menu. Opened from
/// the chat's title.
class ConnectionDetailScreen extends ConsumerWidget {
  const ConnectionDetailScreen({super.key, required this.connectionId});

  final int connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(connectionDetailProvider(connectionId));
    return Scaffold(
      appBar: AppBar(
        title: Text(detail.value?.otherUser.displayName ?? ''),
        actions: [
          if (detail.value case final d?)
            SafetyShieldButton(
              target: SafetyTarget(
                userId: d.otherUser.userId,
                displayName: d.otherUser.displayName,
                connectionId: connectionId,
              ),
              afterEnded: () => context.go(AppRoutes.connections),
            ),
        ],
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
          return RefreshIndicator(
            onRefresh: () =>
                ref.refresh(connectionDetailProvider(connectionId).future),
            child: FormPage(
              children: [
                if (other.photos.isNotEmpty)
                  SizedBox(
                    height: 280,
                    child: PageView(
                      children: [
                        for (final (index, photo) in other.photos.indexed)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.xs,
                            ),
                            // The first photo continues the chat avatar.
                            child: PhotoHero(
                              tag: index == 0
                                  ? HeroTags.chatPhoto(connectionId)
                                  : null,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: NetworkPhoto(
                                  url: photo.url,
                                  semanticLabel:
                                      'Photo ${index + 1} of ${other.photos.length} of ${other.displayName}',
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  Center(
                    child: PhotoHero(
                      tag: HeroTags.chatPhoto(connectionId),
                      child: UserAvatar(name: other.displayName, radius: 56),
                    ),
                  ),
                const SizedBox(height: Spacing.lg),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '${other.displayName}, ${other.age}',
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    IntentionBadge(intention: detail.intention),
                  ],
                ),
                if (other.areaLabel != null) ...[
                  const SizedBox(height: Spacing.xs),
                  Row(
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        size: 18,
                        semanticLabel: 'Area',
                      ),
                      const SizedBox(width: Spacing.xs),
                      Expanded(child: Text(other.areaLabel!)),
                    ],
                  ),
                ],
                const SizedBox(height: Spacing.lg),
                SharedInterestChips(detail: detail),
                const SizedBox(height: Spacing.lg),
                IcebreakerList(icebreakers: detail.icebreakers),
              ],
            ),
          );
        },
      ),
    );
  }
}
