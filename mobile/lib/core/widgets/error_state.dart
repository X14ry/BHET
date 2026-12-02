import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../network/api_exception.dart';
import '../theme/spacing.dart';
import 'bhet_button.dart';
import 'empty_state.dart';
import 'server_address_dialog.dart';

/// Something failed: a red icon circle, a title, the server's message and a
/// "Try again" button. Connection problems get a cloud icon and the title
/// "No connection", so they are recognisable at a glance.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.message,
    this.title,
    this.onRetry,
    this.isConnectivity = false,
  });

  /// Reads the message and kind from an [ApiException]; anything else
  /// shows a generic message.
  factory ErrorState.from(Object error, {Key? key, VoidCallback? onRetry}) {
    final api = error is ApiException ? error : null;
    return ErrorState(
      key: key,
      message: api?.message ?? S.unknownError,
      isConnectivity: api?.isConnectivity ?? false,
      onRetry: onRetry,
    );
  }

  final String message;

  /// Defaults to "No connection" or "Something went wrong".
  final String? title;
  final VoidCallback? onRetry;
  final bool isConnectivity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading =
        title ?? (isConnectivity ? 'No connection' : S.somethingWentWrong);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Spacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Spacing.maxContentWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconHalo(
                icon: isConnectivity
                    ? Icons.cloud_off_outlined
                    : Icons.error_outline,
                color: theme.colorScheme.error,
                size: 96,
              ),
              const SizedBox(height: Spacing.md),
              Semantics(
                header: true,
                // Spoken as "Error: …" so the state is clear without the icon.
                label: isConnectivity ? heading : 'Error: $heading',
                excludeSemantics: true,
                child: Text(
                  heading,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: Spacing.lg),
                BhetButton.outline(
                  label: S.tryAgain,
                  icon: Icons.refresh_rounded,
                  onPressed: onRetry,
                  expand: false,
                ),
              ],
              // Can't reach the server: maybe the app has the wrong address.
              if (isConnectivity) ...[
                const SizedBox(height: Spacing.sm),
                const ChangeServerButton(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
