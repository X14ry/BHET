'use strict';

/** Test images generated at runtime, so no binary fixtures live in the repo. */
const zlib = require('zlib');
const sharp = require('sharp');

const solid = (width, height, background = { r: 200, g: 60, b: 40 }) =>
  sharp({ create: { width, height, channels: 3, background } });

/** JPEG with EXIF tags, including a GPS position (IFD3 is the GPS IFD in libvips). */
function jpegWithExif(width = 2000, height = 1500) {
  return solid(width, height)
    .jpeg()
    .withExif({
      IFD0: { Artist: 'Test Camera Owner', Copyright: 'secret-copyright' },
      IFD3: { GPSLatitudeRef: 'N', GPSLatitude: '27/1 42/1 0/1' },
    })
    .toBuffer();
}

const jpeg = (width = 800, height = 600) => solid(width, height).jpeg().toBuffer();

/** PNG with a transparent area. */
function pngWithAlpha(width = 600, height = 600) {
  return sharp({
    create: { width, height, channels: 4, background: { r: 0, g: 0, b: 255, alpha: 0.2 } },
  })
    .png()
    .toBuffer();
}

const webp = (width = 500, height = 900) => solid(width, height).webp().toBuffer();

const gif = () => solid(50, 50).gif().toBuffer();

/** Starts with JPEG magic bytes but is not a decodable image. */
const corruptJpeg = () =>
  Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(2048, 0x41)]);

// ---- PNG that claims to be 30000 x 30000 (a "decompression bomb") ----

const CRC_TABLE = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k += 1) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});

function crc32(buffer) {
  let crc = 0xffffffff;
  for (const byte of buffer) crc = CRC_TABLE[(crc ^ byte) & 0xff] ^ (crc >>> 8);
  return (crc ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'latin1'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([length, body, crc]);
}

function hugeDimensionPng(size = 30000) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0);
  ihdr.writeUInt32BE(size, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 2; // colour type: RGB
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(Buffer.alloc(64))),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

module.exports = { jpegWithExif, jpeg, pngWithAlpha, webp, gif, corruptJpeg, hugeDimensionPng };
