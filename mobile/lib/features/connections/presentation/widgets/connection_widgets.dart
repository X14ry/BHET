import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../data/models/connection_models.dart';

/// Shared interests as chips.
class SharedInterestChips extends StatelessWidget {
  const SharedInterestChips({super.key, required this.detail});

  final ConnectionDetail detail;

  @override
  Widget build(BuildContext context) {
    if (detail.sharedInterests.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            S.sharedInterests,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            for (final interest in detail.sharedInterests)
              Chip(label: Text(interest.name)),
          ],
        ),
      ],
    );
  }
}

/// Up to 3 conversation starters (only while the chat is still empty).
class IcebreakerList extends StatelessWidget {
  const IcebreakerList({super.key, required this.icebreakers});

  final List<Icebreaker> icebreakers;

  @override
  Widget build(BuildContext context) {
    if (icebreakers.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            S.icebreakers,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: Spacing.sm),
        for (final icebreaker in icebreakers)
          Card(
            color: scheme.surfaceContainerHigh,
            child: ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: Text(icebreaker.text),
            ),
          ),
      ],
    );
  }
}
