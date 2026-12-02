import 'package:bhet/features/activities/data/models/activity_models.dart';
import 'package:bhet/features/activities/data/repository/esewa_launcher.dart';
import 'package:flutter_test/flutter_test.dart';

const checkout = EsewaCheckout(
  formUrl: 'https://rc-epay.esewa.com.np/api/epay/main/v2/form',
  successUrl: 'http://192.168.1.10:4000/api/v1/payments/esewa/success',
  failureUrl: 'http://192.168.1.10:4000/api/v1/payments/esewa/failure',
  fields: {
    'total_amount': '300',
    'transaction_uuid': 'BHET-abc-123',
    'product_code': 'EPAYTEST',
    'signature': 'a+b/c=="><script>',
  },
  testMode: true,
);

void main() {
  test('the form posts every field to eSewa, escaped', () {
    final html = EsewaPaymentPage.formHtml(checkout);
    expect(
      html,
      contains('action="https://rc-epay.esewa.com.np/api/epay/main/v2/form"'),
    );
    expect(html, contains('name="transaction_uuid" value="BHET-abc-123"'));
    expect(html, contains('name="total_amount" value="300"'));
    // A value can never break out of its attribute.
    expect(html, isNot(contains('"><script>')));
    expect(html, contains('value="a+b/c==&quot;&gt;&lt;script&gt;"'));
    expect(html, contains('document.getElementById("f").submit()'));
  });

  test('the return URLs are recognised; anything else is eSewa itself', () {
    final success = EsewaPaymentPage.returnFor(
      checkout,
      '${checkout.successUrl}?data=eyJzdGF0dXMiOiJDT01QTEVURSJ9',
    );
    expect(success?.outcome, EsewaOutcome.success);
    expect(success?.data, 'eyJzdGF0dXMiOiJDT01QTEVURSJ9');
    expect(
      EsewaPaymentPage.returnFor(checkout, checkout.failureUrl)?.outcome,
      EsewaOutcome.failure,
    );
    expect(
      EsewaPaymentPage.returnFor(
        checkout,
        'https://rc-epay.esewa.com.np/epay?bookingId=x',
      ),
      isNull,
    );
  });
}
