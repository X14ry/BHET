import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../data/models/meetup_models.dart';

/// "Sat, Nov 28 4:00 PM" in the phone's time zone.
String meetupTime(DateTime at) =>
    DateFormat.MMMEd().add_jm().format(at.toLocal());

IconData venueIcon(VenueCategory category) => switch (category) {
  VenueCategory.cafe => Icons.local_cafe_outlined,
  VenueCategory.park => Icons.park_outlined,
  VenueCategory.restaurant => Icons.restaurant_outlined,
  VenueCategory.museum => Icons.museum_outlined,
  VenueCategory.library => Icons.local_library_outlined,
  VenueCategory.mall => Icons.storefront_outlined,
  VenueCategory.other => Icons.place_outlined,
};

/// Status as text + icon (never colour alone).
class MeetupStatusChip extends StatelessWidget {
  const MeetupStatusChip({super.key, required this.status});

  final MeetupStatus status;

  @override
  Widget build(BuildContext context) {
    final icon = switch (status) {
      MeetupStatus.proposed => Icons.schedule,
      MeetupStatus.accepted => Icons.check_circle_outline,
      MeetupStatus.declined => Icons.cancel_outlined,
      MeetupStatus.cancelled => Icons.event_busy_outlined,
      MeetupStatus.completed => Icons.task_alt,
    };
    return Chip(
      avatar: Icon(icon, size: 18),
      label: Text(status.label),
      visualDensity: VisualDensity.compact,
    );
  }
}

/// A plan in a list or at the top of a chat.
class MeetupCard extends StatelessWidget {
  const MeetupCard({super.key, required this.meetup, this.onTap});

  final Meetup meetup;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final venue = meetup.venue;
    final hint = meetup.awaitingMyAnswer
        ? S.theyProposed
        : (meetup.status == MeetupStatus.proposed && meetup.proposedByMe
              ? S.waitingForAnswer
              : null);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Spacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(venueIcon(venue.category), size: 32),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(venue.name, style: theme.textTheme.titleMedium),
                    Text('${venue.area.label} · ${venue.category.label}'),
                    Text(
                      meetupTime(meetup.scheduledAt),
                      style: theme.textTheme.titleSmall,
                    ),
                    if (meetup.otherName != null)
                      Text(S.meetupWith(meetup.otherName!)),
                    const SizedBox(height: Spacing.xs),
                    Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        MeetupStatusChip(status: meetup.status),
                        if (hint != null)
                          Text(
                            hint,
                            style: meetup.awaitingMyAnswer
                                ? theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  )
                                : null,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
