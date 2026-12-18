import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../../../core/config/flavor.dart';
import '../../../../core/dev/dev_strings.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/status_banner.dart';
import '../models/activity_models.dart';

/// eSewa's sign-in page has Google reCAPTCHA ("I'm not a robot") in a frame
/// from google.com. Android WebViews block third-party cookies by default,
/// and without them the check never completes, so LOGIN stays disabled.
/// Allowing them for this WebView (the payment page only) fixes that.
void allowThirdPartyCookies(WebViewController controller) {
  final cookies = WebViewCookieManager().platform;
  final platform = controller.platform;
  if (cookies is AndroidWebViewCookieManager &&
      platform is AndroidWebViewController) {
    cookies.setAcceptThirdPartyCookies(platform, true);
  }
}

/// How the payer came back from eSewa. [simulated]: test mode only, the
/// payer chose "Simulate payment" instead of logging in to eSewa.
enum EsewaOutcome { success, failure, closed, simulated }

@immutable
class EsewaReturn {
  const EsewaReturn(this.outcome, {this.data});

  final EsewaOutcome outcome;

  /// eSewa's signed confirmation (`?data=` on the success URL).
  final String? data;
}

/// Opens the eSewa payment page. Tests replace it (see
/// [esewaLauncherProvider]); the app uses a WebView.
abstract class EsewaLauncher {
  Future<EsewaReturn> open(BuildContext context, EsewaCheckout checkout);
}

class WebViewEsewaLauncher implements EsewaLauncher {
  const WebViewEsewaLauncher();

  @override
  Future<EsewaReturn> open(BuildContext context, EsewaCheckout checkout) async {
    final result = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<EsewaReturn>(
        fullscreenDialog: true,
        builder: (_) => EsewaPaymentPage(checkout: checkout),
      ),
    );
    return result ?? const EsewaReturn(EsewaOutcome.closed);
  }
}

final esewaLauncherProvider = Provider<EsewaLauncher>(
  (ref) => const WebViewEsewaLauncher(),
);

/// The page that posts the server-signed form to eSewa (it never sees the
/// secret key) and closes itself when eSewa sends the payer back to the
/// success or failure URL.
class EsewaPaymentPage extends StatefulWidget {
  const EsewaPaymentPage({super.key, required this.checkout});

  final EsewaCheckout checkout;

  /// An auto-submitting HTML form with every field escaped.
  static String formHtml(EsewaCheckout checkout) {
    const escape = HtmlEscape(HtmlEscapeMode.attribute);
    final inputs = checkout.fields.entries
        .map(
          (e) =>
              '<input type="hidden" name="${escape.convert(e.key)}" '
              'value="${escape.convert(e.value)}">',
        )
        .join();
    return '<!doctype html><html><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1">'
        '</head><body style="font-family:sans-serif;text-align:center;'
        'padding-top:40px">Opening eSewa…'
        '<form id="f" method="POST" action="${escape.convert(checkout.formUrl)}">'
        '$inputs</form>'
        '<script>document.getElementById("f").submit();</script>'
        '</body></html>';
  }

  /// Whether [url] is where eSewa sends the payer back; null otherwise.
  static EsewaReturn? returnFor(EsewaCheckout checkout, String url) {
    if (url.startsWith(checkout.successUrl)) {
      return EsewaReturn(
        EsewaOutcome.success,
        data: Uri.tryParse(url)?.queryParameters['data'],
      );
    }
    if (url.startsWith(checkout.failureUrl)) {
      return const EsewaReturn(EsewaOutcome.failure);
    }
    return null;
  }

  @override
  State<EsewaPaymentPage> createState() => _EsewaPaymentPageState();
}

class _EsewaPaymentPageState extends State<EsewaPaymentPage> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final back = EsewaPaymentPage.returnFor(
              widget.checkout,
              request.url,
            );
            if (back == null) return NavigationDecision.navigate;
            _finish(back);
            return NavigationDecision.prevent;
          },
          // Redirects do not always ask first; catch them as they start.
          onPageStarted: (url) {
            final back = EsewaPaymentPage.returnFor(widget.checkout, url);
            if (back != null) _finish(back);
          },
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
        ),
      )
      ..loadHtmlString(EsewaPaymentPage.formHtml(widget.checkout));
    allowThirdPartyCookies(_controller);
  }

  void _finish(EsewaReturn result) {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(S.payWithEsewa),
        leading: IconButton(
          tooltip: S.cancel,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => _finish(const EsewaReturn(EsewaOutcome.closed)),
        ),
      ),
      body: Column(
        children: [
          if (widget.checkout.testMode)
            EsewaTestModeBar(
              onSimulate: kPaymentSimulator
                  ? () => _finish(const EsewaReturn(EsewaOutcome.simulated))
                  : null,
            ),
          if (_progress < 100) LinearProgressIndicator(value: _progress / 100),
          Expanded(child: WebViewWidget(controller: _controller)),
        ],
      ),
    );
  }
}

/// Above the eSewa page in test mode: what to log in with and, in dev and
/// staging builds ([kPaymentSimulator]), a way to simulate the payment when
/// eSewa's sandbox login is down (the server refuses it outside test mode:
/// docs/API.md -> simulate). The prod build has only the banner.
class EsewaTestModeBar extends StatelessWidget {
  const EsewaTestModeBar({super.key, this.onSimulate});

  /// Null hides the simulate option.
  final VoidCallback? onSimulate;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(Spacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const StatusBanner(kind: StatusKind.info, message: S.esewaTestMode),
          if (kPaymentSimulator && onSimulate != null) ...[
            const SizedBox(height: Spacing.xs),
            Text(
              DevStrings.esewaSimulateHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: Spacing.xs),
            OutlinedButton.icon(
              onPressed: onSimulate,
              icon: const Icon(Icons.science_outlined),
              label: const Text(DevStrings.esewaSimulate),
            ),
          ],
        ],
      ),
    );
  }
}
