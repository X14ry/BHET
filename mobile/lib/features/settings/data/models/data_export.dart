import 'dart:convert';

import 'package:flutter/foundation.dart';

/// The user's data from `GET /me/export` (format `bhet-export-v1`), as a
/// file to save or share, plus counts for the summary on screen.
@immutable
class DataExport {
  const DataExport({
    required this.bytes,
    required this.fileName,
    required this.counts,
  });

  /// [data] is the `data` object of the response; [now] names the file.
  factory DataExport.fromJson(Map<String, dynamic> data, DateTime now) {
    int count(String key) => data[key] is List ? (data[key] as List).length : 0;
    final day =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    return DataExport(
      bytes: Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(data)),
      ),
      fileName: 'bhet-export-$day.json',
      counts: {
        'Photos': count('photos'),
        'Interests': count('interests'),
        'Connections': count('connections'),
        'Messages': count('messages'),
        'Meetup plans': count('meetups'),
        'Trusted contacts': count('trustedContacts'),
        'Blocked users': count('blockedUsers'),
        'Reports you filed': count('reportsFiled'),
      },
    );
  }

  final Uint8List bytes;
  final String fileName;

  /// Label -> number of items, in display order.
  final Map<String, int> counts;

  /// "12 KB" style size for the summary.
  String get sizeLabel {
    final kb = bytes.length / 1024;
    return kb < 1 ? '${bytes.length} bytes' : '${kb.toStringAsFixed(0)} KB';
  }
}
