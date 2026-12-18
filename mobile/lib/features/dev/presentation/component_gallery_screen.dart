import 'package:flutter/material.dart';

import '../../../core/models/intention.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/widgets/activity_art.dart';
import '../../../core/widgets/activity_card.dart';
import '../../../core/widgets/avatar_stack.dart';
import '../../../core/widgets/bhet_app_bar.dart';
import '../../../core/widgets/bhet_bottom_nav.dart';
import '../../../core/widgets/bhet_button.dart';
import '../../../core/widgets/bhet_card.dart';
import '../../../core/widgets/bhet_chip.dart';
import '../../../core/widgets/bhet_segmented.dart';
import '../../../core/widgets/bhet_text_field.dart';
import '../../../core/widgets/chat_bubble.dart';
import '../../../core/widgets/chat_composer.dart';
import '../../../core/widgets/chat_list_tile.dart';
import '../../../core/widgets/checklist_tile.dart';
import '../../../core/widgets/check_success.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/intention_badge.dart';
import '../../../core/widgets/link_tile.dart';
import '../../../core/widgets/loading_skeleton.dart';
import '../../../core/widgets/notification_tile.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/price_tag.dart';
import '../../../core/widgets/profile_card.dart';
import '../../../core/widgets/safety_bottom_sheet.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/status_banner.dart';
import '../../../core/widgets/step_progress.dart';
import '../../../core/widgets/tip_card.dart';

/// Every shared widget in every state, for checking the design system
/// against Figma. Debug and profile builds only: open it with
/// `flutter run --flavor dev --route=/dev/components`.
///
/// The bar at the top switches light/dark and the text size (100%, 150%,
/// 200%) for the widgets below it, without changing the app's settings.
class ComponentGalleryScreen extends StatefulWidget {
  const ComponentGalleryScreen({
    super.key,
    this.initialDark = false,
    this.initialScale = 1,
  });

  final bool initialDark;

  /// 1, 1.5 or 2.
  final double initialScale;

  @override
  State<ComponentGalleryScreen> createState() => _ComponentGalleryScreenState();
}

class _ComponentGalleryScreenState extends State<ComponentGalleryScreen> {
  late bool _dark = widget.initialDark;
  late double _scale = widget.initialScale;

  @override
  Widget build(BuildContext context) {
    final theme = _dark ? AppTheme.dark() : AppTheme.light();
    return Theme(
      data: theme,
      child: MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(_scale)),
        child: Scaffold(
          appBar: BhetAppBar(
            title: 'Components',
            subtitle: 'BHET design system',
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(64),
              child: _Controls(
                dark: _dark,
                scale: _scale,
                onDark: (value) => setState(() => _dark = value),
                onScale: (value) => setState(() => _scale = value),
              ),
            ),
          ),
          body: ListView(
            key: const ValueKey('gallery-list'),
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              0,
              Spacing.md,
              Spacing.xxl,
            ),
            children: const [
              _Section('Buttons', _Buttons()),
              _Section('Text fields', _Fields()),
              _Section('Chips and tags', _Chips()),
              _Section('Cards', _Cards()),
              _Section('Step progress', _Steps()),
              _Section('Profile card', _ProfileCards()),
              _Section('Activity card', _ActivityCards()),
              _Section('Chat', _Chat()),
              _Section('Badges, prices, avatars', _Badges()),
              _Section('Empty and error states', _States()),
              _Section('Loading skeletons', _Skeletons()),
              _Section('Success check', _Success()),
              _Section('Safety sheet', _Safety()),
              _Section('Rows, notifications, checklists', _Rows()),
              _Section('Bottom navigation', _Nav()),
            ],
          ),
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.dark,
    required this.scale,
    required this.onDark,
    required this.onScale,
  });

  final bool dark;
  final double scale;
  final ValueChanged<bool> onDark;
  final ValueChanged<double> onScale;

  @override
  Widget build(BuildContext context) {
    // The controls themselves never scale, so they stay usable at 200%.
    return MediaQuery.withNoTextScaling(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.sm,
        ),
        child: Row(
          children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.light_mode_outlined),
                  label: Text('Light'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.dark_mode_outlined),
                  label: Text('Dark'),
                ),
              ],
              selected: {dark},
              onSelectionChanged: (value) => onDark(value.first),
            ),
            const SizedBox(width: Spacing.sm),
            SegmentedButton<double>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 1, label: Text('100%')),
                ButtonSegment(value: 1.5, label: Text('150%')),
                ButtonSegment(value: 2, label: Text('200%')),
              ],
              selected: {scale},
              onSelectionChanged: (value) => onScale(value.first),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.child);

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: title),
        const SizedBox(height: Spacing.sm),
        child,
        const SizedBox(height: Spacing.md),
      ],
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Spacing.sm, bottom: Spacing.xs),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

