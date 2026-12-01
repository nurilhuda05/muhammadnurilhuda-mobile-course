import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_notes/core/security/secret_store.dart';

class _FakeFlutterSecureStorage extends FlutterSecureStorage {
  _FakeFlutterSecureStorage();

  final Map<String, String> data = {};
  bool throwOnRead = false;
  bool throwOnWrite = false;
  int deleteAllCalls = 0;

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnWrite) {
      throw PlatformException(code: 'WRITE_ERROR', message: 'Keystore failure');
    }
    if (value == null) {
      data.remove(key);
    } else {
      data[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnRead) {
      throw PlatformException(code: 'READ_ERROR', message: 'Corrupt cipher');
    }
    return data[key];
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    data.remove(key);
  }

  @override
  Future<void> deleteAll({
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    deleteAllCalls++;
    data.clear();
  }
}

void main() {
  group('SecureSecretStore Test (Jobsheet 15)', () {
    test(
      'menyimpan, membaca, dan menghapus key spesifik tanpa menyentuh key lain',
      () async {
        final fakeStorage = _FakeFlutterSecureStorage();
        final store = SecureSecretStore(storage: fakeStorage);

        await store.write('ai_api_key', '  AIzaSyDummyKey0001  ');
        await store.write('other_secret', 'other-value');

        expect(await store.read('ai_api_key'), 'AIzaSyDummyKey0001');
        expect(await store.read('other_secret'), 'other-value');

        await store.delete('ai_api_key');

        expect(await store.read('ai_api_key'), isNull);
        expect(await store.read('other_secret'), 'other-value');
        expect(fakeStorage.deleteAllCalls, 0);
      },
    );

    test('menolak key atau nilai kosong dengan ArgumentError', () async {
      final fakeStorage = _FakeFlutterSecureStorage();
      final store = SecureSecretStore(storage: fakeStorage);

      await expectLater(store.write('  ', 'value'), throwsArgumentError);
      await expectLater(store.write('ai_api_key', '   '), throwsArgumentError);
      expect(fakeStorage.data, isEmpty);
    });

    test(
      'read mengembalikan null secara aman saat storage melempar error',
      () async {
        final fakeStorage = _FakeFlutterSecureStorage()..throwOnRead = true;
        final store = SecureSecretStore(storage: fakeStorage);

        expect(await store.read('ai_api_key'), isNull);
      },
    );
  });
}
