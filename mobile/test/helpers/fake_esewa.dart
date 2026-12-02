import 'package:bhet/features/activities/data/models/activity_models.dart';
import 'package:bhet/features/activities/data/repository/esewa_launcher.dart';
import 'package:flutter/widgets.dart';

/// Stands in for the eSewa WebView: records each checkout and answers with
/// [next] (a successful payment by default).
class FakeEsewaLauncher implements EsewaLauncher {
  EsewaReturn next = const EsewaReturn(
    EsewaOutcome.success,
    data: 'signed-by-esewa',
  );
  final List<EsewaCheckout> opened = [];

  @override
  Future<EsewaReturn> open(BuildContext context, EsewaCheckout checkout) async {
    opened.add(checkout);
    return next;
  }
}