void _noop() {}

class _Buttons extends StatelessWidget {
  const _Buttons();

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: Spacing.sm + 4);
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BhetButton.primary(label: 'Get started', onPressed: _noop),
        gap,
        BhetButton.secondary(
          label: 'Pay with eSewa',
          icon: Icons.account_balance_wallet_outlined,
          onPressed: _noop,
        ),
        gap,
        BhetButton.outline(label: 'Log in', onPressed: _noop),
        gap,
        BhetButton.danger(
          label: 'Submit report',
          icon: Icons.flag_outlined,
          onPressed: _noop,
        ),
        gap,
        BhetButton.primary(label: 'Saving', onPressed: _noop, isLoading: true),
        gap,
        BhetButton.secondary(
          label: 'Paying',
          onPressed: _noop,
          isLoading: true,
        ),
        gap,
        BhetButton.primary(label: 'Continue (disabled)', onPressed: null),
        gap,
        BhetButton.outline(label: 'Outline (disabled)', onPressed: null),
        gap,
        Wrap(
          spacing: Spacing.sm,
          children: [
            BhetButton.text(label: 'Skip', onPressed: _noop),
            BhetButton.text(label: 'See all', onPressed: _noop),
            BhetButton.primary(label: 'Small', onPressed: _noop, expand: false),
          ],
        ),
      ],
    );
  }
}

class _Fields extends StatefulWidget {
  const _Fields();

  @override
  State<_Fields> createState() => _FieldsState();
}

class _FieldsState extends State<_Fields> {
  final _name = TextEditingController(text: 'Maya Chen');
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _bio = TextEditingController();
  final _search = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _bio, _search]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: Spacing.md);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BhetTextField(
          controller: _name,
          label: 'Full name',
          prefixIcon: Icons.person_outline_rounded,
        ),
        gap,
        BhetTextField(
          controller: _email,
          label: 'Email',
          hint: 'you@example.com',
          helperText: 'We send a 6-digit code to check it',
          keyboardType: TextInputType.emailAddress,
        ),
        gap,
        PasswordField(controller: _password, label: 'Password'),
        gap,
        const BhetTextField(
          label: 'Email',
          errorText: 'Enter a valid email address',
        ),
        gap,
        const BhetTextField(label: 'Date of birth (disabled)', enabled: false),
        gap,
        BhetTextField(
          controller: _bio,
          label: 'Bio',
          hint: 'A line or two about you',
          minLines: 3,
          maxLines: 5,
          maxLength: 300,
        ),
        gap,
        BhetSearchField(controller: _search, hint: 'Search chats'),
      ],
    );
  }
}

class _Chips extends StatefulWidget {
  const _Chips();

  @override
  State<_Chips> createState() => _ChipsState();
}

