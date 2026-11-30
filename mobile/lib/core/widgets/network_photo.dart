import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/media_url.dart';

/// Builds the widget for a remote photo. Overridden in widget tests, because
/// the image cache needs platform plugins that tests don't have.
typedef PhotoBuilder = Widget Function(
  BuildContext context,
  String url,
  BoxFit fit,
);

final photoBuilderProvider = Provider<PhotoBuilder>((ref) {
  return (context, url, fit) => CachedNetworkImage(
    imageUrl: resolveMediaUrl(url),
    fit: fit,
    placeholder: (context, _) => const ColoredBox(color: Colors.black12),
    errorWidget: (context, _, _) => const Center(
      child: Icon(
        Icons.broken_image_outlined,
        semanticLabel: 'Photo could not be loaded',
      ),
    ),
  );
});

/// A photo with a description for screen readers (never decorative-only).
class NetworkPhoto extends ConsumerWidget {
  const NetworkPhoto({
    super.key,
    required this.url,
    required this.semanticLabel,
    this.fit = BoxFit.cover,
  });

  final String url;
  final String semanticLabel;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Semantics(
      image: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: ref.watch(photoBuilderProvider)(context, url, fit),
      ),
    );
  }
}

/// Round avatar: the first photo, or the initial on a coloured circle.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.radius = 28,
  });

  final String name;
  final String? photoUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = radius * 2;
    if (photoUrl != null) {
      return ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: NetworkPhoto(url: photoUrl!, semanticLabel: 'Photo of $name'),
        ),
      );
    }
    return Semantics(
      label: 'No photo of $name',
      child: CircleAvatar(
        radius: radius,
        backgroundColor: scheme.primaryContainer,
        child: ExcludeSemantics(
          child: Text(
            name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            style: TextStyle(
              fontSize: radius * 0.8,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}
