import 'package:flutter/material.dart';

/// Screen header from the design: bold, left-aligned title on the page
/// background, no shadow until content scrolls under it. A back button
/// appears automatically when the screen can go back.
///
/// The title is marked as a heading for screen readers and shortens with
/// an ellipsis rather than wrapping out of the bar at large text sizes.
class BhetAppBar extends StatelessWidget implements PreferredSizeWidget {
  const BhetAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions,
    this.bottom,
    this.automaticallyImplyLeading = true,
    this.backgroundColor,
  });

  final String title;

  /// A small grey line under the title (e.g. "Step 2 of 4", "Online").
  final String? subtitle;
  final Widget? leading;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final bool automaticallyImplyLeading;
  final Color? backgroundColor;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleText = Semantics(
      header: true,
      child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
    return AppBar(
      leading: leading,
      automaticallyImplyLeading: automaticallyImplyLeading,
      backgroundColor: backgroundColor,
      actions: [...?actions, const SizedBox(width: 4)],
      bottom: bottom,
      title: subtitle == null
          ? titleText
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                titleText,
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
    );
  }
}