class _ChipsState extends State<_Chips> {
  final _selected = {'Hiking', 'Coffee'};
  String _mode = 'Friends';
  static const _all = ['Hiking', 'Coffee', 'Music', 'Photography', 'Momo'];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            for (final interest in _all)
              BhetChip(
                label: interest,
                selected: _selected.contains(interest),
                onSelected: (on) => setState(
                  () =>
                      on ? _selected.add(interest) : _selected.remove(interest),
                ),
              ),
            const BhetChip(
              label: 'Disabled',
              selected: false,
              onSelected: null,
            ),
            const BhetChip(
              label: 'Disabled on',
              selected: true,
              onSelected: null,
            ),
          ],
        ),
        const _Caption('Segmented toggle (Discover)'),
        BhetSegmentedControl<String>(
          segments: const [
            BhetSegment(value: 'Friends', label: 'Friends'),
            BhetSegment(value: 'Dating', label: 'Dating'),
            BhetSegment(value: 'Both', label: 'Both'),
          ],
          selected: _mode,
          onChanged: (mode) => setState(() => _mode = mode),
        ),
        const SizedBox(height: Spacing.sm),
        const BhetSegmentedControl<String>(
          segments: [
            BhetSegment(value: 'Friends', label: 'Friends'),
            BhetSegment(value: 'Dating', label: 'Dating'),
          ],
          selected: 'Friends',
          onChanged: null,
        ),
        const _Caption('Tags (read only)'),
        const Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            BhetTag(label: 'Hiking', highlighted: true),
            BhetTag(label: 'Coffee'),
            BhetTag(label: 'Within 5 km', icon: Icons.place_outlined),
            IntentionBadge(intention: Intention.friends),
            IntentionBadge(intention: Intention.dating),
          ],
        ),
      ],
    );
  }
}

class _Cards extends StatelessWidget {
  const _Cards();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BhetCard(
          child: Text(
            'A plain card groups content on the mint background.',
            style: theme.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: Spacing.sm + 4),
        BhetCard(
          onTap: _noop,
          semanticLabel: 'Safety center',
          child: Row(
            children: [
              Icon(
                Icons.health_and_safety_outlined,
                color: theme.colorScheme.secondary,
              ),
              const SizedBox(width: Spacing.sm + 4),
              const Expanded(child: Text('Tappable card (Safety center)')),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
        const SizedBox(height: Spacing.sm + 4),
        const StatusBanner(
          kind: StatusKind.success,
          message: 'Booking confirmed. We sent the details to your inbox.',
        ),
        const SizedBox(height: Spacing.sm),
        const StatusBanner(
          kind: StatusKind.warning,
          message: 'Demo payment: no real money moves.',
        ),
        const SizedBox(height: Spacing.sm),
        const StatusBanner(kind: StatusKind.error, message: 'Could not save'),
      ],
    );
  }
}

class _Steps extends StatefulWidget {
  const _Steps();

  @override
  State<_Steps> createState() => _StepsState();
}

class _StepsState extends State<_Steps> {
  int _booking = 1;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StepProgress(current: 2, total: 4, label: 'About you'),
        const SizedBox(height: Spacing.md),
        StepTabs(
          steps: const ['Activity', 'Time', 'Place', 'Pay'],
          current: _booking,
          onStepTapped: (i) => setState(() => _booking = i),
        ),
        const SizedBox(height: Spacing.sm),
        Row(
          children: [
            Expanded(
              child: BhetButton.outline(
                label: 'Back',
                onPressed: _booking == 0
                    ? null
                    : () => setState(() => _booking--),
              ),
            ),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: BhetButton.primary(
                label: 'Next',
                onPressed: _booking == 3
                    ? null
                    : () => setState(() => _booking++),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProfileCards extends StatelessWidget {
  const _ProfileCards();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Caption('Fixed height (as in the swiper)'),
        SizedBox(
          height: 520,
          child: ProfileCard(
            name: 'Maya Chen',
            age: 26,
            intention: Intention.friends,
            area: 'Lalitpur',
            distanceLabel: 'Within 5 km',
            sharedInterests: const ['Hiking', 'Coffee'],
            otherInterests: const ['Music'],
            reason: 'You both like hiking and are free on weekends.',
            onTap: _noop,
            trailing: IconButton.filledTonal(
              tooltip: 'Safety with Maya',
              icon: const Icon(Icons.shield_outlined),
              onPressed: _noop,
            ),
          ),
        ),
        const _Caption('In a list (4:5 photo), dating, few details'),
        const ProfileCard(
          name: 'Aarav',
          age: 29,
          intention: Intention.dating,
          area: 'Kathmandu',
        ),
      ],
    );
  }
}

class _ActivityCards extends StatelessWidget {
  const _ActivityCards();

