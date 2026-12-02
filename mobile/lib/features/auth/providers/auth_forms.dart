import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/utils/submit_notifier.dart';
import '../data/models/auth_models.dart';
import '../data/repository/auth_repository.dart';
import 'auth_controller.dart';

/// One controller per auth form. Each exposes idle / loading / done / error
/// (see [SubmitNotifier]); the screens only call these methods.

class LoginForm extends SubmitNotifier<AuthSession> {
  Future<AuthSession?> submit({
    required String email,
    required String password,
  }) => run(
    () => ref.read(authControllerProvider.notifier).login(email, password),
  );

  /// After EMAIL_NOT_VERIFIED: sends a fresh code (the one from sign-up may
  /// have expired). Best effort; the verify screen can also resend.
  Future<void> requestVerificationCode(String email) async {
    try {
      final sent = await ref
          .read(authRepositoryProvider)
          .resendCode(email: email, purpose: OtpPurpose.verifyEmail);
      ref.read(devOtpHintProvider.notifier).set(sent.devOtp);
    } on ApiException {
      // Shown later: the verify screen has its own "send a new code" button.
    }
  }
}

class RegisterForm extends SubmitNotifier<CodeSent> {
  Future<CodeSent?> submit({
    required String email,
    required String password,
    required String dateOfBirth,
  }) {
    return run(
      () => ref
          .read(authRepositoryProvider)
          .register(email: email, password: password, dateOfBirth: dateOfBirth),
    );
  }
}

class VerifyEmailForm extends SubmitNotifier<bool> {
  Future<bool?> submit({required String email, required String code}) =>
      run(() async {
        await ref
            .read(authRepositoryProvider)
            .verifyEmail(email: email, code: code);
        return true;
      });
}

/// "Send a new code" on the verify and reset screens.
class ResendCodeForm extends SubmitNotifier<CodeSent> {
  Future<CodeSent?> submit({
    required String email,
    required OtpPurpose purpose,
  }) => run(
    () => ref
        .read(authRepositoryProvider)
        .resendCode(email: email, purpose: purpose),
  );
}

class ForgotPasswordForm extends SubmitNotifier<CodeSent> {
  Future<CodeSent?> submit(String email) =>
      run(() => ref.read(authRepositoryProvider).forgotPassword(email));
}

class ResetPasswordForm extends SubmitNotifier<bool> {
  Future<bool?> submit({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return run(() async {
      await ref
          .read(authRepositoryProvider)
          .resetPassword(email: email, code: code, newPassword: newPassword);
      return true;
    });
  }
}

class ChangePasswordForm extends SubmitNotifier<bool> {
  Future<bool?> submit({
    required String currentPassword,
    required String newPassword,
  }) {
    return run(() async {
      final pair = await ref
          .read(authRepositoryProvider)
          .changePassword(
            currentPassword: currentPassword,
            newPassword: newPassword,
          );
      await ref.read(authControllerProvider.notifier).replaceTokens(pair);
      return true;
    });
  }
}

final loginFormProvider =
    NotifierProvider.autoDispose<LoginForm, AsyncValue<AuthSession?>>(
      LoginForm.new,
    );
final registerFormProvider =
    NotifierProvider.autoDispose<RegisterForm, AsyncValue<CodeSent?>>(
      RegisterForm.new,
    );
final verifyEmailFormProvider =
    NotifierProvider.autoDispose<VerifyEmailForm, AsyncValue<bool?>>(
      VerifyEmailForm.new,
    );
final resendCodeFormProvider =
    NotifierProvider.autoDispose<ResendCodeForm, AsyncValue<CodeSent?>>(
      ResendCodeForm.new,
    );
final forgotPasswordFormProvider =
    NotifierProvider.autoDispose<ForgotPasswordForm, AsyncValue<CodeSent?>>(
      ForgotPasswordForm.new,
    );
final resetPasswordFormProvider =
    NotifierProvider.autoDispose<ResetPasswordForm, AsyncValue<bool?>>(
      ResetPasswordForm.new,
    );
final changePasswordFormProvider =
    NotifierProvider.autoDispose<ChangePasswordForm, AsyncValue<bool?>>(
      ChangePasswordForm.new,
    );

/// The development-only code from the last register / resend / forgot call,
/// so the next screen can show it (the server sends it only with
/// NODE_ENV=development; email is simulated).
class DevOtpHint extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? code) => state = code;
}

final devOtpHintProvider = NotifierProvider<DevOtpHint, String?>(
  DevOtpHint.new,
);

/// The first name typed on "Create your account". The server only takes it
/// with the profile, so it is kept here (in memory, this app session) and
/// fills in the name on the first setup step.
class SignupName extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? name) => state = name;
}

final signupNameProvider = NotifierProvider<SignupName, String?>(
  SignupName.new,
);
