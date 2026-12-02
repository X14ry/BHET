import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/link_tile.dart';
import '../../data/models/identity_verification.dart';
import '../../providers/verification_providers.dart';

/// The "Identity verification" row (Safety center, Privacy & security),
/// with the current status as its subtitle once it has loaded.
class VerificationLink extends ConsumerWidget {
  const VerificationLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(identityVerificationProvider).value?.status;
    return LinkTile(
      icon: Icons.verified_user_outlined,
      title: S.identityVerification,
      subtitle: switch (status) {
        null => null,
        VerificationStatus.notStarted => S.verificationNotVerified,
        VerificationStatus.pending => S.verificationPending,
        VerificationStatus.verified => S.verificationVerified,
        VerificationStatus.rejected => S.verificationRejected,
      },
      onTap: () => context.push(AppRoutes.verification),
    );
  }
}
