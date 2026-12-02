import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../l10n/app_strings.dart';
import '../storage/key_value_store.dart';
import 'restart_scope.dart';

/// Checks that a BHET server answers at [apiBaseUrl] (its `/health`).
/// Tests replace it.
typedef ServerCheck = Future<bool> Function(String apiBaseUrl);

final serverCheckProvider = Provider<ServerCheck>((ref) {
  return (apiBaseUrl) async {
    final uri = Uri.parse(apiBaseUrl);
    final health = uri.replace(path: '/health').toString();
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
      ),
    );
    try {
      final res = await dio.get<Object?>(health);
      return res.statusCode == 200;
    } on DioException {
      return false;
    } finally {
      dio.close();
    }
  };
});

/// Opens the "Server address" dialog; after a successful save the app
/// starts over on the new address.
Future<void> showServerAddressDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const ServerAddressDialog(),
  );
}

/// "Change server address": the laptop's address on the same Wi-Fi, e.g.
/// 192.168.1.10:4000. It is checked (the server must answer), saved on the
/// phone and used from then on, even by builds made without the address.
class ServerAddressDialog extends ConsumerStatefulWidget {
  const ServerAddressDialog({super.key});

  @override
  ConsumerState<ServerAddressDialog> createState() =>
      _ServerAddressDialogState();
}

class _ServerAddressDialogState extends ConsumerState<ServerAddressDialog> {
  late final TextEditingController _text;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final uri = Uri.parse(AppConfig.apiBaseUrl);
    final current = uri.host == '10.0.2.2' ? '' : '${uri.host}:${uri.port}';
    _text = TextEditingController(text: current);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _apply(String? url) async {
    final store = ref.read(keyValueStoreProvider);
    if (url == null) {
      await store.delete(AppConfig.savedAddressKey);
    } else {
      await store.write(AppConfig.savedAddressKey, url);
    }
    AppConfig.useSavedBaseUrl(url);
    if (!mounted) return;
    final restart = RestartScope.restarter(context);
    Navigator.of(context).pop();
    // Everything (network client, socket, screens) starts again on it.
    restart?.call();
  }

  Future<void> _save() async {
    final url = AppConfig.normalizeServerAddress(_text.text);
    if (url == null) {
      setState(() => _error = S.serverAddressInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref.read(serverCheckProvider)(url);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = S.serverAddressUnreachable(Uri.parse(url).authority);
      });
      return;
    }
    await _apply(url);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(S.serverAddressTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(S.serverAddressBody),
            const SizedBox(height: 16),
            TextField(
              controller: _text,
              enabled: !_busy,
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: S.serverAddressLabel,
                hintText: '192.168.1.10:4000',
                errorText: _error,
                errorMaxLines: 3,
              ),
              onSubmitted: (_) => _busy ? null : _save(),
            ),
            const SizedBox(height: 8),
            Text(
              S.serverAddressCurrent(AppConfig.serverOrigin),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        if (AppConfig.savedBaseUrl != null)
          TextButton(
            onPressed: _busy ? null : () => _apply(null),
            child: const Text(S.serverAddressReset),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text(S.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? S.serverAddressChecking : S.save),
        ),
      ],
    );
  }
}

/// The "Change server address" link, shown only where it makes sense
/// ([AppConfig.canChangeServer]).
class ChangeServerButton extends StatelessWidget {
  const ChangeServerButton({super.key});

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.canChangeServer) return const SizedBox.shrink();
    return TextButton.icon(
      onPressed: () => showServerAddressDialog(context),
      icon: const Icon(Icons.dns_outlined),
      label: const Text(S.changeServerAddress),
    );
  }
}
