import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../data/models/profile_models.dart';
import '../../providers/profile_providers.dart';
import '../widgets/setup_steps.dart';

/// Stepped profile setup (basics -> intention -> interests -> photos/area)
/// with a progress bar. Starts at the first step the server still reports
/// as missing. With [editing] the same steps edit an existing profile.
class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key, this.editing = false});

  final bool editing;

  static const steps = [
    S.stepBasics,
    S.stepIntention,
    S.stepInterests,
    S.stepPhotosArea,
  ];

  /// Index of the step that fixes the first missing field.
  static int firstMissingStep(List<String> missing) {
    const stepOf = {
      'displayName': 0,
      'gender': 0,
      'intention': 1,
      'interests': 2,
      'area': 3,
    };
    for (final field in missing) {
      final step = stepOf[field];
      if (step != null) return step;
    }
    return 0;
  }

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  int? _step;
  bool _incompleteNotice = false;

  void _onSaved(MyProfile me) {
    final step = _step ?? 0;
    final last = step == ProfileSetupScreen.steps.length - 1;
    if (widget.editing) {
      showAppSnackBar(context, S.saved);
      if (last) {
        context.pop();
      } else {
        setState(() => _step = step + 1);
      }
      return;
    }
    if (!last) {
      setState(() => _step = step + 1);
    } else if (me.profileComplete) {
      context.go(AppRoutes.withQuery(AppRoutes.preferences, {'setup': '1'}));
    } else {
      setState(() {
        _step = ProfileSetupScreen.firstMissingStep(me.missing);
        _incompleteNotice = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meControllerProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.editing ? S.editProfileTitle : S.setupTitle),
        automaticallyImplyLeading: widget.editing,
        actions: [
          // Someone who stops halfway through setup can still sign out.
          if (!widget.editing)
            TextButton(
              onPressed: () => confirmLogout(context, ref),
              child: const Text(S.logOut),
            ),
        ],
      ),
      body: me.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(meControllerProvider),
        ),
        data: (profile) {
          final step = _step ??= widget.editing
              ? 0
              : ProfileSetupScreen.firstMissingStep(profile.missing);
          final total = ProfileSetupScreen.steps.length;
          final last = step == total - 1;
          final action = widget.editing ? S.save : (last ? S.finish : S.next);
          final body = switch (step) {
            0 => BasicsStep(
              key: const ValueKey(0),
              me: profile,
              onSaved: _onSaved,
              actionLabel: action,
            ),
            1 => IntentionStep(
              key: const ValueKey(1),
              me: profile,
              onSaved: _onSaved,
              actionLabel: action,
            ),
            2 => InterestsStep(
              key: const ValueKey(2),
              me: profile,
              onSaved: _onSaved,
              actionLabel: action,
            ),
            _ => PhotosAreaStep(
              key: const ValueKey(3),
              me: profile,
              onSaved: _onSaved,
              actionLabel: action,
            ),
          };
          return FormPage(
            children: [
              Semantics(
                label:
                    '${S.stepOf(step + 1, total)}: ${ProfileSetupScreen.steps[step]}',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      S.stepOf(step + 1, total),
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: Spacing.xs),
                    LinearProgressIndicator(
                      value: (step + 1) / total,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: Spacing.md),
                    Text(
                      ProfileSetupScreen.steps[step],
                      style: theme.textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Spacing.md),
              if (_incompleteNotice)
                const Padding(
                  padding: EdgeInsets.only(bottom: Spacing.md),
                  child: StatusBanner(
                    kind: StatusKind.warning,
                    message: S.profileHidden,
                  ),
                ),
              body,
              if (step > 0) ...[
                const SizedBox(height: Spacing.sm),
                TextButton(
                  onPressed: () => setState(() => _step = step - 1),
                  child: const Text(S.back),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
