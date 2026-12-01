import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

import 'security/app_logger.dart';

class TelemetryService {
  TelemetryService._();
  static final TelemetryService instance = TelemetryService._();

  /// Mencatat event analitik non-sensitif ke Firebase Analytics
  /// Sesuai Jobsheet 14 & 15: Tidak mencatat isi form, email, token, atau data pribadi
  Future<void> logBetaFeedback({String screenName = 'home'}) async {
    try {
      await FirebaseAnalytics.instance.logEvent(
        name: 'beta_feedback_sent',
        parameters: {'screen_name': screenName},
      );
      AppLogger.log(
        'Telemetry: Event "beta_feedback_sent" berhasil dicatat untuk screen: $screenName',
        name: 'TelemetryService',
      );
    } catch (e) {
      AppLogger.log(
        'Telemetry Notice: Gagal mencatat event ke Firebase Analytics',
        name: 'TelemetryService',
        error: e,
      );
    }
  }

  /// Mengirim error non-fatal buatan untuk menguji pelaporan Firebase Crashlytics
  Future<void> recordNonFatalTestError({
    String source = 'beta_test_menu',
  }) async {
    try {
      final testError = StateError(
        'Uji Telemetry Non-Fatal: Verifikasi koneksi Crashlytics dari $source',
      );
      await FirebaseCrashlytics.instance.recordError(
        testError,
        StackTrace.current,
        reason: 'Pengujian Telemetry Non-Fatal Terkontrol (Jobsheet 14)',
        fatal: false,
      );
      AppLogger.log(
        'Telemetry: Error non-fatal berhasil dikirim ke Crashlytics dari $source',
        name: 'TelemetryService',
      );
    } catch (e) {
      AppLogger.log(
        'Telemetry Notice: Gagal mengirim error non-fatal ke Crashlytics',
        name: 'TelemetryService',
        error: e,
      );
    }
  }

  /// Memicu crash terkontrol untuk verifikasi error fatal Crashlytics pada perangkat uji
  void triggerFatalTestCrash() {
    try {
      AppLogger.log(
        'Telemetry: Memicu uji crash fatal Crashlytics...',
        name: 'TelemetryService',
      );
      FirebaseCrashlytics.instance.crash();
    } catch (e) {
      AppLogger.log(
        'Telemetry Notice: Crashlytics crash trigger notice',
        name: 'TelemetryService',
        error: e,
      );
      // Fallback untuk memicu unhandled exception yang ditangkap oleh PlatformDispatcher
      throw StateError(
        'Simulasi Fatal Crash Terkontrol untuk Pengujian Beta (Jobsheet 14)',
      );
    }
  }
}
