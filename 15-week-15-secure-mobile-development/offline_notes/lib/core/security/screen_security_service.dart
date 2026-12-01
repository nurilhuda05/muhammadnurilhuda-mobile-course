import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_logger.dart';

/// Mengelola perlindungan tangkapan layar (`FLAG_SECURE`) pada Android
/// ketika pengguna membuka layar yang menangani kredensial atau prompt sensitif.
class ScreenSecurityService {
  ScreenSecurityService._();

  static const MethodChannel _channel = MethodChannel(
    'com.example.week5_offline_notes/screen_security',
  );

  static Future<void> setSecureScreen(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('setSecure', {'enabled': enabled});
    } on MissingPluginException {
      // Aman diabaikan pada lingkungan unit/widget test tanpa host Android.
    } catch (e) {
      AppLogger.log(
        'ScreenSecurity notice',
        name: 'ScreenSecurityService',
        error: e,
      );
    }
  }
}
