import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the phone's share sheet with text. Replaced in tests.
typedef TextSharer = Future<void> Function(String text, {Rect? origin});

/// Opens the share sheet with a file made from [bytes] (the user picks
/// "Save to Files", Drive, email...). Replaced in tests.
typedef FileSharer = Future<void> Function(
  Uint8List bytes, {
  required String fileName,
  required String mimeType,
  Rect? origin,
});

final textSharerProvider = Provider<TextSharer>(
  (ref) => (text, {origin}) async {
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: 'BHET meetup plan',
        sharePositionOrigin: origin,
      ),
    );
  },
);

final fileSharerProvider = Provider<FileSharer>(
  (ref) => (bytes, {required fileName, required mimeType, origin}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
        fileNameOverrides: [fileName],
        subject: fileName,
        sharePositionOrigin: origin,
      ),
    );
  },
);
