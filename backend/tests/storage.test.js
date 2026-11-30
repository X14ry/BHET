'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const { LocalDiskStorage } = require('../src/services/storage/localDisk');
const { FirebaseStorageAdapter } = require('../src/services/storage/firebaseStorage');
const { newPhotoKey, publicUrl } = require('../src/services/storage');
const { env } = require('../src/config/env');
const { detectImageType } = require('../src/utils/image');
const images = require('./helpers/images');

describe('LocalDiskStorage', () => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'bhet-storage-'));
  const storage = new LocalDiskStorage({ directory });

  afterAll(() => fs.rmSync(directory, { recursive: true, force: true }));

  it('saves under the key and returns a relative URL', async () => {
    const key = newPhotoKey();
    const saved = await storage.save({ key, buffer: Buffer.from('x') });
    expect(saved).toEqual({ key, url: `/uploads/${key}` });
    expect(fs.readFileSync(path.join(directory, key), 'utf8')).toBe('x');
    await storage.remove(key);
    expect(fs.existsSync(path.join(directory, key))).toBe(false);
    await expect(storage.remove(key)).resolves.toBeUndefined(); // already gone is fine
  });

  it.each([
    '../escape.jpg',
    '..\\escape.jpg',
    'abc.jpg',
    `${'a'.repeat(32)}.png`,
    `${'a'.repeat(32)}.jpg/..`,
  ])('refuses unsafe key %s', async (key) => {
    await expect(storage.save({ key, buffer: Buffer.from('x') })).rejects.toThrow(
      'Unsafe storage key',
    );
    await expect(storage.remove(key)).rejects.toThrow('Unsafe storage key');
  });

  it('never overwrites an existing file', async () => {
    const key = newPhotoKey();
    await storage.save({ key, buffer: Buffer.from('first') });
    await expect(storage.save({ key, buffer: Buffer.from('second') })).rejects.toMatchObject({
      code: 'EEXIST',
    });
  });
});

describe('FirebaseStorageAdapter (with a fake bucket)', () => {
  function fakeBucket() {
    const calls = [];
    return {
      calls,
      name: 'bhet-demo.appspot.com',
      file: (name) => ({
        save: async (buffer, options) =>
          calls.push({ op: 'save', name, size: buffer.length, options }),
        delete: async (options) => calls.push({ op: 'delete', name, options }),
      }),
    };
  }

  it('uploads under photos/ with a download token and returns the Firebase URL', async () => {
    const bucket = fakeBucket();
    const adapter = new FirebaseStorageAdapter({ bucket });
    const saved = await adapter.save({
      key: 'abc.jpg',
      buffer: Buffer.from('img'),
      contentType: 'image/jpeg',
    });

    const [call] = bucket.calls;
    expect(call).toMatchObject({ op: 'save', name: 'photos/abc.jpg', size: 3 });
    expect(call.options).toMatchObject({ resumable: false, contentType: 'image/jpeg' });
    const token = call.options.metadata.metadata.firebaseStorageDownloadTokens;
    expect(token).toMatch(/^[0-9a-f-]{36}$/);
    expect(saved).toEqual({
      key: 'photos/abc.jpg',
      url: `https://firebasestorage.googleapis.com/v0/b/bhet-demo.appspot.com/o/photos%2Fabc.jpg?alt=media&token=${token}`,
    });
  });

  it('deletes idempotently and only inside photos/', async () => {
    const bucket = fakeBucket();
    const adapter = new FirebaseStorageAdapter({ bucket });
    await adapter.remove('photos/abc.jpg');
    expect(bucket.calls[0]).toEqual({
      op: 'delete',
      name: 'photos/abc.jpg',
      options: { ignoreNotFound: true },
    });
    await expect(adapter.remove('secrets/key.json')).rejects.toThrow('Unexpected storage key');
  });
});

describe('storage helpers', () => {
  it('makes random 128-bit keys', () => {
    const keys = new Set(Array.from({ length: 100 }, newPhotoKey));
    expect(keys.size).toBe(100);
    for (const key of keys) expect(key).toMatch(/^[a-f0-9]{32}\.jpg$/);
  });

  it('turns relative URLs into absolute ones and leaves absolute URLs alone', () => {
    expect(publicUrl('/uploads/a.jpg')).toBe(`${env.PUBLIC_BASE_URL}/uploads/a.jpg`);
    expect(publicUrl('https://cdn.example/a.jpg')).toBe('https://cdn.example/a.jpg');
  });
});

describe('detectImageType', () => {
  it('recognises JPEG, PNG and WebP by magic bytes only', async () => {
    expect(detectImageType(await images.jpeg(10, 10))).toBe('jpeg');
    expect(detectImageType(await images.pngWithAlpha(10, 10))).toBe('png');
    expect(detectImageType(await images.webp(10, 10))).toBe('webp');
    expect(detectImageType(await images.gif())).toBeNull();
    expect(detectImageType(Buffer.from('GIF89a'))).toBeNull();
    expect(detectImageType(Buffer.alloc(0))).toBeNull();
    expect(detectImageType(Buffer.from('RIFF0000WAVE'))).toBeNull();
  });
});
