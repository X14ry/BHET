import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/sharing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../data/models/data_export.dart';
import '../../providers/settings_providers.dart';

/// "Export my data": downloads everything BHET holds about the user as a
/// JSON file and opens the share sheet, where it can be saved to Files,
/// Drive or email.
class ExportDataScreen extends ConsumerWidget {
  const ExportDataScreen({super.key});

  Future<void> _share(BuildContext context, WidgetRef ref, DataExport file) {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null || !box.hasSize
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    return ref.read(fileSharerProvider)(
      file.bytes,
      fileName: file.fileName,
      mimeType: 'application/json',
      origin: origin,
    );
  }

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    final file = await ref.read(dataExporterProvider.notifier).download();
    if (file == null || !context.mounted) return;
    await _share(context, ref, file);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(dataExporterProvider);
    final file = state.value;
    return Scaffold(
      appBar: AppBar(title: const Text(S.exportData)),
      body: FormPage(
        children: [
          const Text(S.exportIntro),
          const SizedBox(height: Spacing.md),
          Text(S.exportIncludesTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: Spacing.xs),
          for (final item in S.exportIncludes) _Bullet(item),
          const SizedBox(height: Spacing.md),
          Text(S.exportExcludesTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: Spacing.xs),
          const _Bullet(S.exportExcludes),
          const SizedBox(height: Spacing.md),
          const StatusBanner(
            kind: StatusKind.warning,
            message: S.exportWarning,
          ),
          const SizedBox(height: Spacing.lg),
          ApiErrorBanner(error: state.error),
          if (file != null) ...[
            StatusBanner(
              kind: StatusKind.success,
              message: S.exportReady(file.fileName, file.sizeLabel),
            ),
            const SizedBox(height: Spacing.sm),
            for (final MapEntry(key: label, value: count)
                in file.counts.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text('$label: $count'),
              ),
            const SizedBox(height: Spacing.md),
            OutlinedButton.icon(
              onPressed: () => _share(context, ref, file),
              icon: const Icon(Icons.ios_share),
              label: const Text(S.saveOrShareFile),
            ),
            const SizedBox(height: Spacing.sm),
          ],
          PrimaryButton(
            label: file == null ? S.downloadMyData : S.downloadAgain,
            isLoading: state.isLoading,
            onPressed: () => _download(context, ref),
          ),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(child: Text('•  ')),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
