import 'package:flutter/material.dart';

import '../theme/spacing.dart';

/// One tab in [BhetBottomNav].
class BhetNavItem {
  const BhetNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badgeCount = 0,
    this.tooltip,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;

  /// Unread count on the icon (0 hides it).
  final int badgeCount;

  /// Shown on long press, e.g. "Chats, 2 unread messages" (screen readers
  /// already hear the tab's own label).
  final String? tooltip;
}

/// The raised pink button in the middle of the bar (the design's "Go").
class BhetNavAction {
  const BhetNavAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;

  /// Spoken and shown as a tooltip.
  final String label;
  final VoidCallback onPressed;
}

/// The app's bottom bar: white, rounded top corners, soft shadow. The
/// active tab is pink with a filled icon and a bold label; inactive tabs
/// are grey outlines, so the selection shows by shape as well as colour.
/// An optional [centerAction] sits raised between the two halves.
///
/// Each tab is a 48 dp+ button that screen readers hear as
/// "Chats, tab 3 of 4, 2 unread" with its selected state.
class BhetBottomNav extends StatelessWidget {
  const BhetBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelected,
    this.centerAction,
  }) : assert(currentIndex >= 0 && currentIndex < items.length);

  final List<BhetNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final BhetNavAction? centerAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final half = (items.length / 2).ceil();

    Widget tab(int i) => Expanded(
      child: _NavTab(
        item: items[i],
        index: i,
        count: items.length,
        selected: i == currentIndex,
        onTap: () => onSelected(i),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Radii.sheet),
        ),
        boxShadow: dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 16,
                  offset: Offset(0, -4),
                ),
              ],
        border: dark
            ? Border(top: BorderSide(color: scheme.outlineVariant))
            : null,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.sm,
            vertical: Spacing.xs + 2,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < half; i++) tab(i),
              if (centerAction != null) _CenterButton(action: centerAction!),
              for (var i = half; i < items.length; i++) tab(i),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.item,
    required this.index,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final BhetNavItem item;
  final int index;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    final spoken = [
      item.label,
      'tab ${index + 1} of $count',
      if (item.badgeCount > 0) '${item.badgeCount} unread',
    ].join(', ');

    final tab = Semantics(
      label: spoken,
      button: true,
      selected: selected,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.inputAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? scheme.primaryContainer
                        : Colors.transparent,
                    borderRadius: Radii.pillAll,
                  ),
                  child: Badge(
                    isLabelVisible: item.badgeCount > 0,
                    label: Text(
                      item.badgeCount > 99 ? '99+' : '${item.badgeCount}',
                    ),
                    child: Icon(
                      selected ? item.activeIcon : item.icon,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final tooltip = item.tooltip;
    return tooltip == null
        ? tab
        : Tooltip(message: tooltip, excludeFromSemantics: true, child: tab);
  }
}

class _CenterButton extends StatelessWidget {
  const _CenterButton({required this.action});

  final BhetNavAction action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
      child: Semantics(
        button: true,
        label: action.label,
        excludeSemantics: true,
        child: Tooltip(
          message: action.label,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: Shadows.raised,
            ),
            child: Material(
              color: scheme.primary,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: action.onPressed,
                child: SizedBox.square(
                  dimension: 56,
                  child: Icon(action.icon, color: scheme.onPrimary, size: 28),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
