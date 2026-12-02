import 'package:flutter/material.dart';

/// Hero tags for photos that fly from a list to the screen they open.
///
/// Each tag is namespaced by the tab it lives in. The bottom bar keeps
/// every tab alive off screen, and two heroes with the same tag in one
/// subtree are an error, so the same person in Discover and in Chats must
/// not share a tag.
abstract final class HeroTags {
  /// Discover card photo -> profile detail header.
  static Object discoverPhoto(int userId) => ('discover-photo', userId);

  /// Chats row avatar -> chat bar avatar -> their profile photo.
  static Object chatPhoto(int connectionId) => ('chat-photo', connectionId);

  /// Activities card picture -> activity detail header.
  static Object activityArt(int activityId) => ('activity-art', activityId);
}

/// A [Hero] around a photo, or just the photo when [tag] is null.
///
/// The flight is a plain rectangle tween; when animations are turned off
/// (Settings > Accessibility > Remove animations) the photo doesn't fly.
class PhotoHero extends StatelessWidget {
  const PhotoHero({super.key, required this.tag, required this.child});

  final Object? tag;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tag = this.tag;
    if (tag == null) return child;
    return HeroMode(
      enabled: !MediaQuery.disableAnimationsOf(context),
      child: Hero(
        tag: tag,
        // The photo in flight has no text, so it needs no Material
        // ancestor; a transparent one avoids the yellow-underline look if
        // a label is ever added.
        flightShuttleBuilder:
            (_, animation, direction, fromContext, toContext) {
              final hero =
                  (direction == HeroFlightDirection.push
                          ? toContext.widget
                          : fromContext.widget)
                      as Hero;
              return Material(
                type: MaterialType.transparency,
                child: hero.child,
              );
            },
        child: child,
      ),
    );
  }
}
