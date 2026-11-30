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

/// Enter the 6-digit email verification code, then log in.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, required this.email});

  final String? email;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final email = widget.email!;
    final done = await ref
        .read(verifyEmailFormProvider.notifier)
        .submit(email: email, code: _code.text);
    if (done != true || !mounted) return;
    ref.read(devOtpHintProvider.notifier).set(null);
    context.go(
      AppRoutes.withQuery(AppRoutes.login, {
        'email': email,
        'notice': 'verified',
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.email;
    if (email == null || Validators.email(email) != null) {
      return Scaffold(
        appBar: AppBar(title: const Text(S.verifyTitle)),
        body: EmptyView(
          icon: Icons.mark_email_unread_outlined,
          title: S.verifyTitle,
          message: S.missingEmailLink,
          actionLabel: S.logIn,
          onAction: () => context.go(AppRoutes.login),
        ),
      );
    }
    final state = ref.watch(verifyEmailFormProvider);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go(AppRoutes.login)),
        title: const Text(S.verifyTitle),
      ),
      body: FormPage(
        children: [
          Semantics(
            header: true,
            child: Text(
              S.verifyTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: Spacing.sm),
          Text(S.verifyBody(email)),
          const SizedBox(height: Spacing.lg),
          const DevOtpBanner(),
          ApiErrorBanner(error: state.error, fieldPaths: const ['otp']),
          Form(
            key: _formKey,
            child: OtpField(
              controller: _code,
              validator: Validators.otp,
              errorText: serverFieldError(state.error, 'otp'),
              onSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(height: Spacing.lg),
          PrimaryButton(
            label: S.verify,
            onPressed: _submit,
            isLoading: state.isLoading,
          ),
          const SizedBox(height: Spacing.sm),
          ResendCodeButton(email: email, purpose: OtpPurpose.verifyEmail),
        ],
      ),
    );
  }
}
