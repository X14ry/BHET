import 'package:flutter/material.dart';

import '../theme/spacing.dart';
import 'page_header.dart';

/// Layout for the sign-up, log-in and setup screens ("Create your account",
/// "Tell us about you"): a plain top bar with only a back button (and
/// optional [actions]), then a bold left-aligned title, a grey subtitle and
/// the form, in a scrolling, width-limited column.
///
/// The title is the screen's heading for screen readers. Everything scrolls,
/// so forms stay usable at 200% text size and with the keyboard open.
class EntryPage extends StatelessWidget {
  const EntryPage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.header,
    this.onBack,
    this.showBack = true,
    this.actions,
    this.barTitle,
    this.eyebrow,
  });

  final String title;
  final String? subtitle;

  /// Above the title, such as a [StepProgress].
  final Widget? header;
  final List<Widget> children;

  /// Where the back button goes; null uses the normal back navigation.
  final VoidCallback? onBack;
  final bool showBack;
  final List<Widget>? actions;

  /// A small title in the top bar (e.g. the app name); usually empty.
  final String? barTitle;

  /// A short pink line above the title naming the area ("Discovery").
  final String? eyebrow;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: showBack && onBack == null,
        leading: showBack && onBack != null
            ? BackButton(onPressed: onBack)
            : null,
        title: barTitle == null ? null : Text(barTitle!),
        actions: [
          ...?actions,
          const SizedBox(width: Spacing.xs),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.sm,
            Spacing.lg,
            Spacing.lg,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: Spacing.maxContentWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (header != null) ...[
                    header!,
                    const SizedBox(height: Spacing.lg),
                  ],
                  PageHeader(
                    title: title,
                    eyebrow: eyebrow,
                    subtitle: subtitle,
                  ),
                  const SizedBox(height: Spacing.lg),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
