import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../providers/auth_forms.dart';
import '../widgets/auth_widgets.dart';

/// Step 1 of a password reset: request a code. The server answers the same
/// way whether or not the account exists.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final email = _email.text.trim();
    final sent = await ref
        .read(forgotPasswordFormProvider.notifier)
        .submit(email);
    if (sent == null || !mounted) return;
    ref.read(devOtpHintProvider.notifier).set(sent.devOtp);
    context.go(AppRoutes.withQuery(AppRoutes.resetPassword, {'email': email}));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(forgotPasswordFormProvider);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go(AppRoutes.login)),
        title: const Text(S.forgotTitle),
      ),
      body: FormPage(
        children: [
          Semantics(
            header: true,
            child: Text(
              S.forgotTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: Spacing.sm),
          const Text(S.forgotBody),
          const SizedBox(height: Spacing.lg),
          ApiErrorBanner(error: state.error, fieldPaths: const ['email']),
          Form(
            key: _formKey,
            child: EmailField(
              controller: _email,
              validator: Validators.email,
              errorText: serverFieldError(state.error, 'email'),
            ),
          ),
          const SizedBox(height: Spacing.lg),
          PrimaryButton(
            label: S.sendCode,
            onPressed: _submit,
            isLoading: state.isLoading,
          ),
        ],
      ),
    );
  }
}
