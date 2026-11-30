import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/intention.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/submit_notifier.dart';
import '../../auth/providers/auth_controller.dart';
import '../data/models/profile_models.dart';
import '../data/repository/photo_picker.dart';
import '../data/repository/profile_repository.dart';

/// The signed-in user's profile (`GET /me`). Every change goes through the
/// server, whose answer replaces this state.
class MeController extends AsyncNotifier<MyProfile> {
  @override
  Future<MyProfile> build() async {
    ref.watch(sessionUserIdProvider); // reload for a different account
    final me = await ref.read(profileRepositoryProvider).fetchMe();
    _syncSession(me);
    return me;
  }

  void replace(MyProfile me) {
    state = AsyncData(me);
    _syncSession(me);
  }

  /// Riverpod keeps the current profile in the loading state while this runs.
  Future<void> reload() async {
    state = const AsyncLoading<MyProfile>();
    state = await AsyncValue.guard(
      () => ref.read(profileRepositoryProvider).fetchMe(),
    );
    final me = state.value;
    if (me != null) _syncSession(me);
  }

  void _syncSession(MyProfile me) {
    ref
        .read(authControllerProvider.notifier)
        .setProfileComplete(me.profileComplete);
  }
}

final meControllerProvider = AsyncNotifierProvider<MeController, MyProfile>(
  MeController.new,
);

/// Saves one setup / edit step. The result is the updated profile.
class ProfileSaver extends SubmitNotifier<MyProfile> {
  ProfileRepository get _repo => ref.read(profileRepositoryProvider);

  Future<MyProfile?> _save(Future<MyProfile> Function() call) => run(() async {
    final me = await call();
    ref.read(meControllerProvider.notifier).replace(me);
    return me;
  });

  Future<MyProfile?> saveBasics({
    required String displayName,
    required String gender,
    required String bio,
  }) {
    final trimmed = bio.trim();
    return _save(
      () => _repo.updateProfile(
        displayName: displayName,
        gender: gender,
        bio: trimmed.isEmpty ? null : trimmed,
        clearBio: trimmed.isEmpty,
      ),
    );
  }

  Future<MyProfile?> saveIntention(Intention intention) =>
      _save(() => _repo.updateProfile(intention: intention));

  Future<MyProfile?> saveInterests(List<int> interestIds) =>
      _save(() => _repo.setInterests(interestIds));

  Future<MyProfile?> saveArea({required int areaId, required bool showArea}) =>
      _save(() => _repo.updateProfile(areaId: areaId, showArea: showArea));

  /// Privacy setting: whether others see the neighbourhood or only the city.
  Future<MyProfile?> saveShowArea(bool showArea) =>
      _save(() => _repo.updateProfile(showArea: showArea));
}

final profileSaverProvider =
    NotifierProvider.autoDispose<ProfileSaver, AsyncValue<MyProfile?>>(
      ProfileSaver.new,
    );

/// Add, remove and reorder photos (max 4, optional for a complete profile).
class PhotoEditor extends SubmitNotifier<bool> {
  static const maxPhotos = 4;
  static const maxBytes = 5 * 1024 * 1024;

  ProfileRepository get _repo => ref.read(profileRepositoryProvider);

  Future<void> _refreshMe() async {
    final me = await _repo.fetchMe();
    ref.read(meControllerProvider.notifier).replace(me);
  }

  /// Returns false when the user cancelled the picker.
  Future<bool?> add(PhotoSource source) => run(() async {
    final picked = await ref.read(photoPickerProvider).pick(source);
    if (picked == null) return false;
    if (picked.bytes.length > maxBytes) {
      throw const ApiException(
        kind: ApiErrorKind.client,
        code: 'FILE_TOO_LARGE',
        message: 'The photo must be 5 MB or smaller',
      );
    }
    await _repo.uploadPhoto(picked);
    await _refreshMe();
    return true;
  });

  Future<bool?> remove(int photoId) => run(() async {
    await _repo.deletePhoto(photoId);
    await _refreshMe();
    return true;
  });

  /// Moves [photoId] to position 1 (the photo others see first).
  Future<bool?> makeMain(int photoId, List<Photo> photos) => run(() async {
    final order = [
      photoId,
      for (final photo in photos)
        if (photo.id != photoId) photo.id,
    ];
    await _repo.reorderPhotos(order);
    await _refreshMe();
    return true;
  });
}

final photoEditorProvider =
    NotifierProvider.autoDispose<PhotoEditor, AsyncValue<bool?>>(
      PhotoEditor.new,
    );
