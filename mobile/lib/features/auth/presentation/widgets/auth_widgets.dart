import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/flavor.dart';
import '../../../../core/dev/dev_strings.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../providers/auth_controller.dart';
import '../../providers/auth_forms.dart';

/// Shows a form's server error, unless it was already shown next to a field.
class ApiErrorBanner extends StatelessWidget {
  const ApiErrorBanner({
    super.key,
    required this.error,
    this.fieldPaths = const [],
  });

  final Object? error;

  /// Fields that display their own server error (then no banner is needed).
  final List<String> fieldPaths;

  @override
  Widget build(BuildContext context) {
    final api = error is ApiException ? error as ApiException : null;
    if (error == null) return const SizedBox.shrink();
    final onlyFieldErrors =
        api != null &&
        api.details.isNotEmpty &&
        api.details.every((d) => fieldPaths.contains(d.path));
    if (onlyFieldErrors) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.md),
      child: StatusBanner(
        kind: StatusKind.error,
        message: api?.message ?? S.unknownError,
      ),
    );
  }
}

/// Dev flavor only: a server with NODE_ENV=development returns the emailed
/// code (email is simulated), and this shows it so the flow can be
/// demonstrated. Other flavors never show it, whatever the server sends.
class DevOtpBanner extends ConsumerWidget {
  const DevOtpBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!kDevTools) return const SizedBox.shrink();
    final code = ref.watch(devOtpHintProvider);
    if (code == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.md),
      child: StatusBanner(
        kind: StatusKind.info,
        message: DevStrings.devOtp(code),
      ),
    );
  }
}

/// The "I agree to the community guidelines" checkbox on sign-up, with a
/// link that opens the guidelines. Unticked on submit, it shows an error
/// in red text with an icon.
class GuidelinesConsent extends StatelessWidget {
  const GuidelinesConsent({
    super.key,
    required this.value,
    required this.onChanged,
    this.showError = false,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool showError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CheckboxListTile(
          value: value,
          onChanged: (checked) => onChanged(checked ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(S.agreeGuidelines, style: theme.textTheme.bodyMedium),
          isError: showError,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () => showGuidelines(context),
            child: const Text(S.readGuidelines),
          ),
        ),
        if (showError)
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                Icon(Icons.error_outline, size: 18, color: scheme.error),
                const SizedBox(width: Spacing.xs),
                Expanded(
                  child: Text(
                    S.agreeGuidelinesRequired,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The community guidelines in a bottom sheet (readable before signing up,
/// when the About screen is not reachable yet).
Future<void> showGuidelines(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final theme = Theme.of(context);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            0,
            Spacing.lg,
            Spacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  S.guidelinesTitle,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: Spacing.md),
              for (final (title, body) in S.guidelines) ...[
                BhetCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      const SizedBox(height: Spacing.xs),
                      Text(body),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.sm + 4),
              ],
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(S.close),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Server field error for [path] when the form's error has one.
String? serverFieldError(Object? error, String path) =>
    error is ApiException ? error.fieldError(path) : null;

/// Asks first, then logs out (the router then shows the login screen).
Future<void> confirmLogout(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('${S.logOut}?'),
      content: const Text(S.logOutBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text(S.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text(S.logOut),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await ref.read(authControllerProvider.notifier).logout();
  }
}