  static const _people = <AvatarPerson>[
    (name: 'Aarav', photoUrl: null),
    (name: 'Bibek', photoUrl: null),
    (name: 'Sita', photoUrl: null),
    (name: 'Maya', photoUrl: null),
  ];

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ActivityCard(
          title: 'Sunset trails',
          dateLabel: 'Sat 14 Dec · 4:30 PM',
          place: 'Shivapuri trailhead, Budhanilkantha',
          price: 1200,
          participants: _people,
          participantCount: 9,
          onTap: _noop,
        ),
        SizedBox(height: Spacing.sm + 4),
        ActivityCard(
          title: 'Board games and momo',
          art: ActivityArt(kind: 'GAMES', iconSize: 36),
          dateLabel: 'Sun 15 Dec · 2:00 PM',
          place: 'Jhamsikhel, Lalitpur',
          price: 0,
          onTap: _noop,
        ),
      ],
    );
  }
}

class _Chat extends StatelessWidget {
  const _Chat();

  @override
  Widget build(BuildContext context) {
    return BhetCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.all(Spacing.md),
            child: PageHeader(eyebrow: 'Your connections', title: 'Chats'),
          ),
          ChatListTile(
            name: 'Maya Chen',
            lastMessage: 'See you at the trailhead!',
            timeLabel: '10:42',
            unread: 2,
            badge: const IntentionBadge(intention: Intention.friends),
            badgeLabel: Intention.friends.label,
            onTap: _noop,
          ),
          const Divider(indent: 80),
          ChatListTile(
            name: 'Bibek',
            lastMessage: 'Thanks, that was fun',
            timeLabel: 'Yesterday',
            onTap: _noop,
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.all(Spacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TipCard(
                  label: 'Safety tip',
                  message: 'Meet in a public place and never send money.',
                  actionLabel: 'Safety tips',
                  onAction: _noop,
                ),
                ChatDayDivider(label: 'Today'),
                ChatBubble(
                  text: 'Hi Maya! Are you joining Sunset trails?',
                  isMine: true,
                  senderName: 'Maya',
                  time: '10:30',
                  status: BubbleStatus.seen,
                ),
                ChatBubble(
                  text: 'Yes!',
                  isMine: false,
                  senderName: 'Maya',
                  position: BubblePosition.first,
                ),
                ChatBubble(
                  text: 'I booked a spot this morning.',
                  isMine: false,
                  senderName: 'Maya',
                  position: BubblePosition.middle,
                ),
                ChatBubble(
                  text: 'See you at the trailhead!',
                  isMine: false,
                  senderName: 'Maya',
                  time: '10:42',
                  position: BubblePosition.last,
                ),
                ChatBubble(
                  text: 'Great, see you there',
                  isMine: true,
                  senderName: 'Maya',
                  time: '10:43',
                  status: BubbleStatus.sending,
                ),
                ChatBubble(
                  text: 'Should I bring water?',
                  isMine: true,
                  senderName: 'Maya',
                  time: '10:44',
                  status: BubbleStatus.failed,
                  onRetry: _noop,
                ),
                SizedBox(height: Spacing.sm),
                TypingIndicator(name: 'Maya'),
              ],
            ),
          ),
          const _ComposerDemo(),
        ],
      ),
    );
  }
}

class _ComposerDemo extends StatefulWidget {
  const _ComposerDemo();

  @override
  State<_ComposerDemo> createState() => _ComposerDemoState();
}

class _ComposerDemoState extends State<_ComposerDemo> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChatComposer(
      controller: _controller,
      canSend: _controller.text.trim().isNotEmpty,
      onSend: _controller.clear,
      suggestions: const ['Best momo near you?', 'Which trek is next?'],
      onSuggestion: (text) => _controller.text = text,
    );
  }
}

