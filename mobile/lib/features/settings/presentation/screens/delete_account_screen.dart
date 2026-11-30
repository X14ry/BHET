import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../providers/settings_providers.dart';

/// Permanent account deletion: explains what is deleted and kept, needs the
/// password and an "I understand" tick, and asks once more. Afterwards the
/// session ends and the login screen says the account was deleted.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _understood = false;
  bool _showUnderstoodError = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final valid = _formKey.currentState!.validate();
    setState(() => _showUnderstoodError = !_understood);
    if (!valid || !_understood) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(S.deleteAccountQuestion),
        content: const Text(S.deleteAccountConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(S.keepAccount),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(S.deleteForever),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // On success the router leaves this screen (the session has ended).
    await ref.read(accountDeleterProvider.notifier).delete(_password.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(accountDeleterProvider);
    final error = state.error;
    final apiError = error is ApiException ? error : null;
    final wrongPassword = apiError?.code == 'WRONG_PASSWORD';
    return Scaffold(
      appBar: AppBar(title: const Text(S.deleteAccount)),
      body: Form(
        key: _formKey,
        child: FormPage(
          children: [
            const StatusBanner(
              kind: StatusKind.error,
              message: S.deleteAccountWarning,
            ),
            const SizedBox(height: Spacing.md),
            Text(S.deletedTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: Spacing.xs),
            const Text(S.deletedList),
            const SizedBox(height: Spacing.md),
            Text(S.keptTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: Spacing.xs),
            const Text(S.keptList),
            const SizedBox(height: Spacing.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => context.push(AppRoutes.exportData),
                icon: const Icon(Icons.download_outlined),
                label: const Text(S.exportFirst),
              ),
            ),
            const SizedBox(height: Spacing.md),
            if (!wrongPassword) ApiErrorBanner(error: error),
            PasswordField(
              controller: _password,
              label: S.password,
              helperText: S.deletePasswordHelp,
              validator: Validators.existingPassword,
              errorText: wrongPassword ? apiError!.message : null,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: Spacing.sm),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _understood,
              onChanged: (value) => setState(() {
                _understood = value ?? false;
                if (_understood) _showUnderstoodError = false;
              }),
              title: const Text(S.deleteUnderstand),
              subtitle: _showUnderstoodError
                  ? Text(
                      S.deleteUnderstandRequired,
                      style: TextStyle(color: theme.colorScheme.error),
                    )
                  : null,
            ),
            const SizedBox(height: Spacing.lg),
            Semantics(
              button: true,
              label: state.isLoading
                  ? '${S.deleteMyAccount}, ${S.loading}'
                  : null,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                ),
                onPressed: state.isLoading ? null : _submit,
                child: state.isLoading
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.onError,
                        ),
                      )
                    : const Text(
                        S.deleteMyAccount,
                        textAlign: TextAlign.center,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
