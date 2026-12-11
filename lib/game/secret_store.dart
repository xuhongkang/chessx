import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Every secret the app keeps (platform logins, the Agnes key) in a single
/// keychain item, read once per launch and cached.
///
/// macOS asks for the keychain password per item whenever the app's
/// signature differs from the one that saved it, so one item means at most
/// one prompt, and unchanged values are never rewritten.
class SecretStore {
  SecretStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          FlutterSecureStorage(
            // The data-protection keychain needs a provisioning profile.
            mOptions: Platform.isMacOS
                ? const MacOsOptions(usesDataProtectionKeychain: false)
                : MacOsOptions.defaultOptions,
          );

  static final SecretStore instance = SecretStore();

  static const _itemKey = 'chessx.secrets';

  /// Separate items from older versions, moved into [_itemKey] once.
  static const _legacyKeys = [
    'chessx.lichess.username',
    'chessx.lichess.password',
    'chessx.chesscom.username',
    'chessx.chesscom.password',
    'chessx.agnes.apiKey',
  ];

  final FlutterSecureStorage _storage;
  Map<String, String>? _cache;
  Future<Map<String, String>?>? _loading;

  Future<String?> read(String name) async => (await _all())?[name];

  /// Sets or (with null / empty) removes [name]; no keychain write when the
  /// value is unchanged.
  Future<void> write(String name, String? value) => writeAll({name: value});

  Future<void> writeAll(Map<String, String?> values) async {
    // Writing after a failed read would wipe the secrets we couldn't see.
    final all = await _all();
    if (all == null) throw StateError('Keychain unavailable');
    var changed = false;
    values.forEach((name, value) {
      final next = (value == null || value.isEmpty) ? null : value;
      if (all[name] == next) return;
      changed = true;
      if (next == null) {
        all.remove(name);
      } else {
        all[name] = next;
      }
    });
    if (changed) await _persist(all);
  }

  /// Null when the keychain can't be read (denied, unavailable); the next
  /// call tries again.
  Future<Map<String, String>?> _all() {
    final cached = _cache;
    if (cached != null) return Future.value(cached);
    return _loading ??= _load().then((m) {
      _cache = m;
      _loading = null;
      return m;
    });
  }

  Future<Map<String, String>?> _load() async {
    try {
      final raw = await _storage.read(key: _itemKey);
      if (raw != null) {
        return (jsonDecode(raw) as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, v.toString()),
        );
      }
      return await _migrate();
    } catch (e) {
      debugPrint('SecretStore.load failed: $e');
      return null;
    }
  }

  Future<Map<String, String>> _migrate() async {
    final found = <String, String>{};
    for (final key in _legacyKeys) {
      final v = await _storage.read(key: key);
      if (v != null && v.isNotEmpty) {
        found[key.substring('chessx.'.length)] = v;
      }
    }
    if (found.isEmpty) return found;
    await _persist(found);
    for (final key in _legacyKeys) {
      await _storage.delete(key: key);
    }
    return found;
  }

  Future<void> _persist(Map<String, String> all) async {
    try {
      if (all.isEmpty) {
        await _storage.delete(key: _itemKey);
      } else {
        await _storage.write(key: _itemKey, value: jsonEncode(all));
      }
    } catch (e) {
      debugPrint('SecretStore.save failed: $e');
      rethrow;
    }
  }
}
