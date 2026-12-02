import 'package:flutter/material.dart';

import 'network_photo.dart';

/// One face in an [AvatarStack].
typedef AvatarPerson = ({String name, String? photoUrl});

/// Overlapping round avatars with a "+N" bubble, for who has joined an
/// activity. Screen readers hear one sentence such as
/// "5 people joined: Aarav, Bibek and 3 others".
class AvatarStack extends StatelessWidget {
  const AvatarStack({
    super.key,
    required this.people,
    this.total,
    this.maxVisible = 4,
    this.radius = 16,
    this.verb = 'joined',
  });

  final List<AvatarPerson> people;

  /// Everyone, when only some faces were loaded. Defaults to [people].length.
  final int? total;
  final int maxVisible;
  final double radius;

  /// Completes the spoken sentence: "5 people joined".
  final String verb;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final count = total ?? people.length;
    final shown = people.take(maxVisible).toList();
    final extra = count - shown.length;
    final size = radius * 2;
    final step = radius * 1.35;
    final slots = shown.length + (extra > 0 ? 1 : 0);
    if (slots == 0) return const SizedBox.shrink();

    Widget ring(Widget child) => Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        shape: BoxShape.circle,
      ),
      child: child,
    );

    return Semantics(
      container: true,
      label: _spoken(count),
      excludeSemantics: true,
      child: SizedBox(
        height: size + 4,
        width: step * (slots - 1) + size + 4,
        child: Stack(
          children: [
            for (var i = 0; i < shown.length; i++)
              Positioned(
                left: step * i,
                child: ring(
                  UserAvatar(
                    name: shown[i].name,
                    photoUrl: shown[i].photoUrl,
                    radius: radius,
                  ),
                ),
              ),
            if (extra > 0)
              Positioned(
                left: step * shown.length,
                child: ring(
                  CircleAvatar(
                    radius: radius,
                    backgroundColor: scheme.primaryContainer,
                    child: Text(
                      '+$extra',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontSize: radius * 0.7,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _spoken(int count) {
    final names = people.take(2).map((p) => p.name).toList();
    final others = count - names.length;
    final who = switch ((names.length, others)) {
      (0, _) => '',
      (1, 0) => names[0],
      (2, 0) => '${names[0]} and ${names[1]}',
      (_, 1) => '${names.join(', ')} and 1 other',
      _ => '${names.join(', ')} and $others others',
    };
    final howMany = count == 1 ? '1 person' : '$count people';
    return who.isEmpty ? '$howMany $verb' : '$howMany $verb: $who';
  }
}
