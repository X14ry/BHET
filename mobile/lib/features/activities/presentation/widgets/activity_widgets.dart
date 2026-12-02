import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_segmented.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../data/models/activity_models.dart';

/// "Sat 14 Dec · 5:30 PM" in the phone's time zone.
String sessionLabel(DateTime at) =>
    DateFormat('EEE d MMM · h:mm a').format(at.toLocal());

String dayLabel(DateTime at) => DateFormat('EEEE d MMMM').format(at.toLocal());

String timeLabel(DateTime at) => DateFormat.jm().format(at.toLocal());

/// "Explore | Bookings | Plans" at the top of the Activities tab. Each is
/// its own screen in the tab, so the back button and links keep working.
class ActivitiesTabSwitcher extends StatelessWidget {
  const ActivitiesTabSwitcher({super.key, required this.current});

  /// 0 Explore, 1 Bookings, 2 Plans.
  final int current;

  @override
  Widget build(BuildContext context) {
    const routes = [AppRoutes.activities, AppRoutes.bookings, AppRoutes.plans];
    return BhetSegmentedControl<int>(
      segments: const [
        BhetSegment(value: 0, label: S.exploreSegment),
        BhetSegment(value: 1, label: S.bookingsSegment),
        BhetSegment(value: 2, label: S.tabPlans),
      ],
      selected: current,
      onChanged: (i) {
        if (i != current) context.go(routes[i]);
      },
    );
  }
}

/// A booking's status as icon + words + colour.
class BookingStatusBadge extends StatelessWidget {
  const BookingStatusBadge({super.key, required this.status});

  final BookingStatus status;

  @override
  Widget build(BuildContext context) => StatusBadge(
    label: status.label,
    icon: switch (status) {
      BookingStatus.confirmed => Icons.check_circle_outline_rounded,
      BookingStatus.pendingPayment => Icons.schedule_rounded,
      BookingStatus.cancelled => Icons.cancel_outlined,
      BookingStatus.expired => Icons.timer_off_outlined,
    },
    tone: switch (status) {
      BookingStatus.confirmed => BadgeTone.success,
      BookingStatus.pendingPayment => BadgeTone.warning,
      BookingStatus.cancelled || BookingStatus.expired => BadgeTone.neutral,
    },
  );
}

/// Builds the venue map. Tests replace it (no network tiles there).
typedef VenueMapBuilder = Widget Function(
  BuildContext context,
  ActivityVenue venue,
);

final venueMapBuilderProvider = Provider<VenueMapBuilder>(
  (ref) =>
      (context, venue) => VenueMap(venue: venue),
);

/// OpenStreetMap with a pink pin on the venue (a public place).
class VenueMap extends StatelessWidget {
  const VenueMap({super.key, required this.venue});

  final ActivityVenue venue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final point = LatLng(venue.latitude!, venue.longitude!);
    return Semantics(
      label: '${S.meetingPoint}: ${venue.place}',
      image: true,
      excludeSemantics: true,
      child: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: point,
              initialZoom: 16,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.bhet.bhet',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: point,
                    width: 44,
                    height: 44,
                    alignment: Alignment.topCenter,
                    child: Icon(
                      Icons.location_on_rounded,
                      size: 44,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            right: Spacing.xs,
            bottom: Spacing.xs,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                child: Text(
                  S.mapAttribution,
                  style: TextStyle(fontSize: 10, color: Colors.black87),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The month title of a calendar. table_calendar makes the title tappable,
/// so it gets a 48 dp tall target like every other tappable thing.
Widget calendarMonthTitle(BuildContext context, DateTime day) => ConstrainedBox(
  constraints: const BoxConstraints(minHeight: 48),
  child: Center(
    child: Text(
      DateFormat.yMMMM().format(day),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleMedium,
    ),
  ),
);

/// Calendar header: centred month, labelled arrows (table_calendar's own
/// arrows have no words for screen readers).
const calendarHeaderStyle = HeaderStyle(
  formatButtonVisible: false,
  titleCentered: true,
  leftChevronIcon: Icon(
    Icons.chevron_left_rounded,
    semanticLabel: S.previousMonth,
  ),
  rightChevronIcon: Icon(
    Icons.chevron_right_rounded,
    semanticLabel: S.nextMonth,
  ),
);
