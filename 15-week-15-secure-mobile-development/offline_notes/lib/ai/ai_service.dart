import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../core/security/app_logger.dart';
import '../core/security/secret_store.dart';

class AiService {
  AiService({
    SecretStore? secretStore,
    this._httpClient,
    this._requestTimeout = const Duration(seconds: 15),
  }) : _secretStore = secretStore ?? SecureSecretStore();

  static const String _apiKeyStorageKey = 'ai_api_key';

  final SecretStore _secretStore;
  final http.Client? _httpClient;
  final Duration _requestTimeout;

  // Daftar URL model kandidat (mengatasi 404 jika model lama di-deprecate di endpoint v1beta)
  static const List<String> _candidateModelUrls = [
    'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent',
    'https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash-latest:generateContent',
    'https://generativelanguage.googleapis.com/v1/models/gemini-1.5-flash:generateContent',
    'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent',
  ];

  // System prompt sesuai materi Prompt Design (Bagian 2.3)
  static const String systemPrompt =
      'Kamu asisten kampus dan pencatatan yang ramah, jawab dalam Bahasa Indonesia '
      'dengan ringkas dan jelas (maksimal 3 kalimat). Jangan pernah meminta atau '
      'menampilkan data sensitif seperti NIK, nomor telepon, atau alamat rumah.';

  Future<String> ask(String question) async {
    final normalizedQuestion = question.trim();
    if (normalizedQuestion.isEmpty) {
      throw Exception('Pertanyaan tidak boleh kosong.');
    }

    final apiKey = (await getApiKey())?.trim();
    if (apiKey == null || apiKey.isEmpty) {
      throw Exception('API key tidak tersedia. Silakan atur di pengaturan.');
    }

    final requestBody = jsonEncode({
      'contents': [
        {
          'parts': [
            {
              'text':
                  '$systemPrompt\n\nPertanyaan pengguna: $normalizedQuestion',
            },
          ],
        },
      ],
    });

    final client = _httpClient ?? http.Client();
    final shouldCloseClient = _httpClient == null;
    String lastErrorMessage = 'Layanan AI tidak tersedia saat ini.';

    try {
      for (final apiUrl in _candidateModelUrls) {
        final uri = Uri.parse(apiUrl);
        if (uri.scheme != 'https') {
          throw Exception(
            'Koneksi tidak aman ditolak: wajib menggunakan HTTPS.',
          );
        }

        final response = await client
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': apiKey,
              },
              body: requestBody,
            )
            .timeout(_requestTimeout);

        if (response.statusCode == 200) {
          return _parseSuccessResponse(response.body);
        }

        if (response.statusCode == 401 || response.statusCode == 403) {
          throw Exception(
            'Autentikasi API gagal (HTTP ${response.statusCode}). Periksa kembali API key Anda.',
          );
        }

        if (response.statusCode == 429) {
          throw Exception(
            'Batas permintaan AI tercapai (HTTP 429). Coba lagi beberapa saat.',
          );
        }

        final errorMessage = _buildSanitizedHttpError(response);
        lastErrorMessage = errorMessage;

        if (response.statusCode != 404) {
          throw Exception(errorMessage);
        }
      }
    } on TimeoutException {
      throw Exception(
        'Koneksi ke layanan AI habis waktu (timeout). Periksa jaringan Anda.',
      );
    } on SocketException catch (e) {
      AppLogger.log('AI network socket error', name: 'AiService', error: e);
      throw Exception(
        'Gagal terhubung ke layanan AI. Periksa koneksi internet Anda.',
      );
    } on http.ClientException catch (e) {
      AppLogger.log('AI HTTP client error', name: 'AiService', error: e);
      throw Exception(
        'Gagal terhubung ke layanan AI. Periksa koneksi internet Anda.',
      );
    } finally {
      if (shouldCloseClient) {
        client.close();
      }
    }

    throw Exception(lastErrorMessage);
  }

  String _parseSuccessResponse(String responseBody) {
    try {
      final data = jsonDecode(responseBody);
      final candidates = data['candidates'] as List?;
      if (candidates != null && candidates.isNotEmpty) {
        final content = candidates[0]['content'];
        final parts = content?['parts'] as List?;
        if (parts != null && parts.isNotEmpty) {
          return parts[0]['text'] as String? ??
              'Tidak ada respons teks dari AI.';
        }
      }
      return 'AI tidak memberikan jawaban.';
    } catch (e) {
      AppLogger.log('AI response parse error', name: 'AiService', error: e);
      throw Exception('Format respons layanan AI tidak valid.');
    }
  }

  String _buildSanitizedHttpError(http.Response response) {
    try {
      final errorData = jsonDecode(response.body);
      final apiMessage = errorData['error']?['message'];
      if (apiMessage is String && apiMessage.trim().isNotEmpty) {
        return AppLogger.sanitizeErrorMessage(
          'HTTP ${response.statusCode}: ${apiMessage.trim()}',
          fallback:
              'Layanan AI mengembalikan status HTTP ${response.statusCode}.',
        );
      }
    } catch (_) {
      // Abaikan body non-JSON agar payload mentah tidak bocor ke UI.
    }
    return 'Layanan AI mengembalikan status HTTP ${response.statusCode}.';
  }

  Future<void> saveApiKey(String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      throw Exception('API key tidak boleh kosong.');
    }
    try {
      await _secretStore.write(_apiKeyStorageKey, trimmed);
    } catch (e) {
      AppLogger.log('Gagal menulis API key', name: 'AiService', error: e);
      throw Exception('Gagal menyimpan API key secara aman.');
    }
  }

  Future<String?> getApiKey() async {
    return _secretStore.read(_apiKeyStorageKey);
  }

  Future<bool> hasApiKey() async {
    final key = await getApiKey();
    return key != null && key.trim().isNotEmpty;
  }

  Future<void> deleteApiKey() async {
    try {
      await _secretStore.delete(_apiKeyStorageKey);
    } catch (e) {
      AppLogger.log('Gagal menghapus API key', name: 'AiService', error: e);
      throw Exception('Gagal menghapus API key.');
    }
  }
}
