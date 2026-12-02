import 'package:flutter/widgets.dart';

/// Lets the app start over (new providers, network client, socket and
/// router) without closing it, e.g. after the server address changed.
/// Wraps the whole app in `main.dart`.
class RestartScope extends StatefulWidget {
  const RestartScope({super.key, required this.child});

  final Widget child;

  /// A callback that rebuilds everything below the nearest [RestartScope],
  /// or null when there is none (widget tests pump the app without it).
  /// Look it up before closing the route the [context] belongs to.
  static VoidCallback? restarter(BuildContext context) =>
      context.findAncestorStateOfType<_RestartScopeState>()?._restart;

  @override
  State<RestartScope> createState() => _RestartScopeState();
}

class _RestartScopeState extends State<RestartScope> {
  Key _key = UniqueKey();

  void _restart() => setState(() => _key = UniqueKey());

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: _key, child: widget.child);
}
