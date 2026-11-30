import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/age.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../widgets/date_of_birth_picker.dart';

/// 18+ gate: asks for the date of birth before registration. Under 18 goes
/// to a stop screen. The server checks again when the account is created.
class AgeGateScreen extends StatefulWidget {
  const AgeGateScreen({super.key, this.today});

  /// Fixed "today" for tests.
  final DateTime? today;

  @override
  State<AgeGateScreen> createState() => _AgeGateScreenState();
}

class _AgeGateScreenState extends State<AgeGateScreen> {
  DateTime? _dateOfBirth;
  bool _showRequired = false;

  DateTime get _today => widget.today ?? DateTime.now();

  Future<void> _pick() async {
    final picked = await pickDateOfBirth(
      context,
      current: _dateOfBirth,
      today: _today,
    );
    if (picked != null) setState(() => _dateOfBirth = picked);
  }

  void _continue() {
    final dob = _dateOfBirth;
    if (dob == null) {
      setState(() => _showRequired = true);
      return;
    }
    if (Age.isAdult(dob, _today)) {
      context.go(
        AppRoutes.withQuery(AppRoutes.register, {'dob': Age.toIso(dob)}),
      );
    } else {
      context.go(AppRoutes.underAge);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dob = _dateOfBirth;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go(AppRoutes.welcome)),
        title: const Text(S.appName),
      ),
      body: FormPage(
        children: [
          Semantics(
            header: true,
            child: Text(S.ageGateTitle, style: theme.textTheme.headlineSmall),
          ),
          const SizedBox(height: Spacing.sm),
          const Text(S.ageGateBody),
          const SizedBox(height: Spacing.lg),
          DateOfBirthField(
            value: dob,
            onTap: _pick,
            errorText: _showRequired && dob == null ? S.dobRequired : null,
          ),
          if (dob != null) ...[
            const SizedBox(height: Spacing.sm),
            Text(
              S.yourAge(Age.on(dob, _today)),
              style: theme.textTheme.bodyLarge,
            ),
          ],
          const SizedBox(height: Spacing.lg),
          PrimaryButton(label: S.continueLabel, onPressed: _continue),
        ],
      ),
    );
  }
}
