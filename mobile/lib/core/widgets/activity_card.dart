import 'package:flutter/material.dart';

import '../theme/spacing.dart';
import 'avatar_stack.dart';
import 'bhet_card.dart';
import 'network_photo.dart';
import 'photo_hero.dart';
import 'price_tag.dart';

/// A row in the Activities list: a rounded thumbnail, then title, date,
/// place, who has joined and the price. The whole card opens the activity.
class ActivityCard extends StatelessWidget {
  const ActivityCard({
    super.key,
    required this.title,
    required this.dateLabel,
    required this.place,
    this.imageUrl,
    this.price,
    this.participants = const [],
    this.participantCount,
    this.onTap,
    this.art,
    this.badge,
    this.heroTag,
  });

  final String title;

  /// "Sat 14 Dec · 5:30 PM".
  final String dateLabel;

  /// Venue and area, e.g. "Shivapuri trailhead, Budhanilkantha".
  final String place;
  final String? imageUrl;

  /// Rupees; null or 0 is free.
  final num? price;
  final List<AvatarPerson> participants;
  final int? participantCount;
  final VoidCallback? onTap;

  /// Shown instead of a photo when there is no [imageUrl] (an [ActivityArt]).
  final Widget? art;

  /// A small extra under the price, such as "Fits my time".
  final Widget? badge;

  /// When set, the picture flies to the activity it opens ([PhotoHero]).
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final count = participantCount ?? participants.length;

    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: Spacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: Spacing.xs),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );

    return BhetCard(
      onTap: onTap,
      padding: const EdgeInsets.all(Spacing.sm + 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PhotoHero(
            tag: heroTag,
            child: ClipRRect(
              borderRadius: Radii.inputAll,
              child: SizedBox.square(
                dimension: 88,
                child: imageUrl == null && art != null
                    ? art
                    : imageUrl == null
                    ? ColoredBox(
                        color: scheme.secondaryContainer,
                        child: Icon(
                          Icons.landscape_rounded,
                          size: 36,
                          color: scheme.secondary,
                          semanticLabel: 'No picture',
                        ),
                      )
                    : NetworkPhoto(url: imageUrl!, semanticLabel: title),
              ),
            ),
          ),
          const SizedBox(width: Spacing.sm + 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                line(Icons.calendar_today_rounded, dateLabel),
                line(Icons.place_outlined, place),
                const SizedBox(height: Spacing.sm),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PriceTag(amount: price),
                    ?badge,
                    if (count > 0)
                      AvatarStack(
                        people: participants,
                        total: count,
                        radius: 12,
                        maxVisible: 3,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
