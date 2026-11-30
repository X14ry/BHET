import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/spacing.dart';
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

/// Development builds only: the server returns the emailed code (email is
/// simulated), and this shows it so the flow can be demonstrated.
class DevOtpBanner extends ConsumerWidget {
  const DevOtpBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref.watch(devOtpHintProvider);
    if (code == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.md),
      child: StatusBanner(kind: StatusKind.info, message: S.devOtp(code)),
    );
  }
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