class _Badges extends StatelessWidget {
  const _Badges();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            StatusBadge.verified(),
            StatusBadge.pending(),
            StatusBadge.notVerified(),
            StatusBadge(
              label: 'Paid',
              icon: Icons.check_circle_outline_rounded,
              tone: BadgeTone.success,
            ),
            StatusBadge(
              label: 'Cancelled',
              icon: Icons.cancel_outlined,
              tone: BadgeTone.danger,
            ),
            StatusBadge(
              label: 'Demo',
              icon: Icons.science_outlined,
              tone: BadgeTone.info,
            ),
            StatusBadge(
              label: 'New',
              icon: Icons.fiber_new_outlined,
              tone: BadgeTone.brand,
            ),
          ],
        ),
        _Caption('Prices'),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PriceTag(amount: 0),
            PriceTag(amount: 1200),
            PriceTag(amount: 125000),
            PriceTag(amount: 284.5, large: true),
          ],
        ),
        _Caption('Avatar stacks'),
        Wrap(
          spacing: Spacing.lg,
          runSpacing: Spacing.sm,
          children: [
            AvatarStack(
              people: [
                (name: 'Aarav', photoUrl: null),
                (name: 'Bibek', photoUrl: null),
              ],
            ),
            AvatarStack(
              people: [
                (name: 'Aarav', photoUrl: null),
                (name: 'Bibek', photoUrl: null),
                (name: 'Sita', photoUrl: null),
                (name: 'Maya', photoUrl: null),
              ],
              total: 12,
            ),
          ],
        ),
      ],
    );
  }
}

class _States extends StatelessWidget {
  const _States();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BhetCard(
          child: EmptyState(
            icon: Icons.person_search_outlined,
            title: 'No one nearby',
            message: 'Try a wider distance or age range to see more people.',
            primaryLabel: 'Expand filters',
            onPrimary: _noop,
          ),
        ),
        SizedBox(height: Spacing.sm + 4),
        BhetCard(
          child: EmptyState(
            icon: Icons.groups_2_outlined,
            title: 'Go together',
            message: 'Invite a connection to an activity and go as a pair.',
            primaryLabel: 'Browse activities',
            onPrimary: _noop,
            secondaryLabel: 'Not now',
            onSecondary: _noop,
          ),
        ),
        SizedBox(height: Spacing.sm + 4),
        BhetCard(
          child: ErrorState(
            message: 'The server took too long to answer.',
            onRetry: _noop,
          ),
        ),
        SizedBox(height: Spacing.sm + 4),
        BhetCard(
          child: ErrorState(
            message: 'Check your internet and try again.',
            isConnectivity: true,
            onRetry: _noop,
          ),
        ),
      ],
    );
  }
}

class _Skeletons extends StatelessWidget {
  const _Skeletons();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(
          height: 420,
          child: LoadingSkeleton.card(label: 'Loading people near you'),
        ),
        const SizedBox(height: Spacing.md),
        LoadingSkeleton.list(rows: 3),
        const SizedBox(height: Spacing.md),
        LoadingSkeleton.list(rows: 2, square: true),
      ],
    );
  }
}

class _Success extends StatefulWidget {
  const _Success();

  @override
  State<_Success> createState() => _SuccessState();
}

class _SuccessState extends State<_Success> {
  int _run = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        CheckSuccess(key: ValueKey(_run), semanticLabel: 'Booking confirmed'),
        const SizedBox(height: Spacing.sm),
        BhetButton.text(
          label: 'Play again',
          icon: Icons.replay_rounded,
          onPressed: () => setState(() => _run++),
        ),
      ],
    );
  }
}

class _Safety extends StatefulWidget {
  const _Safety();

  @override
  State<_Safety> createState() => _SafetyState();
}

class _SafetyState extends State<_Safety> {
  String? _picked;

