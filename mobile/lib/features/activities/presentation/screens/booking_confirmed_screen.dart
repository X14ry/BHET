import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/check_success.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/price_tag.dart';
import '../../providers/activities_providers.dart';
import '../widgets/activity_widgets.dart';

/// Booking confirmed (Figma "Booking confirmed"): a big check, the summary,
/// "View booking" and "Done".
class BookingConfirmedScreen extends ConsumerWidget {
  const BookingConfirmedScreen({super.key, required this.bookingId});

  final int bookingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final booking = ref.watch(bookingDetailProvider(bookingId));
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false),
      body: booking.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorState.from(
          error,
          onRetry: () => ref.invalidate(bookingDetailProvider(bookingId)),
        ),
        data: (b) => SingleChildScrollView(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(
                child: CheckSuccess(semanticLabel: S.bookingConfirmedTitle),
              ),
              const SizedBox(height: Spacing.lg),
              Semantics(
                header: true,
                child: Text(
                  S.bookingConfirmedTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                S.bookingConfirmedBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: Spacing.lg),
              BhetCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.activityTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: Spacing.xs),
                    Text(sessionLabel(b.startsAt)),
                    Text('${b.place}, ${b.venueCity}'),
                    const SizedBox(height: Spacing.sm),
                    Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${S.reference}: ${b.reference}',
                          style: theme.textTheme.labelLarge,
                        ),
                        PriceTag(amount: b.amountNpr),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Spacing.lg),
              BhetButton.secondary(
                label: S.viewMyBooking,
                icon: Icons.receipt_long_outlined,
                onPressed: () =>
                    context.pushReplacement(AppRoutes.booking(b.id)),
              ),
              const SizedBox(height: Spacing.sm),
              BhetButton.outline(
                label: S.done,
                onPressed: () => context.go(AppRoutes.bookings),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
