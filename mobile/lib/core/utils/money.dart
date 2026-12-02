import 'package:intl/intl.dart';

/// Formats Nepali rupees the way people in Nepal write them: "Rs 1,200",
/// "Rs 1,25,000" (lakh grouping), with paisa only when there are any
/// ("Rs 284.50") unless [alwaysDecimals] is set ("Rs 284.00", for
/// receipts and the wallet balance).
String formatNpr(num amount, {bool alwaysDecimals = false}) {
  final hasPaisa = (amount * 100).round() % 100 != 0;
  final digits = alwaysDecimals || hasPaisa ? 2 : 0;
  final formatted = NumberFormat.decimalPatternDigits(
    locale: 'en_IN',
    decimalDigits: digits,
  ).format(amount.abs());
  return '${amount < 0 ? '-' : ''}Rs $formatted';
}
