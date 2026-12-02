import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/submit_notifier.dart';
import '../data/models/identity_verification.dart';
import '../data/repository/verification_repository.dart';

/// The signed-in user's (demo) identity verification.
final identityVerificationProvider =
    FutureProvider.autoDispose<IdentityVerification>(
      (ref) => ref.watch(verificationRepositoryProvider).get(),
    );

/// Marks steps done and submits; the shown verification reloads after each.
class VerificationActions extends SubmitNotifier<IdentityVerification> {
  VerificationRepository get _repo => ref.read(verificationRepositoryProvider);

  Future<IdentityVerification?> completeStep(VerificationStep step) =>
      run(() async {
        final result = await _repo.completeStep(step);
        ref.invalidate(identityVerificationProvider);
        return result;
      });

  Future<IdentityVerification?> submit() => run(() async {
    final result = await _repo.submit();
    ref.invalidate(identityVerificationProvider);
    return result;
  });
}

final verificationActionsProvider =
    NotifierProvider.autoDispose<
      VerificationActions,
      AsyncValue<IdentityVerification?>
    >(VerificationActions.new);