  Future<void> _open() async {
    final picked = await showSafetyBottomSheet<String>(
      context,
      title: 'Safety with Maya',
      message: 'Maya won\'t know which option you pick.',
      options: const [
        SafetySheetOption(
          value: 'hide',
          icon: Icons.visibility_off_outlined,
          title: 'Hide',
          subtitle: 'Stop seeing Maya in Discover',
        ),
        SafetySheetOption(
          value: 'block',
          icon: Icons.block_rounded,
          title: 'Block',
          subtitle: 'Maya can no longer see or message you',
          danger: true,
        ),
        SafetySheetOption(
          value: 'report',
          icon: Icons.flag_outlined,
          title: 'Report',
          subtitle: 'Tell us what happened',
          danger: true,
        ),
        SafetySheetOption(
          value: 'tips',
          icon: Icons.health_and_safety_outlined,
          title: 'Safety tips',
        ),
      ],
    );
    if (mounted) setState(() => _picked = picked ?? 'nothing');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BhetButton.outline(
          label: 'Open safety sheet',
          icon: Icons.shield_outlined,
          onPressed: _open,
        ),
        if (_picked != null) _Caption('Picked: $_picked'),
      ],
    );
  }
}

class _Nav extends StatefulWidget {
  const _Nav();

  @override
  State<_Nav> createState() => _NavState();
}

class _NavState extends State<_Nav> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: Radii.cardAll,
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        child: Padding(
          padding: const EdgeInsets.only(top: Spacing.xl),
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: BhetBottomNav(
              currentIndex: _index,
              onSelected: (i) => setState(() => _index = i),
              centerAction: const BhetNavAction(
                icon: Icons.add_rounded,
                label: 'Plan something',
                onPressed: _noop,
              ),
              items: const [
                BhetNavItem(
                  icon: Icons.explore_outlined,
                  activeIcon: Icons.explore,
                  label: 'Discover',
                ),
                BhetNavItem(
                  icon: Icons.local_activity_outlined,
                  activeIcon: Icons.local_activity,
                  label: 'Activities',
                ),
                BhetNavItem(
                  icon: Icons.chat_bubble_outline_rounded,
                  activeIcon: Icons.chat_bubble_rounded,
                  label: 'Chats',
                  badgeCount: 3,
                ),
                BhetNavItem(
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                  label: 'Profile',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Rows extends StatelessWidget {
  const _Rows();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TipCard(
          tone: TipTone.danger,
          icon: Icons.emergency_outlined,
          label: 'Need help right now?',
          message: 'In an emergency in Nepal, call Police 100.',
        ),
        SizedBox(height: Spacing.md),
        LinkGroup(
          children: [
            LinkTile(
              icon: Icons.password_rounded,
              title: 'Change password',
              onTap: _noop,
            ),
            LinkTile(
              icon: Icons.verified_user_outlined,
              title: 'Identity verification',
              subtitle: 'Pending review',
              onTap: _noop,
            ),
            LinkTile(
              icon: Icons.delete_forever_outlined,
              title: 'Delete account',
              destructive: true,
              onTap: _noop,
            ),
          ],
        ),
        SizedBox(height: Spacing.md),
        BhetCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              NotificationTile(
                icon: Icons.chat_bubble_outline_rounded,
                title: 'New message',
                body: 'Maya sent you 2 messages',
                timeLabel: '10:42 AM',
                unread: true,
                onTap: _noop,
              ),
              Divider(height: 1, indent: 72),
              NotificationTile(
                icon: Icons.event_outlined,
                title: 'Meetup plan',
                body: 'Maya accepted your meetup plan',
                timeLabel: 'Nov 26, 6:10 PM',
                unread: false,
                onTap: _noop,
              ),
            ],
          ),
        ),
        SizedBox(height: Spacing.md),
        LinkGroup(
          children: [
            ChecklistTile(
              title: 'Take a selfie',
              subtitle: 'A quick photo of your face',
              done: true,
            ),
            ChecklistTile(
              title: 'Photo ID',
              subtitle: 'Citizenship card, passport or licence',
              done: false,
              onAction: _noop,
            ),
          ],
        ),
      ],
    );
  }
}
