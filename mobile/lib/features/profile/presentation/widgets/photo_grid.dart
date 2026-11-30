import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/state_views.dart';
import '../../data/models/profile_models.dart';
import '../../data/repository/photo_picker.dart';
import '../../providers/profile_providers.dart';

/// Up to 4 photos in a 2 x 2 grid. Each photo has a menu (make main, delete);
/// an empty slot adds a photo from the gallery or the camera.
class PhotoGrid extends ConsumerWidget {
  const PhotoGrid({super.key, required this.photos});

  final List<Photo> photos;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final source = await showModalBottomSheet<PhotoSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text(S.fromGallery),
              onTap: () => Navigator.pop(context, PhotoSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text(S.fromCamera),
              onTap: () => Navigator.pop(context, PhotoSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final editor = ref.read(photoEditorProvider.notifier);
    await editor.add(source);
    final error = editor.error;
    if (error != null && context.mounted) {
      showAppSnackBar(context, error.message);
    }
  }

  Future<void> _onMenu(
    BuildContext context,
    WidgetRef ref,
    _PhotoAction action,
    Photo photo,
  ) async {
    final editor = ref.read(photoEditorProvider.notifier);
    switch (action) {
      case _PhotoAction.makeMain:
        await editor.makeMain(photo.id, photos);
      case _PhotoAction.delete:
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('${S.deletePhoto}?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text(S.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text(S.deletePhoto),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        await editor.remove(photo.id);
    }
    final error = editor.error;
    if (error != null && context.mounted) {
      showAppSnackBar(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(photoEditorProvider).isLoading;
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        GridView.count(
          crossAxisCount: 2,
          mainAxisSpacing: Spacing.sm,
          crossAxisSpacing: Spacing.sm,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final (index, photo) in photos.indexed)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NetworkPhoto(
                      url: photo.url,
                      semanticLabel: index == 0
                          ? '${S.mainPhoto}, photo 1'
                          : 'Photo ${index + 1}',
                    ),
                    if (index == 0)
                      Positioned(
                        left: Spacing.sm,
                        right: Spacing.sm,
                        bottom: Spacing.sm,
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.bottomLeft,
                          child: Chip(
                            avatar: Icon(Icons.star, size: 16),
                            label: Text(S.mainPhoto),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: PopupMenuButton<_PhotoAction>(
                        tooltip: 'Options for photo ${index + 1}',
                        icon: CircleAvatar(
                          backgroundColor: scheme.surface.withValues(
                            alpha: 0.85,
                          ),
                          child: const Icon(Icons.more_vert),
                        ),
                        onSelected: (action) =>
                            _onMenu(context, ref, action, photo),
                        itemBuilder: (context) => [
                          if (index != 0)
                            const PopupMenuItem(
                              value: _PhotoAction.makeMain,
                              child: Text(S.makeMainPhoto),
                            ),
                          const PopupMenuItem(
                            value: _PhotoAction.delete,
                            child: Text(S.deletePhoto),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (photos.length < PhotoEditor.maxPhotos)
              OutlinedButton(
                onPressed: busy ? null : () => _add(context, ref),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.all(Spacing.sm),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                // Scales down inside the square cell at large text sizes.
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_a_photo_outlined),
                      SizedBox(height: Spacing.xs),
                      Text(S.addPhoto, textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (busy)
          const Positioned.fill(
            child: ColoredBox(color: Colors.black26, child: LoadingView()),
          ),
      ],
    );
  }
}

enum _PhotoAction { makeMain, delete }
