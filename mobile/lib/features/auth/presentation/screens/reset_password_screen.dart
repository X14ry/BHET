import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/state_views.dart';
import '../../data/models/auth_models.dart';
import '../../providers/auth_forms.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/resend_code_button.dart';

/// Step 2 of a password reset: code + new password. Signs out every device.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, required this.email});

  final String? email;

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final email = widget.email!;
    final done = await ref
        .read(resetPasswordFormProvider.notifier)
        .submit(email: email, code: _code.text, newPassword: _password.text);
    if (done != true || !mounted) return;
    ref.read(devOtpHintProvider.notifier).set(null);
    context.go(
      AppRoutes.withQuery(AppRoutes.login, {'email': email, 'notice': 'reset'}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.email;
    if (email == null || Validators.email(email) != null) {
      return Scaffold(
        appBar: AppBar(title: const Text(S.resetTitle)),
        body: EmptyView(
          icon: Icons.lock_reset_outlined,
          title: S.resetTitle,
          message: S.missingEmailLink,
          actionLabel: S.forgotPassword,
          onAction: () => context.go(AppRoutes.forgotPassword),
        ),
      );
    }
    final state = ref.watch(resetPasswordFormProvider);
    final error = state.error;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => context.go(AppRoutes.forgotPassword),
        ),
        title: const Text(S.resetTitle),
      ),
      body: FormPage(
        children: [
          Semantics(
            header: true,
            child: Text(
              S.resetTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: Spacing.sm),
          Text(S.resetBody(email)),
          const SizedBox(height: Spacing.lg),
          const DevOtpBanner(),
          ApiErrorBanner(
            error: error,
            fieldPaths: const ['otp', 'newPassword'],
          ),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OtpField(
                  controller: _code,
                  validator: Validators.otp,
                  errorText: serverFieldError(error, 'otp'),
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
          const SizedBox(height: Spacing.lg),
          PrimaryButton(
            label: S.resetPassword,
            onPressed: _submit,
            isLoading: state.isLoading,
          ),
          const SizedBox(height: Spacing.sm),
          ResendCodeButton(email: email, purpose: OtpPurpose.resetPassword),
        ],
      ),
    );
  }
}
