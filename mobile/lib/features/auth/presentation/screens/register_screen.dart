import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/age.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/bhet_text_field.dart';
import '../../../../core/widgets/entry_page.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/step_progress.dart';
import '../../../onboarding/presentation/widgets/date_of_birth_picker.dart';
import '../../providers/auth_forms.dart';
import '../widgets/auth_widgets.dart';

/// Create your account (Figma "Create your account"): first name, email,
/// password, date of birth and the community guidelines. The date of birth
/// comes from the 18+ gate and can be corrected here; it is checked again
/// locally and by the server. The name is saved with the profile later
/// (see [signupNameProvider]).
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
  late final _name = TextEditingController(text: ref.read(signupNameProvider));
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late DateTime? _dob = Age.tryParseIso(widget.dateOfBirth);
  String? _dobError;
  bool _agreed = false;
  bool _showAgreeError = false;

  DateTime get _today => widget.today ?? DateTime.now();

  @override
  void dispose() {
    _name.dispose();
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
    setState(() {
      _dobError = _validateDob();
      _showAgreeError = !_agreed;
    });
    if (!formValid || _dobError != null || !_agreed) return;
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
    ref
        .read(signupNameProvider.notifier)
        .set(_name.text.trim().replaceAll(RegExp(r'\s+'), ' '));
    ref.read(devOtpHintProvider.notifier).set(sent.devOtp);
    context.go(AppRoutes.withQuery(AppRoutes.verifyEmail, {'email': email}));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(registerFormProvider);
    final error = state.error;
    return EntryPage(
      onBack: () => context.go(AppRoutes.ageCheck),
      header: const StepProgress(current: 2, total: 3),
      title: S.createAccountTitle,
      subtitle: S.createAccountBody,
      children: [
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
                BhetTextField(
                  controller: _name,
                  label: S.yourName,
                  helperText: S.yourNameHelp,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.givenName],
                  maxLength: 50,
                  validator: Validators.displayName,
                ),
                const SizedBox(height: Spacing.sm),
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
        const SizedBox(height: Spacing.md),
        GuidelinesConsent(
          value: _agreed,
          showError: _showAgreeError && !_agreed,
          onChanged: (value) => setState(() => _agreed = value),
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
    );
  }
}
