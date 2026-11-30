import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/utils/sharing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../providers/meetups_providers.dart';

/// Loads the server's plain-text summary of an accepted plan and opens the
/// share sheet with it (for a trusted contact). Errors become a snackbar.
Future<void> sharePlan(BuildContext context, WidgetRef ref, int planId) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null || !box.hasSize
      ? null
      : box.localToGlobal(Offset.zero) & box.size;
  final sharer = ref.read(planSharerProvider.notifier);
  final text = await sharer.load(planId);
  if (!context.mounted) return;
  if (text == null) {
    showAppSnackBar(context, sharer.error?.message ?? S.unknownError);
    return;
  }
  await ref.read(textSharerProvider)(text, origin: origin);
}
