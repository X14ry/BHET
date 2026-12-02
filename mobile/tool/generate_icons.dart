// Draws the BHET mark (two interlocking rings, white on the brand pink)
// into the source images for the app icon and the native splash screen:
//
//   cd mobile
//   dart run tool/generate_icons.dart          # writes assets/branding/*.png
//   dart run flutter_launcher_icons            # Android + iOS app icons
//   dart run flutter_native_splash:create      # Android + iOS launch screens
//
// The settings for the last two commands are in pubspec.yaml. Same ring
// geometry as lib/core/widgets/bhet_logo.dart, on the 108-unit adaptive-icon
// grid (the middle 72 units are always visible).
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// BhetColors.pink and BhetColors.pinkDeep (the splash gradient).
const _pink = [0xE8, 0x38, 0x80];
const _pinkDeep = [0xC2, 0x18, 0x5B];
const _white = [0xFF, 0xFF, 0xFF];

const _leftCenter = (45.0, 54.0);
const _rightCenter = (63.0, 54.0);
const _radius = 15.0;
const _halfStroke = 3.0;

bool _inRing(double u, double v, (double, double) center) {
  final d = math.sqrt(math.pow(u - center.$1, 2) + math.pow(v - center.$2, 2));
  return (d - _radius).abs() <= _halfStroke;
}

/// One colour with straight (not premultiplied) alpha, channels 0-255.
typedef _Rgba = (List<int> rgb, double alpha);

/// "Source over" compositing of [top] onto [bottom].
_Rgba _over(_Rgba top, _Rgba bottom) {
  final (topRgb, ta) = top;
  final (bottomRgb, ba) = bottom;
  final a = ta + ba * (1 - ta);
  if (a == 0) return (const [0, 0, 0], 0);
  return (
    [
      for (var c = 0; c < 3; c++)
        ((topRgb[c] * ta + bottomRgb[c] * ba * (1 - ta)) / a).round(),
    ],
    a,
  );
}

enum _Background { none, gradient }

/// The mark at (u, v) in grid units. Where the rings cross, the left ring
/// is on top in the upper half and the right ring in the lower half (the
/// interlock). The right ring is [rightAlpha] white, so the crossing reads
/// even in one colour.
_Rgba _mark(double u, double v, _Rgba under, {required double rightAlpha}) {
  final left = _inRing(u, v, _leftCenter);
  final right = _inRing(u, v, _rightCenter);
  if (left && (v < 54 || !right)) return _over((_white, 1), under);
  if (right) return _over((_white, rightAlpha), under);
  return under;
}

/// Renders a [size] x [size] PNG. [scale] > 1 enlarges the mark (a full
/// bitmap icon has no adaptive-icon mask, so the mark can be bigger).
Uint8List _render(
  int size, {
  required _Background background,
  double scale = 1,
  double rightAlpha = 0.75,
}) {
  const samples = 4;
  final pixels = Uint8List(size * size * 4);
  for (var py = 0; py < size; py++) {
    for (var px = 0; px < size; px++) {
      // Premultiplied sums over the sub-samples (anti-aliasing).
      var r = 0.0, g = 0.0, b = 0.0, a = 0.0;
      for (var sy = 0; sy < samples; sy++) {
        for (var sx = 0; sx < samples; sx++) {
          final x = (px + (sx + 0.5) / samples) / size;
          final y = (py + (sy + 0.5) / samples) / size;
          final _Rgba under = switch (background) {
            _Background.none => (const [0, 0, 0], 0),
            // Top-left to bottom-right, as BhetColors.brandGradient.
            _Background.gradient => (
              [
                for (var c = 0; c < 3; c++)
                  (_pink[c] + (_pinkDeep[c] - _pink[c]) * (x + y) / 2).round(),
              ],
              1,
            ),
          };
          final u = 54 + (x - 0.5) * 108 / scale;
          final v = 54 + (y - 0.5) * 108 / scale;
          final (rgb, alpha) = _mark(u, v, under, rightAlpha: rightAlpha);
          r += rgb[0] * alpha;
          g += rgb[1] * alpha;
          b += rgb[2] * alpha;
          a += alpha;
        }
      }
      final i = (py * size + px) * 4;
      if (a > 0) {
        pixels[i] = (r / a).round();
        pixels[i + 1] = (g / a).round();
        pixels[i + 2] = (b / a).round();
      }
      pixels[i + 3] = (a / (samples * samples) * 255).round();
    }
  }
  return _png(size, pixels, alpha: background == _Background.none);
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

/// [alpha] false writes an opaque RGB image (iOS icons may not have alpha).
Uint8List _png(int size, Uint8List rgba, {required bool alpha}) {
  final raw = BytesBuilder();
  for (var y = 0; y < size; y++) {
    raw.addByte(0); // filter: none
    for (var x = 0; x < size; x++) {
      final i = (y * size + x) * 4;
      raw.add(rgba.sublist(i, i + (alpha ? 4 : 3)));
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
  const dir = 'assets/branding';

  // Full icon (iOS, and Android 7 and older): white mark on the pink
  // gradient, opaque, a little larger because nothing masks it.
  _write(
    '$dir/app_icon.png',
    _render(1024, background: _Background.gradient, scale: 1.3),
  );

  // Android 8+ adaptive icon: the mark alone on the 108-unit grid (the
  // background is the pink colour set in pubspec.yaml).
  _write(
    '$dir/app_icon_foreground.png',
    _render(1024, background: _Background.none),
  );

  // Android 13+ themed icon: one colour; the system tints it.
  _write(
    '$dir/app_icon_monochrome.png',
    _render(1024, background: _Background.none, rightAlpha: 1),
  );

  // Launch screen before Android 12 and on iOS: drawn at 4x, so 640 px is
  // 160 dp, the size the old hand-written launch screen used.
  _write('$dir/splash.png', _render(640, background: _Background.none));

  // Android 12+ splash icon: 1152 px with the mark inside the middle
  // 768 px circle (the mark spans 576 px).
  _write(
    '$dir/splash_android12.png',
    _render(1152, background: _Background.none),
  );
}
