import 'package:intl/intl.dart';

/// Age helpers for the 18+ gate. The server checks the age again on
/// registration (code UNDERAGE); this only gives an immediate answer.
abstract final class Age {
  static const minimum = 18;
  static final _iso = DateFormat('yyyy-MM-dd');

  /// Whole years between [dateOfBirth] and [today] (dates only, no time).
  static int on(DateTime dateOfBirth, DateTime today) {
    var age = today.year - dateOfBirth.year;
    final hadBirthday =
        today.month > dateOfBirth.month ||
        (today.month == dateOfBirth.month && today.day >= dateOfBirth.day);
    if (!hadBirthday) age -= 1;
    return age;
  }

  static bool isAdult(DateTime dateOfBirth, DateTime today) =>
      on(dateOfBirth, today) >= minimum;

  /// "2000-05-17", the format the API expects.
  static String toIso(DateTime date) => _iso.format(date);

  /// Parses "YYYY-MM-DD"; null for anything else (including impossible dates).
  static DateTime? tryParseIso(String? value) {
    if (value == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return null;
    }
    // DateTime.tryParse rolls 2001-02-30 over to March; formatting it back exposes that.
    final parsed = DateTime.tryParse(value);
    if (parsed == null || toIso(parsed) != value) return null;
    return parsed;
  }

  /// "17 May 2000" for display.
  static String display(DateTime date) => DateFormat.yMMMMd().format(date);
}
