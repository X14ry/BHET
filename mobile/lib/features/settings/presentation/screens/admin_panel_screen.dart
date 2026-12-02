import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../../auth/providers/auth_controller.dart';

/// The web admin panel's address: served by the API server itself
/// (backend/public/admin), so it is the same host as the API.
Uri get adminPanelUrl => Uri.parse('${AppConfig.serverOrigin}/admin/');

/// Builds the view that shows [url]. Tests replace it, because a real
/// WebView needs the platform.
typedef AdminPanelViewBuilder = Widget Function(BuildContext context, Uri url);

final adminPanelViewProvider = Provider<AdminPanelViewBuilder>(
  (ref) =>
      (context, url) => _AdminWebView(url: url),
);

/// Admin panel (moderators only): the web admin panel inside the app. The
/// moderator signs in there with the same email and password; the panel
/// works the same in a browser at the server's /admin address. A
/// moderator-only account (no dating profile) sees nothing else, and logs
/// out from here.
class AdminPanelScreen extends ConsumerWidget {
  const AdminPanelScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final isAdmin = auth is AuthSignedIn && auth.user.isAdmin;
    // A moderator-only account has no other screen, so it logs out here.
    final moderatorOnly =
        auth is AuthSignedIn && auth.user.isAdmin && !auth.profileComplete;
    return Scaffold(
      appBar: AppBar(
        title: const Text(S.adminPanel),
        actions: [
          if (moderatorOnly)
            IconButton(
              tooltip: S.logOut,
              icon: const Icon(Icons.logout_rounded),
              onPressed: () => confirmLogout(context, ref),
            ),
        ],
      ),
      body: isAdmin
          ? ref.watch(adminPanelViewProvider)(context, adminPanelUrl)
          : const EmptyState(
              icon: Icons.admin_panel_settings_outlined,
              title: S.adminOnlyTitle,
              message: S.adminOnlyBody,
            ),
    );
  }
}

class _AdminWebView extends StatefulWidget {
  const _AdminWebView({required this.url});

  final Uri url;

  @override
  State<_AdminWebView> createState() => _AdminWebViewState();
}

class _AdminWebViewState extends State<_AdminWebView> {
  late final WebViewController _controller;
  int _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          // Stay on the panel: links to other sites are not followed.
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            final sameServer =
                uri != null &&
                uri.host == widget.url.host &&
                uri.port == widget.url.port;
            return sameServer
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? true) {
              if (mounted) setState(() => _error = error.description);
            }
          },
        ),
      )
      ..loadRequest(widget.url);
  }

  void _reload() {
    setState(() => _error = null);
    _controller.loadRequest(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return EmptyState(
        icon: Icons.cloud_off_outlined,
        title: S.adminPanelUnreachable,
        message: '${widget.url}\n${AppConfig.unreachableHint() ?? ''}'.trim(),
        primaryLabel: S.retry,
        onPrimary: _reload,
      );
    }
    return Column(
      children: [
        if (_progress < 100) LinearProgressIndicator(value: _progress / 100),
        Expanded(child: WebViewWidget(controller: _controller)),
      ],
    );
  }
}
