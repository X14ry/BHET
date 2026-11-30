import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/age.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../onboarding/presentation/widgets/date_of_birth_picker.dart';
import '../../providers/auth_forms.dart';
import '../widgets/auth_widgets.dart';

/// Create an account. The date of birth comes from the 18+ gate and can be
/// corrected here; it is checked again locally and by the server.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.dateOfBirth, this.today});

  /// "YYYY-MM-DD" from the age gate.
  final String? dateOfBirth;

  /// Fixed "today" for tests.
  final DateTime? today;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late DateTime? _dob = Age.tryParseIso(widget.dateOfBirth);
  String? _dobError;

  DateTime get _today => widget.today ?? DateTime.now();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _pickDob() async {
    final picked = await pickDateOfBirth(context, current: _dob, today: _today);
    if (picked != null) setState(() => _dob = picked);
  }

  String? _validateDob() {
    final dob = _dob;
    if (dob == null) return S.dobRequired;
    if (!Age.isAdult(dob, _today)) return S.mustBeAdult;
    return null;
  }

  Future<void> _submit() async {
    final formValid = _formKey.currentState!.validate();
    setState(() => _dobError = _validateDob());
    if (!formValid || _dobError != null) return;
    TextInput.finishAutofillContext();

    final email = _email.text.trim();
    final sent = await ref
        .read(registerFormProvider.notifier)
        .submit(
          email: email,
          password: _password.text,
          dateOfBirth: Age.toIso(_dob!),
        );
    if (sent == null || !mounted) return;
    ref.read(devOtpHintProvider.notifier).set(sent.devOtp);
    context.go(AppRoutes.withQuery(AppRoutes.verifyEmail, {'email': email}));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(registerFormProvider);
    final error = state.error;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go(AppRoutes.ageCheck)),
        title: const Text(S.createAccount),
      ),
      body: FormPage(
        children: [
          Semantics(
            header: true,
            child: Text(
              S.createAccountTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: Spacing.lg),
          ApiErrorBanner(
            error: error,
            fieldPaths: const ['email', 'password', 'dateOfBirth'],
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
                    helperText: S.passwordHint,
                    isNewPassword: true,
                    textInputAction: TextInputAction.next,
                    validator: Validators.newPassword,
                    errorText: serverFieldError(error, 'password'),
                  ),
                  const SizedBox(height: Spacing.md),
                  PasswordField(
                    controller: _confirm,
                    label: S.confirmPassword,
                    isNewPassword: true,
                    validator: Validators.confirmPassword(() => _password.text),
                  ),
                  const SizedBox(height: Spacing.md),
                  DateOfBirthField(
                    value: _dob,
                    onTap: _pickDob,
                    errorText:
                        _dobError ?? serverFieldError(error, 'dateOfBirth'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.lg),
          PrimaryButton(
            label: S.createAccount,
            onPressed: _submit,
            isLoading: state.isLoading,
          ),
          const SizedBox(height: Spacing.sm),
          TextButton(
            onPressed: () => context.go(AppRoutes.login),
            child: const Text(S.haveAccount),
          ),
        ],
      ),
    );
  }
}
