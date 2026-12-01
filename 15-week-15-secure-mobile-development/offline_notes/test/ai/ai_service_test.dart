import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offline_notes/ai/ai_service.dart';
import 'package:offline_notes/core/security/secret_store.dart';

class _FakeSecretStore implements SecretStore {
  final Map<String, String> values = {};
  bool failWrite = false;

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrite) {
      throw Exception('Simulated write failure');
    }
    values[key] = value;
  }
}

void main() {
  group('AiService Security & Behavior Test (Jobsheet 15)', () {
    const dummyKey = 'AIzaSyDummyTestKey123456';

    test(
      'menyimpan, mengecek, membaca, dan menghapus API key dengan aman',
      () async {
        final store = _FakeSecretStore();
        final service = AiService(secretStore: store);

        expect(await service.hasApiKey(), isFalse);

        await service.saveApiKey('  $dummyKey  ');
        expect(await service.hasApiKey(), isTrue);
        expect(await service.getApiKey(), dummyKey);

        await service.deleteApiKey();
        expect(await service.hasApiKey(), isFalse);
        expect(await service.getApiKey(), isNull);
      },
    );

    test('saveApiKey menolak nilai kosong dan tidak menghapus entri lain saat gagal write', () async {
      final store = _FakeSecretStore()..values['other_key'] = 'keep-me';
      final service = AiService(secretStore: store);

      await expectLater(service.saveApiKey('   '), throwsException);

      store.failWrite = true;
      await expectLater(service.saveApiKey(dummyKey), throwsException);
      expect(store.values['other_key'], 'keep-me');
    });

    test(
      'ask mengirim API key melalui header x-goog-api-key dan bukan query URL',
      () async {
        final store = _FakeSecretStore()..values['ai_api_key'] = dummyKey;
        late Uri capturedUri;
        late Map<String, String> capturedHeaders;

        final mockClient = MockClient((request) async {
          capturedUri = request.url;
          capturedHeaders = request.headers;
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': 'Halo, ini jawaban aman.'},
                    ],
                  },
                },
              ],
            }),
            200,
          );
        });

        final service = AiService(secretStore: store, httpClient: mockClient);
        final answer = await service.ask('Ringkas catatan saya');

        expect(answer, 'Halo, ini jawaban aman.');
        expect(capturedUri.scheme, 'https');
        expect(capturedUri.queryParameters.containsKey('key'), isFalse);
        expect(capturedUri.toString(), isNot(contains(dummyKey)));
        expect(capturedHeaders['x-goog-api-key'], dummyKey);
      },
    );

    test(
      'ask menolak pertanyaan kosong dan kondisi API key belum diatur',
      () async {
        final store = _FakeSecretStore();
        final service = AiService(secretStore: store);

        await expectLater(service.ask('   '), throwsException);
        await expectLater(
          service.ask('Halo'),
          throwsA(
            predicate<Object>(
              (e) => e.toString().contains('API key tidak tersedia'),
            ),
          ),
        );
      },
    );

    test('ask menangani HTTP 401 dan 403 tanpa membocorkan API key atau body mentah', () async {
      final store = _FakeSecretStore()..values['ai_api_key'] = dummyKey;
      final client401 = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': {'message': 'Invalid key $dummyKey'},
          }),
          401,
        ),
      );

      final service401 = AiService(secretStore: store, httpClient: client401);
      await expectLater(
        service401.ask('Tes'),
        throwsA(
          predicate<Object>(
            (e) =>
                e.toString().contains('Autentikasi API gagal (HTTP 401)') &&
                !e.toString().contains(dummyKey),
          ),
        ),
      );

      final client403 = MockClient(
        (_) async => http.Response('Forbidden', 403),
      );
      final service403 = AiService(secretStore: store, httpClient: client403);
      await expectLater(
        service403.ask('Tes'),
        throwsA(
          predicate<Object>(
            (e) => e.toString().contains('Autentikasi API gagal (HTTP 403)'),
          ),
        ),
      );
    });

    test('ask menangani HTTP 429 dan fallback model pada HTTP 404', () async {
      final store = _FakeSecretStore()..values['ai_api_key'] = dummyKey;

      var attempts = 0;
      final fallbackClient = MockClient((_) async {
        attempts++;
        if (attempts == 1) {
          return http.Response('{"error":{"message":"Not found"}}', 404);
        }
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Berhasil dari model kedua'},
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final fallbackService = AiService(
        secretStore: store,
        httpClient: fallbackClient,
      );
      expect(await fallbackService.ask('Tes'), 'Berhasil dari model kedua');
      expect(attempts, 2);

      final client429 = MockClient((_) async => http.Response('Too many', 429));
      final rateLimitService = AiService(
        secretStore: store,
        httpClient: client429,
      );
      await expectLater(
        rateLimitService.ask('Tes'),
        throwsA(predicate<Object>((e) => e.toString().contains('HTTP 429'))),
      );
    });

    test('ask menyamarkan error API key pada status non-200 dan menangani error jaringan/timeout', () async {
      final store = _FakeSecretStore()..values['ai_api_key'] = dummyKey;

      final errorLeakClient = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': {'message': 'Bad request for key $dummyKey'},
          }),
          400,
        ),
      );
      final errorService = AiService(
        secretStore: store,
        httpClient: errorLeakClient,
      );
      await expectLater(
        errorService.ask('Tes'),
        throwsA(
          predicate<Object>(
            (e) =>
                e.toString().contains('[REDACTED_API_KEY]') &&
                !e.toString().contains(dummyKey),
          ),
        ),
      );

      final socketClient = MockClient(
        (_) async => throw const SocketException('No route to host'),
      );
      final socketService = AiService(
        secretStore: store,
        httpClient: socketClient,
      );
      await expectLater(
        socketService.ask('Tes'),
        throwsA(
          predicate<Object>(
            (e) => e.toString().contains('Gagal terhubung ke layanan AI'),
          ),
        ),
      );

      final timeoutClient = MockClient(
        (_) async => throw TimeoutException('Request timed out'),
      );
      final timeoutService = AiService(
        secretStore: store,
        httpClient: timeoutClient,
      );
      await expectLater(
        timeoutService.ask('Tes'),
        throwsA(predicate<Object>((e) => e.toString().contains('habis waktu'))),
      );
    });
  });
}
