import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../safety/data/models/safety_models.dart';
import '../../../safety/presentation/widgets/safety_sheet.dart';
import '../../data/models/discovery_models.dart';
import '../widgets/discovery_card_view.dart';

/// Full profile of a discovery card: all photos, the whole bio, and the
/// same Pass / Hide / Like actions, and the shield menu.
class ProfileDetailScreen extends ConsumerWidget {
  const ProfileDetailScreen({super.key, required this.card});

  /// Passed from the card; null if the screen is opened without one.
  final DiscoveryCard? card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = this.card;
    if (card == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyView(
          icon: Icons.person_search_outlined,
          title: 'Profile not available',
          message: 'Open profiles from the Discover tab.',
          actionLabel: 'Back',
          onAction: () => context.pop(),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(card.displayName),
        actions: [
          SafetyShieldButton(
            target: SafetyTarget(
              userId: card.userId,
              displayName: card.displayName,
            ),
            onHide: () => sendInteraction(
              context,
              ref,
              card,
              InteractionType.hide,
              afterAction: () => context.pop(),
            ),
            afterEnded: () => context.pop(),
          ),
        ],
      ),
      body: FormPage(
        children: [
          if (card.photos.isNotEmpty)
            SizedBox(
              height: 320,
              child: PageView(
                children: [
                  for (final (index, photo) in card.photos.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.xs,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: NetworkPhoto(
                          url: photo.url,
                          semanticLabel:
                              'Photo ${index + 1} of ${card.photos.length} of ${card.displayName}',
                        ),
                      ),
                    ),
                ],
              ),
            )
          else
            Center(child: UserAvatar(name: card.displayName, radius: 56)),
          const SizedBox(height: Spacing.lg),
          CardDetails(card: card),
          const SizedBox(height: Spacing.xl),
          CardActions(card: card, afterAction: () => context.pop()),
        ],
      ),
    );
  }
}
