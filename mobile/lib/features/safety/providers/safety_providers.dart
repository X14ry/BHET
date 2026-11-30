import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/submit_notifier.dart';
import '../../connections/providers/connections_providers.dart';
import '../../discovery/providers/discovery_providers.dart';
import '../../meetups/providers/meetups_providers.dart';
import '../data/models/safety_models.dart';
import '../data/repository/safety_repository.dart';

final reportReasonsProvider = FutureProvider<List<ReportReason>>(
  (ref) => ref.watch(safetyRepositoryProvider).reportReasons(),
);

final blockedUsersProvider = FutureProvider.autoDispose<List<BlockedUser>>(
  (ref) => ref.watch(safetyRepositoryProvider).blocks(),
);

/// Unmatch, block, report and unblock. After each, the lists that could
/// still show the person are refreshed and their card leaves discovery.
class SafetyActions extends SubmitNotifier<bool> {
  SafetyRepository get _repo => ref.read(safetyRepositoryProvider);

  void _forget(int userId) {
    if (ref.read(discoveryFeedProvider.exists)) {
      ref.read(discoveryFeedProvider.notifier).drop(userId);
    }
    ref.invalidate(connectionsProvider);
    ref.invalidate(myMeetupsProvider);
    ref.invalidate(blockedUsersProvider);
  }

  Future<bool?> unmatch(SafetyTarget target) => run(() async {
    await _repo.unmatch(target.connectionId!);
    _forget(target.userId);
    return true;
  });

  Future<bool?> block(SafetyTarget target) => run(() async {
    await _repo.block(target.userId);
    _forget(target.userId);
    return true;
  });

  /// Returns whether the person was blocked as well.
  Future<bool?> report(
    SafetyTarget target, {
    required String reason,
    String? details,
    required bool alsoBlock,
  }) => run(() async {
    final blocked = await _repo.report(
      userId: target.userId,
      reason: reason,
      details: details,
      connectionId: target.connectionId,
      alsoBlock: alsoBlock,
    );
    if (blocked) _forget(target.userId);
    return blocked;
  });

  Future<bool?> unblock(int userId) => run(() async {
    await _repo.unblock(userId);
    ref.invalidate(blockedUsersProvider);
    return true;
  });
}

final safetyActionsProvider =
    NotifierProvider.autoDispose<SafetyActions, AsyncValue<bool?>>(
      SafetyActions.new,
    );
