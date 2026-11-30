import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../data/models/auth_models.dart';
import '../../providers/auth_forms.dart';

/// "Send a new code" with a 60-second cooldown (the server's own limit).
class ResendCodeButton extends ConsumerStatefulWidget {
  const ResendCodeButton({
    super.key,
    required this.email,
    required this.purpose,
  });

  final String email;
  final OtpPurpose purpose;

  @override
  ConsumerState<ResendCodeButton> createState() => _ResendCodeButtonState();
}

class _ResendCodeButtonState extends ConsumerState<ResendCodeButton> {
  static const cooldown = 60;
  Timer? _timer;
  int _secondsLeft = cooldown; // a code was just sent when this screen opened

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _secondsLeft = cooldown);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _secondsLeft -= 1);
      if (_secondsLeft <= 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    final sent = await ref
        .read(resendCodeFormProvider.notifier)
        .submit(email: widget.email, purpose: widget.purpose);
    if (!mounted) return;
    if (sent != null) {
      ref.read(devOtpHintProvider.notifier).set(sent.devOtp);
      showAppSnackBar(context, S.codeSent);
      _startCooldown();
    } else {
      final error = ref.read(resendCodeFormProvider.notifier).error;
      showAppSnackBar(context, error?.message ?? S.unknownError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(resendCodeFormProvider).isLoading;
    final waiting = _secondsLeft > 0;
    return TextButton(
      onPressed: waiting || busy ? null : _resend,
      child: Text(waiting ? S.resendIn(_secondsLeft) : S.resendCode),
    );
  }
}
