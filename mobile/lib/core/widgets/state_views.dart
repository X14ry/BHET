import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../network/api_exception.dart';
import '../theme/spacing.dart';
import 'empty_state.dart';
import 'error_state.dart';

/// Full-area loading state with a spoken label for screen readers.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        label: message ?? S.loading,
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            if (message != null) ...[
              const SizedBox(height: Spacing.md),
              Text(message!, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}

/// Error state with a retry button. Kept for existing screens; it draws
/// the design's [ErrorState].
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.message,
    this.onRetry,
    this.isConnectivity = false,
  });

  factory ErrorView.from(Object error, {Key? key, VoidCallback? onRetry}) {
    final api = error is ApiException ? error : null;
    return ErrorView(
      key: key,
      message: api?.message ?? S.unknownError,
      isConnectivity: api?.isConnectivity ?? false,
      onRetry: onRetry,
    );
  }

  final String message;
  final VoidCallback? onRetry;
  final bool isConnectivity;

  @override
  Widget build(BuildContext context) {
    return ErrorState(
      message: message,
      onRetry: onRetry,
      isConnectivity: isConnectivity,
    );
  }
}

/// Empty state with an optional action. Kept for existing screens; it
/// draws the design's [EmptyState].
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: icon,
      title: title,
      message: message,
      primaryLabel: actionLabel,
      onPrimary: onAction,
    );
  }
}
