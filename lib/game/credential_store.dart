import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:chessx/automation/adapters/platform_adapter.dart';

class StoredCredentials {
  const StoredCredentials({required this.username, required this.password});
  final String username;
  final String password;
}

class CredentialStore {
  CredentialStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          FlutterSecureStorage(
            // Avoid "required entitlement isn't present" on macOS sandbox
            // without Keychain Sharing / provisioning profile.
            mOptions: Platform.isMacOS
                ? const MacOsOptions(usesDataProtectionKeychain: false)
                : MacOsOptions.defaultOptions,
          );

  final FlutterSecureStorage _storage;

  String _userKey(ChessPlatform p) => 'chessx.${p.id}.username';
  String _passKey(ChessPlatform p) => 'chessx.${p.id}.password';

  Future<void> save(ChessPlatform platform, StoredCredentials creds) async {
    try {
      await _storage.write(key: _userKey(platform), value: creds.username);
      await _storage.write(key: _passKey(platform), value: creds.password);
    } catch (e) {
      debugPrint('CredentialStore.save failed: $e');
      rethrow;
    }
  }

  Future<StoredCredentials?> load(ChessPlatform platform) async {
    try {
      final user = await _storage.read(key: _userKey(platform));
      final pass = await _storage.read(key: _passKey(platform));
      if (user == null || pass == null || user.isEmpty || pass.isEmpty) {
        return null;
      }
      return StoredCredentials(username: user, password: pass);
    } catch (e) {
      debugPrint('CredentialStore.load failed: $e');
      return null;
    }
  }

  Future<void> clear(ChessPlatform platform) async {
    try {
      await _storage.delete(key: _userKey(platform));
      await _storage.delete(key: _passKey(platform));
    } catch (e) {
      debugPrint('CredentialStore.clear failed: $e');
    }
  }
}
