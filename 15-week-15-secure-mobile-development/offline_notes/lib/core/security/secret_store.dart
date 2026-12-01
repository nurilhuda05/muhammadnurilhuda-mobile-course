import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraksi penyimpanan kredensial aman agar mudah diuji dan diisolasi
/// dari implementasi platform `FlutterSecureStorage`.
abstract interface class SecretStore {
  Future<void> write(String key, String value);
  Future<String?> read(String key);
  Future<void> delete(String key);
}

/// Implementasi [SecretStore] berbasis Keystore (Android) dan Keychain (iOS).
class SecureSecretStore implements SecretStore {
  SecureSecretStore({FlutterSecureStorage? storage})
    : _storage = storage ?? _defaultStorage;

  static const FlutterSecureStorage _defaultStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  final FlutterSecureStorage _storage;

  @override
  Future<void> write(String key, String value) async {
    final normalizedKey = key.trim();
    final normalizedValue = value.trim();
    if (normalizedKey.isEmpty) {
      throw ArgumentError('Key penyimpanan tidak boleh kosong.');
    }
    if (normalizedValue.isEmpty) {
      throw ArgumentError('Nilai kredensial tidak boleh kosong.');
    }
    await _storage.write(key: normalizedKey, value: normalizedValue);
  }

  @override
  Future<String?> read(String key) async {
    final normalizedKey = key.trim();
    if (normalizedKey.isEmpty) return null;
    try {
      return await _storage.read(key: normalizedKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> delete(String key) async {
    final normalizedKey = key.trim();
    if (normalizedKey.isEmpty) return;
    await _storage.delete(key: normalizedKey);
  }
}
