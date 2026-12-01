import 'package:flutter_test/flutter_test.dart';
import 'package:offline_notes/core/security/app_logger.dart';

void main() {
  group('AppLogger Redaction & Error Sanitization (Jobsheet 15)', () {
    test('menyamarkan pola Google/Gemini API key', () {
      const raw = 'Error calling endpoint with AIzaSyDummySecretKey1234567890';
      final redacted = AppLogger.redactSensitive(raw);

      expect(redacted, isNot(contains('AIzaSyDummySecretKey1234567890')));
      expect(redacted, contains('[REDACTED_API_KEY]'));
    });

    test('menyamarkan Bearer token dan query parameter sensitif', () {
      const raw =
          'GET https://api.example.com/v1?key=secret123&token=abc Header: Bearer eyJhbGciOiJIUzI1NiJ9.payload.sig';
      final redacted = AppLogger.redactSensitive(raw);

      expect(redacted, isNot(contains('secret123')));
      expect(redacted, isNot(contains('=abc')));
      expect(redacted, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
      expect(redacted, contains('?key=[REDACTED]'));
      expect(redacted, contains('&token=[REDACTED]'));
      expect(redacted, contains('Bearer [REDACTED_TOKEN]'));
    });

    test('menyamarkan header x-goog-api-key dan authorization', () {
      const raw = 'Headers: x-goog-api-key: my-key-123, authorization=xyz';
      final redacted = AppLogger.redactSensitive(raw);

      expect(redacted, isNot(contains('my-key-123')));
      expect(redacted, isNot(contains('xyz')));
      expect(redacted, contains('x-goog-api-key: [REDACTED]'));
      expect(redacted, contains('authorization=[REDACTED]'));
    });

    test(
      'sanitizeErrorMessage menghapus prefix Exception dan menyamarkan key',
      () {
        final err = Exception('Gagal memanggil key AIzaSySecretValue99999');
        final sanitized = AppLogger.sanitizeErrorMessage(err);

        expect(sanitized, isNot(startsWith('Exception: ')));
        expect(sanitized, isNot(contains('AIzaSySecretValue99999')));
        expect(sanitized, contains('[REDACTED_API_KEY]'));
      },
    );

    test('sanitizeErrorMessage mengganti dump HTML atau payload panjang dengan fallback', () {
      const htmlError = '<html><body><h1>502 Bad Gateway</h1></body></html>';
      final longError = 'A' * 250;

      expect(
        AppLogger.sanitizeErrorMessage(htmlError, fallback: 'Fallback aman'),
        'Fallback aman',
      );
      expect(
        AppLogger.sanitizeErrorMessage(longError, fallback: 'Fallback aman'),
        'Fallback aman',
      );
    });
  });
}
