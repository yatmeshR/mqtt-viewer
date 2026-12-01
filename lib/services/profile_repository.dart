import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/connection_profile.dart';

/// Thrown when the OS keychain/keystore refuses to store or read a password.
class PasswordStorageException implements Exception {
  const PasswordStorageException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Persists saved connections.
abstract interface class ProfileRepository {
  Future<List<ConnectionProfile>> loadAll();

  /// Saves (inserts or replaces) [profile]. A null/empty [password] removes
  /// any stored one.
  ///
  /// The profile itself is always saved; if only the password could not be
  /// stored, a [PasswordStorageException] is thrown *after* the profile was
  /// written.
  Future<void> save(ConnectionProfile profile, {String? password});

  Future<void> delete(String id);

  /// The saved password, or null if none (or it cannot be read).
  Future<String?> readPassword(String id);
}

/// Profiles (host, port, username, ...) live in `shared_preferences`; the
/// password lives only in `flutter_secure_storage` (Keychain, Keystore,
/// Credential Manager, ...), keyed by profile id.
class SecureProfileRepository implements ProfileRepository {
  SecureProfileRepository({
    SharedPreferencesAsync? preferences,
    FlutterSecureStorage? secureStorage,
  }) : _prefs = preferences ?? SharedPreferencesAsync(),
       _secure = secureStorage ?? _defaultSecureStorage();

  static const _profilesKey = 'connection_profiles_v1';

  final SharedPreferencesAsync _prefs;
  final FlutterSecureStorage _secure;

  static FlutterSecureStorage _defaultSecureStorage() {
    return const FlutterSecureStorage(
      // The data-protection keychain on macOS needs a provisioning profile
      // (keychain-access-groups entitlement); the classic keychain does not.
      mOptions: MacOsOptions(usesDataProtectionKeychain: false),
    );
  }

  static String _passwordKey(String id) => 'mqtt_password_$id';

  @override
  Future<List<ConnectionProfile>> loadAll() async {
    final raw = await _prefs.getString(_profilesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<Object?>;
      return [
        for (final item in list)
          ConnectionProfile.fromJson((item as Map).cast<String, Object?>()),
      ];
    } on Object catch (e) {
      debugPrint('Ignoring unreadable saved connections: ${e.runtimeType}');
      return const [];
    }
  }

  Future<void> _writeAll(List<ConnectionProfile> profiles) => _prefs.setString(
    _profilesKey,
    jsonEncode([for (final p in profiles) p.toJson()]),
  );

  @override
  Future<void> save(ConnectionProfile profile, {String? password}) async {
    final all = [...await loadAll()];
    final index = all.indexWhere((p) => p.id == profile.id);
    if (index >= 0) {
      all[index] = profile;
    } else {
      all.add(profile);
    }
    await _writeAll(all);

    try {
      if (password == null || password.isEmpty) {
        await _secure.delete(key: _passwordKey(profile.id));
      } else {
        await _secure.write(key: _passwordKey(profile.id), value: password);
      }
    } on Object catch (e) {
      // Do not include `e` verbatim: keep the message generic.
      debugPrint('Secure storage write failed: ${e.runtimeType}');
      throw const PasswordStorageException(
        'The connection was saved, but this device\'s secure storage '
        'refused to keep the password.',
      );
    }
  }

  @override
  Future<void> delete(String id) async {
    final all = [...await loadAll()]..removeWhere((p) => p.id == id);
    await _writeAll(all);
    try {
      await _secure.delete(key: _passwordKey(id));
    } on Object catch (e) {
      debugPrint('Secure storage delete failed: ${e.runtimeType}');
    }
  }

  @override
  Future<String?> readPassword(String id) async {
    try {
      return await _secure.read(key: _passwordKey(id));
    } on Object catch (e) {
      debugPrint('Secure storage read failed: ${e.runtimeType}');
      return null;
    }
  }
}
