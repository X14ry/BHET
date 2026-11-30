import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../providers/auth_forms.dart';
import '../widgets/auth_widgets.dart';

/// Change the password while signed in. This device stays signed in; all
/// others are signed out by the server.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final done = await ref
        .read(changePasswordFormProvider.notifier)
        .submit(currentPassword: _current.text, newPassword: _password.text);
    if (done != true || !mounted) return;
    showAppSnackBar(context, S.passwordChanged);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(changePasswordFormProvider);
    final error = state.error;
    return Scaffold(
      appBar: AppBar(title: const Text(S.changePassword)),
      body: FormPage(
        children: [
          ApiErrorBanner(
            error: error,
            fieldPaths: const ['currentPassword', 'newPassword'],
          ),
          Form(
            key: _formKey,
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PasswordField(
                    controller: _current,
                    label: S.currentPassword,
                    textInputAction: TextInputAction.next,
                    validator: Validators.existingPassword,
                    errorText: serverFieldError(error, 'currentPassword'),
                  ),
                  const SizedBox(height: Spacing.md),
                  PasswordField(
                    controller: _password,
                    label: S.newPassword,
                    helperText: S.passwordHint,
                    isNewPassword: true,
                    textInputAction: TextInputAction.next,
                    validator: Validators.newPassword,
                    errorText: serverFieldError(error, 'newPassword'),
                  ),
                  const SizedBox(height: Spacing.md),
                  PasswordField(
                    controller: _confirm,
                    label: S.confirmPassword,
                    isNewPassword: true,
                    validator: Validators.confirmPassword(() => _password.text),
                    onSubmitted: (_) => _submit(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.lg),
          PrimaryButton(
            label: S.changePassword,
            onPressed: _submit,
            isLoading: state.isLoading,
          ),
        ],
      ),
    );
  }
}
