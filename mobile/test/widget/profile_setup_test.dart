import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/discovery/presentation/screens/discover_screen.dart';
import 'package:bhet/features/onboarding/presentation/screens/ready_screen.dart';
import 'package:bhet/features/preferences/presentation/screens/preferences_screen.dart';
import 'package:bhet/features/profile/data/repository/photo_picker.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

Finder field(String label) => find.widgetWithText(TextFormField, label);

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Opens a dropdown and picks [item].
Future<void> choose(WidgetTester tester, String label, String item) async {
  await tapVisible(tester, find.text(label));
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

Future<void> pumpSignedIn(
  WidgetTester tester,
  FakeBackend backend, {
  FakePhotoPicker? picker,
}) async {
  await pumpApp(
    tester,
    api: backend.api,
    store: MemoryKeyValueStore(
      signedInValues(profileComplete: backend.profileComplete),
    ),
    photoPicker: picker,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a new user goes through all four steps, then preferences, '
      "then You're ready, then Discover", (tester) async {
    final backend = FakeBackend();
    final picker = FakePhotoPicker();
    final api = backend.api;
    await pumpSignedIn(tester, backend, picker: picker);

    // Step 1: about you. Nothing is sent until the form is valid.
    expect(find.text(S.stepOf(1, 4)), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(FilledButton, S.next));
    expect(find.text(S.displayNameRequired), findsOneWidget);
    expect(find.text(S.genderRequired), findsOneWidget);
    expect(api.calls('PUT', '/me/profile'), isEmpty);

    await tester.enterText(field(S.displayName), '  Asha  ');
    await choose(tester, S.gender, 'Woman');
    await tapVisible(tester, find.widgetWithText(FilledButton, S.next));
    expect(api.calls('PUT', '/me/profile').single.data, {
      'displayName': 'Asha',
      'gender': 'WOMAN',
      'bio': null,
    });

    // Step 2: Friends or Dating must be chosen.
    expect(find.text(S.stepOf(2, 4)), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(FilledButton, S.next));
    expect(find.text(S.chooseIntention), findsOneWidget);
    await tapVisible(tester, find.text(S.friendsDescription));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.next));
    expect(api.calls('PUT', '/me/profile').last.data, {'intention': 'FRIENDS'});

    // Step 3: 3 to 10 interests.
    expect(find.text(S.stepOf(3, 4)), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(FilterChip, 'Hiking'));
    await tapVisible(tester, find.widgetWithText(FilterChip, 'Tea'));
    expect(find.text(S.interestsSelected(2)), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(FilledButton, S.next));
    expect(find.text(S.interestsRange), findsOneWidget);
    expect(api.calls('PUT', '/me/interests'), isEmpty);
    await tapVisible(tester, find.widgetWithText(FilterChip, 'Chess'));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.next));
    expect(
      (api.calls('PUT', '/me/interests').single.data as Map)['interestIds'],
      unorderedEquals([2, 8, 5]),
    );

    // Step 4: an optional photo, then the area.
    expect(find.text(S.stepOf(4, 4)), findsOneWidget);
    await tapVisible(tester, find.text(S.addPhoto));
    await tester.tap(find.text(S.fromGallery));
    await tester.pumpAndSettle();
    expect(picker.picked, [PhotoSource.gallery]);
    final upload = api.calls('POST', '/me/photos').single;
    final file = (upload.data as FormData).files.single;
    expect(file.key, 'photo');
    expect(file.value.filename, 'photo1.jpg');
    expect(file.value.contentType.toString(), 'image/jpeg');
    expect(
      find.byKey(
        const ValueKey('photo:http://10.0.2.2:4000/uploads/photo1.jpg'),
      ),
      findsOneWidget,
    );

    await tapVisible(tester, find.widgetWithText(FilledButton, S.finish));
    expect(find.text(S.areaRequired), findsOneWidget);
    await choose(tester, S.area, 'Jawalakhel, Lalitpur');
    await tapVisible(tester, find.widgetWithText(FilledButton, S.finish));
    expect(api.calls('PUT', '/me/profile').last.data, {
      'areaId': 1,
      'showArea': true,
    });

    // Complete: the preferences step, "You're ready", then discovery.
    expect(find.byType(PreferencesScreen), findsOneWidget);
    expect(find.text(S.preferencesSetupBody), findsOneWidget);
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, S.continueLabel),
    );
    expect(api.calls('PUT', '/me/preferences').single.data, {
      'intentionFilter': 'FRIENDS', // defaults to the user's own intention
      'ageMin': 18,
      'ageMax': 99,
      'maxDistanceKm': null,
      'showGender': null,
    });
    expect(find.byType(ReadyScreen), findsOneWidget);
    expect(find.text(S.readyTitle), findsOneWidget);
    expect(find.bySemanticsLabel('Profile complete'), findsOneWidget);
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, S.startDiscovering),
    );
    expect(find.byType(DiscoverScreen), findsOneWidget);
    expect(api.calls('GET', '/discovery'), isNotEmpty);
  });

  testWidgets('setup resumes at the first missing step; Back keeps choices', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..displayName = 'Asha'
      ..gender = 'WOMAN'
      ..intention = 'DATING';
    await pumpSignedIn(tester, backend);

    expect(find.text(S.stepOf(3, 4)), findsOneWidget);
    expect(find.text(S.stepInterests), findsOneWidget);

    await tapVisible(tester, find.widgetWithText(TextButton, S.back));
    expect(find.text(S.stepOf(2, 4)), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('^Dating'))),
      isSemantics(isChecked: true, isInMutuallyExclusiveGroup: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('^Friends'))),
      isSemantics(isChecked: false),
    );
  });

  testWidgets('a server validation error is shown next to the field', (
    tester,
  ) async {
    final backend = FakeBackend();
    backend.api.on(
      'PUT',
      '/me/profile',
      (_) => FakeResponse.error(
        422,
        'VALIDATION_ERROR',
        'Some fields are invalid',
        details: [
          {'path': 'displayName', 'message': 'That name is not allowed'},
        ],
      ),
    );
    await pumpSignedIn(tester, backend);
    await tester.enterText(field(S.displayName), 'Asha');
    await choose(tester, S.gender, 'Woman');
    await tapVisible(tester, find.widgetWithText(FilledButton, S.next));

    expect(find.text('That name is not allowed'), findsOneWidget);
    expect(find.text(S.stepOf(1, 4)), findsOneWidget);
  });

  group('photos', () {
    FakeBackend atPhotoStep() => FakeBackend()
      ..displayName = 'Asha'
      ..gender = 'WOMAN'
      ..intention = 'FRIENDS'
      ..interestIds = [1, 2, 3];

    Future<void> addPhoto(WidgetTester tester, {bool camera = false}) async {
      await tapVisible(tester, find.text(S.addPhoto));
      await tester.tap(find.text(camera ? S.fromCamera : S.fromGallery));
      await tester.pumpAndSettle();
    }

    testWidgets('cancelling the picker uploads nothing', (tester) async {
      final backend = atPhotoStep();
      await pumpSignedIn(
        tester,
        backend,
        picker: FakePhotoPicker(cancel: true),
      );
      await addPhoto(tester, camera: true);
      expect(backend.api.calls('POST', '/me/photos'), isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a photo over 5 MB is refused before uploading', (
      tester,
    ) async {
      final backend = atPhotoStep();
      await pumpSignedIn(
        tester,
        backend,
        picker: FakePhotoPicker(size: 5 * 1024 * 1024 + 1),
      );
      await addPhoto(tester);
      expect(backend.api.calls('POST', '/me/photos'), isEmpty);
      expect(find.text('The photo must be 5 MB or smaller'), findsOneWidget);
    });

    testWidgets('make main photo reorders; delete asks first', (tester) async {
      final backend = atPhotoStep();
      await pumpSignedIn(tester, backend);
      await addPhoto(tester);
      await addPhoto(tester);
      expect(backend.photos.map((p) => p['id']), [100, 101]);

      // The second photo becomes the main one.
      await tapVisible(tester, find.byTooltip('Options for photo 2'));
      await tester.tap(find.text(S.makeMainPhoto));
      await tester.pumpAndSettle();
      expect(backend.api.calls('PUT', '/me/photos/order').single.data, {
        'photoIds': [101, 100],
      });
      expect(find.bySemanticsLabel('${S.mainPhoto}, photo 1'), findsOneWidget);

      // Delete: cancel first, then confirm.
      await tapVisible(tester, find.byTooltip('Options for photo 1'));
      expect(find.text(S.makeMainPhoto), findsNothing); // already main
      await tester.tap(find.text(S.deletePhoto));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.cancel));
      await tester.pumpAndSettle();
      expect(backend.api.calls('DELETE', '/me/photos/101'), isEmpty);

      await tapVisible(tester, find.byTooltip('Options for photo 1'));
      await tester.tap(find.text(S.deletePhoto));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(S.deletePhoto),
        ),
      );
      await tester.pumpAndSettle();
      expect(backend.api.calls('DELETE', '/me/photos/101'), hasLength(1));
      expect(backend.photos.map((p) => p['id']), [100]);
      expect(find.byTooltip('Options for photo 2'), findsNothing);
    });

    testWidgets('the add slot disappears at 4 photos', (tester) async {
      final backend = atPhotoStep();
      await pumpSignedIn(tester, backend);
      for (var i = 0; i < 4; i++) {
        await addPhoto(tester);
      }
      expect(backend.photos, hasLength(4));
      expect(find.text(S.addPhoto), findsNothing);
    });
  });

  testWidgets('editing a complete profile saves one step at a time', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true);
    await pumpSignedIn(tester, backend);
    await tapVisible(tester, find.text(S.tabProfile));
    expect(find.text('Asha, 26'), findsOneWidget);

    await tapVisible(tester, find.text(S.editProfileTitle));
    expect(find.text(S.stepOf(1, 4)), findsOneWidget);
    await tester.enterText(field(S.bio), 'Weekend hiker');
    await tapVisible(tester, find.widgetWithText(FilledButton, S.save));
    expect(
      (backend.api.calls('PUT', '/me/profile').single.data as Map)['bio'],
      'Weekend hiker',
    );
    expect(find.text(S.saved), findsOneWidget);
    expect(find.text(S.stepOf(2, 4)), findsOneWidget);
  });
}
