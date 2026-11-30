import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'key_value_store.dart';

/// Session secrets and the cached account, kept in the encrypted store.
/// Values are cached in memory after the first read, because the auth
/// interceptor needs the access token on every request.
class TokenStorage {
  TokenStorage(this._store);

  static const _accessKey = 'auth.access_token';
  static const _refreshKey = 'auth.refresh_token';
  static const _userKey = 'auth.user';

  final KeyValueStore _store;
  final Map<String, String?> _cache = {};

  Future<String?> _read(String key) async {
    if (_cache.containsKey(key)) return _cache[key];
    final value = await _store.read(key);
    _cache[key] = value;
    return value;
  }

  Future<void> _write(String key, String value) async {
    _cache[key] = value;
    await _store.write(key, value);
  }

  Future<String?> readAccessToken() => _read(_accessKey);
  Future<String?> readRefreshToken() => _read(_refreshKey);

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _write(_accessKey, accessToken);
    await _write(_refreshKey, refreshToken);
  }

  /// The signed-in account as JSON, so the app can start offline.
  Future<Map<String, dynamic>?> readUser() async {
    final raw = await _read(_userKey);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } on FormatException {
      return null;
    }
  }

  Future<void> saveUser(Map<String, dynamic> json) =>
      _write(_userKey, jsonEncode(json));

  Future<void> clear() async {
    for (final key in [_accessKey, _refreshKey, _userKey]) {
      _cache[key] = null;
      await _store.delete(key);
    }
  }
}

final tokenStorageProvider = Provider<TokenStorage>(
  (ref) => TokenStorage(ref.watch(keyValueStoreProvider)),
);
