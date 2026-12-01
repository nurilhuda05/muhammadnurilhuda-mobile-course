import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Utilitas logging aman dan redaksi data sensitif.
///
/// Log debug hanya dicetak saat [kDebugMode] aktif dan seluruh pola kredensial
/// seperti API key atau token Bearer disamarkan sebelum dicatat atau ditampilkan.
class AppLogger {
  AppLogger._();

  static final RegExp _googleApiKeyPattern = RegExp(r'AIza[0-9A-Za-z\-_]{10,}');
  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );
  static final RegExp _querySecretPattern = RegExp(
    r'([?&](?:key|api_key|apikey|token|access_token|refresh_token|secret)=)[^&\s]+',
    caseSensitive: false,
  );
  static final RegExp _headerSecretPattern = RegExp(
    r'((?:x-goog-api-key|authorization)\s*[:=]\s*)[^\s,;]+',
    caseSensitive: false,
  );

  /// Menyamarkan kredensial dan token yang mungkin muncul pada string pesan/log.
  static String redactSensitive(String input) {
    var sanitized = input;
    sanitized = sanitized.replaceAll(
      _googleApiKeyPattern,
      '[REDACTED_API_KEY]',
    );
    sanitized = sanitized.replaceAll(_bearerPattern, 'Bearer [REDACTED_TOKEN]');
    sanitized = sanitized.replaceAllMapped(
      _querySecretPattern,
      (match) => '${match.group(1)}[REDACTED]',
    );
    sanitized = sanitized.replaceAllMapped(
      _headerSecretPattern,
      (match) => '${match.group(1)}[REDACTED]',
    );
    return sanitized;
  }

  /// Menghasilkan pesan error yang aman untuk UI tanpa membocorkan kredensial
  /// atau dump payload/stack yang terlalu panjang.
  static String sanitizeErrorMessage(
    Object error, {
    String fallback = 'Terjadi kesalahan saat memproses permintaan.',
  }) {
    var message = error.toString().trim();
    if (message.startsWith('Exception: ')) {
      message = message.substring('Exception: '.length).trim();
    }
    message = redactSensitive(message);
    if (message.isEmpty) return fallback;

    final lower = message.toLowerCase();
    if (lower.contains('<html') ||
        lower.contains('<!doctype') ||
        message.length > 220) {
      return fallback;
    }
    return message;
  }

  /// Mencatat log debug hanya pada mode debug dengan isi yang sudah disamarkan.
  static void log(
    String message, {
    String name = 'app.security',
    Object? error,
  }) {
    if (!kDebugMode) return;
    final fullMessage = error == null
        ? message
        : '$message: ${sanitizeErrorMessage(error)}';
    developer.log(redactSensitive(fullMessage), name: name);
  }
}
