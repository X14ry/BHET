import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/spacing.dart';

/// The bottom of a chat (Figma "Chat with Maya"): optional suggestion
/// chips (icebreakers) in a row that scrolls sideways, then a rounded
/// message field and a round pink Send button.
///
/// Tapping a chip calls [onSuggestion]; the screen decides what to do (it
/// fills the field, so the person can still edit before sending). Send is
/// disabled until [canSend]. The field grows to 5 lines.
class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.canSend,
    required this.onSend,
    this.onChanged,
    this.suggestions = const [],
    this.onSuggestion,
    this.maxLength = 1000,
  });

  final TextEditingController controller;
  final bool canSend;
  final VoidCallback onSend;
  final ValueChanged<String>? onChanged;
  final List<String> suggestions;
  final ValueChanged<String>? onSuggestion;
  final int maxLength;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const pill = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(24)),
      borderSide: BorderSide.none,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (suggestions.isNotEmpty)
              Semantics(
                container: true,
                label: S.icebreakers,
                explicitChildNodes: true,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.md,
                    Spacing.sm,
                    Spacing.md,
                    0,
                  ),
                  child: Row(
                    children: [
                      for (final text in suggestions)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: Spacing.sm,
                          ),
                          child: SuggestionChip(
                            label: text,
                            onPressed: onSuggestion == null
                                ? null
                                : () => onSuggestion!(text),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.md,
                Spacing.sm,
                Spacing.sm,
                Spacing.sm,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: maxLength,
                      textCapitalization: TextCapitalization.sentences,
                      keyboardType: TextInputType.multiline,
                      onChanged: onChanged,
                      decoration: InputDecoration(
                        // The label stays inside the field as its
                        // placeholder; it is also what screen readers hear.
                        labelText: S.messageHint,
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        counterText: '',
                        filled: true,
                        fillColor: scheme.surfaceContainerHigh,
                        border: pill,
                        enabledBorder: pill,
                        focusedBorder: OutlineInputBorder(
                          borderRadius: const BorderRadius.all(
                            Radius.circular(24),
                          ),
                          borderSide: BorderSide(
                            color: scheme.primary,
                            width: 2,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: Spacing.md + 2,
                          vertical: Spacing.sm + 6,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Spacing.xs),
                  IconButton.filled(
                    tooltip: S.send,
                    onPressed: canSend ? onSend : null,
                    iconSize: 22,
                    style: IconButton.styleFrom(
                      minimumSize: const Size(52, 52),
                    ),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An outlined pill with a speech-bubble icon: a reply someone can tap to
/// use ("Which trek is on your list?"). At least 48 dp tall.
class SuggestionChip extends StatelessWidget {
  const SuggestionChip({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ActionChip(
      avatar: Icon(
        Icons.chat_bubble_outline_rounded,
        size: 16,
        color: scheme.primary,
      ),
      label: Text(label),
      onPressed: onPressed,
      backgroundColor: scheme.surfaceContainerLowest,
      side: BorderSide(color: scheme.outlineVariant),
      shape: const StadiumBorder(),
      labelStyle: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: scheme.onSurface),
    );
  }
}
