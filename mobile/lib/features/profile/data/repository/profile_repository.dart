import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/models/intention.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/profile_models.dart';

/// A photo chosen on the device, ready to upload.
class PickedPhoto {
  const PickedPhoto({required this.bytes, required this.filename});

  final Uint8List bytes;
  final String filename;

  /// The server checks the real content; this only picks a type it accepts.
  DioMediaType get mediaType {
    final name = filename.toLowerCase();
    if (name.endsWith('.png')) return DioMediaType('image', 'png');
    if (name.endsWith('.webp')) return DioMediaType('image', 'webp');
    return DioMediaType('image', 'jpeg');
  }
}

/// `/me` profile, interests and photos (docs/API.md → Me).
class ProfileRepository {
  ProfileRepository(this._dio);

  final Dio _dio;

  MyProfile _me(Response<dynamic> response) => MyProfile.fromJson(
    (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>,
  );

  Future<MyProfile> fetchMe() =>
      apiCall(() async => _me(await _dio.get<dynamic>('/me')));

  /// Partial update: only the given fields change.
  Future<MyProfile> updateProfile({
    String? displayName,
    String? gender,
    String? bio,
    bool clearBio = false,
    Intention? intention,
    int? areaId,
    bool? showArea,
  }) {
    final body = <String, dynamic>{
      'displayName': ?displayName,
      'gender': ?gender,
      if (clearBio) 'bio': null else 'bio': ?bio,
      'intention': ?intention?.apiValue,
      'areaId': ?areaId,
      'showArea': ?showArea,
    };
    return apiCall(
      () async => _me(await _dio.put<dynamic>('/me/profile', data: body)),
    );
  }

  Future<MyProfile> setInterests(List<int> interestIds) {
    return apiCall(
      () async => _me(
        await _dio.put<dynamic>(
          '/me/interests',
          data: {'interestIds': interestIds},
        ),
      ),
    );
  }

  Future<Photo> uploadPhoto(PickedPhoto photo) {
    return apiCall(() async {
      final form = FormData.fromMap({
        'photo': MultipartFile.fromBytes(
          photo.bytes,
          filename: photo.filename,
          contentType: photo.mediaType,
        ),
      });
      final response = await _dio.post<dynamic>(
        '/me/photos',
        data: form,
        // Uploads over a phone connection can be slow.
        options: Options(sendTimeout: const Duration(minutes: 2)),
      );
      return Photo.fromJson(
        (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>,
      );
    });
  }

  Future<void> deletePhoto(int photoId) =>
      apiCall(() => _dio.delete<dynamic>('/me/photos/$photoId'));

  Future<void> reorderPhotos(List<int> photoIds) => apiCall(
    () => _dio.put<dynamic>('/me/photos/order', data: {'photoIds': photoIds}),
  );
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(dioProvider)),
);
