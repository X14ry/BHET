import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/realtime_providers.dart';
import '../../../core/utils/submit_notifier.dart';
import '../data/models/meetup_models.dart';
import '../data/repository/meetups_repository.dart';

const _meetupEvents = {'meetup:updated', 'connection:removed'};

/// The Plans tab: open plans (proposed or accepted), soonest first.
final myMeetupsProvider = FutureProvider.autoDispose<List<Meetup>>((ref) {
  refreshOnEvents(ref, _meetupEvents);
  return ref.watch(meetupsRepositoryProvider).forMine();
});

/// All plans of one chat, newest first.
final connectionMeetupsProvider = FutureProvider.autoDispose
    .family<List<Meetup>, int>((ref, connectionId) {
      refreshOnEvents(
        ref,
        _meetupEvents,
        where: (e) => e.data['connectionId'] == connectionId,
      );
      return ref.watch(meetupsRepositoryProvider).forConnection(connectionId);
    });

final meetupProvider = FutureProvider.autoDispose.family<Meetup, int>((
  ref,
  id,
) {
  refreshOnEvents(
    ref,
    _meetupEvents,
    where: (e) => e.data['id'] == id || e.name == 'connection:removed',
  );
  return ref.watch(meetupsRepositoryProvider).get(id);
});

@immutable
class VenueFilter {
  const VenueFilter({this.areaId, this.category});

  final int? areaId;
  final VenueCategory? category;

  @override
  bool operator ==(Object other) =>
      other is VenueFilter &&
      other.areaId == areaId &&
      other.category == category;

  @override
  int get hashCode => Object.hash(areaId, category);
}

final venuesProvider = FutureProvider.autoDispose
    .family<List<Venue>, VenueFilter>(
      (ref, filter) => ref
          .watch(meetupsRepositoryProvider)
          .venues(areaId: filter.areaId, category: filter.category),
    );

void _refreshPlans(Ref ref, int connectionId, [int? planId]) {
  ref.invalidate(myMeetupsProvider);
  ref.invalidate(connectionMeetupsProvider(connectionId));
  if (planId != null) ref.invalidate(meetupProvider(planId));
}

/// Proposes a plan, or a change to an open one ([replacesPlanId]).
class MeetupProposer extends SubmitNotifier<Meetup> {
  Future<Meetup?> propose({
    required int connectionId,
    required int venueId,
    required DateTime scheduledAt,
    String? note,
    int? replacesPlanId,
  }) => run(() async {
    final plan = await ref
        .read(meetupsRepositoryProvider)
        .propose(
          connectionId: connectionId,
          venueId: venueId,
          scheduledAt: scheduledAt,
          note: note,
          replacesPlanId: replacesPlanId,
        );
    _refreshPlans(ref, connectionId, replacesPlanId);
    return plan;
  });
}

final meetupProposerProvider =
    NotifierProvider.autoDispose<MeetupProposer, AsyncValue<Meetup?>>(
      MeetupProposer.new,
    );

/// Accept / decline / cancel / complete.
class MeetupActor extends SubmitNotifier<Meetup> {
  Future<Meetup?> act(Meetup plan, MeetupAction action) => run(() async {
    final updated = await ref
        .read(meetupsRepositoryProvider)
        .act(plan.id, action);
    _refreshPlans(ref, plan.connectionId, plan.id);
    return updated;
  });
}

final meetupActorProvider =
    NotifierProvider.autoDispose<MeetupActor, AsyncValue<Meetup?>>(
      MeetupActor.new,
    );

/// Loads the text for the share sheet.
class PlanSharer extends SubmitNotifier<String> {
  Future<String?> load(int planId) =>
      run(() => ref.read(meetupsRepositoryProvider).shareText(planId));
}

final planSharerProvider =
    NotifierProvider.autoDispose<PlanSharer, AsyncValue<String?>>(
      PlanSharer.new,
    );
