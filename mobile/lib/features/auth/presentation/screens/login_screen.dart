import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../providers/auth_controller.dart';
import '../../providers/auth_forms.dart';
import '../widgets/auth_widgets.dart';

/// Log in. On success the router moves to the home screen by itself.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.initialEmail, this.notice});

  final String? initialEmail;

  /// "verified" or "reset": success message from the previous screen.
  final String? notice;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    TextInput.finishAutofillContext();
    final form = ref.read(loginFormProvider.notifier);
    final email = _email.text.trim();
    final session = await form.submit(email: email, password: _password.text);
    if (session != null || !mounted) return;

    if (form.error?.code == 'EMAIL_NOT_VERIFIED') {
      await form.requestVerificationCode(email);
      if (!mounted) return;
      context.go(AppRoutes.withQuery(AppRoutes.verifyEmail, {'email': email}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(loginFormProvider);
    final auth = ref.watch(authControllerProvider);
    final sessionNotice = auth is AuthSignedOut ? auth.notice : null;
    final error = state.error;
    // That case navigates to the verify screen instead of showing an error.
    final notVerified =
        error is ApiException && error.code == 'EMAIL_NOT_VERIFIED';

    return Scaffold(
      appBar: AppBar(title: const Text(S.logIn)),
      body: FormPage(
        children: [
          Semantics(
            header: true,
            child: Text(
              S.logInTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: Spacing.lg),
          if (widget.notice == 'verified')
            const _Notice(kind: StatusKind.success, message: S.emailVerified),
          if (widget.notice == 'reset')
            const _Notice(
              kind: StatusKind.success,
              message: S.passwordResetDone,
            ),
          if (sessionNotice != null)
            _Notice(kind: StatusKind.warning, message: sessionNotice),
          if (!notVerified)
            ApiErrorBanner(
              error: error,
              fieldPaths: const ['email', 'password'],
            ),
          Form(
            key: _formKey,
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  EmailField(
                    controller: _email,
                    validator: Validators.email,
                    errorText: serverFieldError(error, 'email'),
                  ),
                  const SizedBox(height: Spacing.md),
                  PasswordField(
                    controller: _password,
                    label: S.password,
                    validator: Validators.existingPassword,
                    onSubmitted: (_) => _submit(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.lg),
          PrimaryButton(
            label: S.logIn,
            onPressed: _submit,
            isLoading: state.isLoading,
          ),
          const SizedBox(height: Spacing.sm),
          TextButton(
            onPressed: () => context.go(AppRoutes.forgotPassword),
            child: const Text(S.forgotPassword),
          ),
          TextButton(
            onPressed: () => context.go(AppRoutes.ageCheck),
            child: const Text(S.noAccount),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.kind, required this.message});

  final StatusKind kind;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Spacing.md),
    child: StatusBanner(kind: kind, message: message),
  );
}
