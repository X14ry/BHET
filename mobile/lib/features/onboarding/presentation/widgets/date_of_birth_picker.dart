import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/utils/age.dart';

/// Opens the platform date picker for a date of birth. [today] is injectable for tests.
Future<DateTime?> pickDateOfBirth(
  BuildContext context, {
  DateTime? current,
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  final lastDate = DateTime(now.year, now.month, now.day);
  return showDatePicker(
    context: context,
    helpText: S.chooseDateOfBirth,
    initialDatePickerMode: DatePickerMode.year,
    initialDate: current ?? DateTime(now.year - 20, now.month, now.day),
    firstDate: DateTime(now.year - 120),
    lastDate: lastDate,
  );
}

/// A tappable, labelled field showing the chosen date of birth.
class DateOfBirthField extends StatelessWidget {
  const DateOfBirthField({
    super.key,
    required this.value,
    required this.onTap,
    this.errorText,
  });

  final DateTime? value;
  final VoidCallback onTap;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final text = value == null ? S.chooseDateOfBirth : Age.display(value!);
    return Semantics(
      button: true,
      label: '${S.dateOfBirth}: $text',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: S.dateOfBirth,
            errorText: errorText,
            suffixIcon: const Icon(Icons.calendar_month_outlined),
          ),
          child: Text(text),
        ),
      ),
    );
  }
}
