// Draws the BHET mark (two interlocking rings: teal for Friends, pink for
// Dating, on indigo) and writes the bitmap app icons and launch images.
//
//   cd mobile
//   dart run tool/generate_icons.dart
//
// Android 8+ uses the vector adaptive icon instead
// (res/mipmap-anydpi-v26/ic_launcher.xml); these PNGs are for Android 7
// and for iOS. Same geometry as lib/core/widgets/bhet_logo.dart.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const _indigo = [0x3F, 0x51, 0xB5];
const _friends = [0x80, 0xCB, 0xC4];
const _dating = [0xF8, 0xBB, 0xD0];

/// Rings in the adaptive-icon grid (108 x 108 units).
const _leftCenter = (45.0, 54.0);
const _rightCenter = (63.0, 54.0);
const _radius = 15.0;
const _halfStroke = 3.0;

enum _Background { none, roundedSquare, square }

bool _inRing(double u, double v, (double, double) center) {
  final d = math.sqrt(math.pow(u - center.$1, 2) + math.pow(v - center.$2, 2));
  return (d - _radius).abs() <= _halfStroke;
}

/// RGBA of one sample at (u, v) in grid units, or null when empty.
List<int>? _ringColor(double u, double v) {
  final left = _inRing(u, v, _leftCenter);
  final right = _inRing(u, v, _rightCenter);
  // Interlock: the left ring is on top in the upper half.
  if (left && right) return v < 54 ? _friends : _dating;
  if (left) return _friends;
  if (right) return _dating;
  return null;
}

bool _inRoundedSquare(double x, double y, double radius) {
  final cx = x.clamp(radius, 1 - radius);
  final cy = y.clamp(radius, 1 - radius);
  return math.pow(x - cx, 2) + math.pow(y - cy, 2) <= radius * radius;
}

/// [scale] > 1 enlarges the rings (the adaptive grid shows only the middle
/// 72 units; a full bitmap icon can show them bigger).
Uint8List _render(
  int size, {
  required _Background background,
  required double scale,
  bool alpha = true,
}) {
  const samples = 4;
  final pixels = Uint8List(size * size * 4);
  for (var py = 0; py < size; py++) {
    for (var px = 0; px < size; px++) {
      var r = 0.0, g = 0.0, b = 0.0, a = 0.0;
      for (var sy = 0; sy < samples; sy++) {
        for (var sx = 0; sx < samples; sx++) {
          final x = (px + (sx + 0.5) / samples) / size;
          final y = (py + (sy + 0.5) / samples) / size;
          final u = 54 + (x - 0.5) * 108 / scale;
          final v = 54 + (y - 0.5) * 108 / scale;
          final inBackground = switch (background) {
            _Background.none => false,
            _Background.square => true,
            _Background.roundedSquare => _inRoundedSquare(x, y, 0.2),
          };
          final color = _ringColor(u, v) ?? (inBackground ? _indigo : null);
          if (color == null) continue;
          r += color[0];
          g += color[1];
          b += color[2];
          a += 1;
        }
      }
      final i = (py * size + px) * 4;
      if (a > 0) {
        // Colours are averaged over covered samples; coverage is alpha.
        pixels[i] = (r / a).round();
        pixels[i + 1] = (g / a).round();
        pixels[i + 2] = (b / a).round();
      }
      pixels[i + 3] = (a / (samples * samples) * 255).round();
    }
  }
  return _png(size, pixels, alpha: alpha);
}

// --- Minimal PNG encoder (8-bit RGBA or RGB, no interlace) ---------------------

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final byte in bytes) {
    c = _crcTable[(c ^ byte) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

List<int> _uint32(int value) => [
  (value >> 24) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 8) & 0xFF,
  value & 0xFF,
];

List<int> _chunk(String type, List<int> data) {
  final typed = [...type.codeUnits, ...data];
  return [..._uint32(data.length), ...typed, ..._uint32(_crc(typed))];
}

Uint8List _png(int size, Uint8List rgba, {required bool alpha}) {
  final raw = BytesBuilder();
  for (var y = 0; y < size; y++) {
    raw.addByte(0); // filter: none
    for (var x = 0; x < size; x++) {
      final i = (y * size + x) * 4;
      if (alpha) {
        raw.add(rgba.sublist(i, i + 4));
      } else {
        // Opaque icons (iOS): blend onto indigo where not fully covered.
        final a = rgba[i + 3] / 255;
        for (var c = 0; c < 3; c++) {
          raw.addByte((rgba[i + c] * a + _indigo[c] * (1 - a)).round());
        }
      }
    }
  }
  final header = [
    ..._uint32(size),
    ..._uint32(size),
    8, // bit depth
    alpha ? 6 : 2, // colour type: RGBA or RGB
    0, 0, 0, // compression, filter, interlace
  ];
  return Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // signature
    ..._chunk('IHDR', header),
    ..._chunk('IDAT', ZLibCodec(level: 9).encode(raw.takeBytes())),
    ..._chunk('IEND', const []),
  ]);
}

void _write(String path, Uint8List bytes) {
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  stdout.writeln('wrote $path (${bytes.length} bytes)');
}

void main() {
  if (!File('pubspec.yaml').existsSync()) {
    stderr.writeln(
      'Run from the mobile/ folder: dart run tool/generate_icons.dart',
    );
    exitCode = 64;
    return;
  }

  // Android 7 launcher icons (Android 8+ use the vector adaptive icon).
  const android = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };
  for (final MapEntry(key: density, value: size) in android.entries) {
    _write(
      'android/app/src/main/res/mipmap-$density/ic_launcher.png',
      _render(size, background: _Background.roundedSquare, scale: 1.3),
    );
  }

  // iOS app icons: opaque squares (iOS rounds the corners itself), one per
  // file listed in AppIcon.appiconset.
  final iconSet = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
  final iconName = RegExp(r'^Icon-App-([\d.]+)x[\d.]+@(\d)x\.png$');
  for (final file in iconSet.listSync().whereType<File>()) {
    final name = file.uri.pathSegments.last;
    final match = iconName.firstMatch(name);
    if (match == null) continue;
    final size = (double.parse(match[1]!) * int.parse(match[2]!)).round();
    _write(
      file.path,
      _render(size, background: _Background.square, scale: 1.3, alpha: false),
    );
  }

  // iOS launch screen logo (transparent, on the indigo storyboard).
  const launch = {
    'LaunchImage.png': 120,
    'LaunchImage@2x.png': 240,
    'LaunchImage@3x.png': 360,
  };
  for (final MapEntry(key: name, value: size) in launch.entries) {
    _write(
      'ios/Runner/Assets.xcassets/LaunchImage.imageset/$name',
      _render(size, background: _Background.none, scale: 1.8),
    );
  }
}
