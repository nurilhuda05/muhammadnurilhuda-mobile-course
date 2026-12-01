# Security Review — Offline Notes (Jobsheet 15)

Dokumen ini berisi hasil *security review* statis dan pengujian keamanan pada aplikasi Flutter **Offline Notes** (`15-week-15-secure-mobile-development/offline_notes`), mencakup temuan sebelum perbaikan, lokasi kode/konfigurasi, langkah reproduksi, dampak, tingkat keparahan (*severity*), mitigasi yang diterapkan, hasil pengujian sebelum dan sesudah perbaikan, serta status akhir setiap temuan.

---

## 1. Ringkasan Eksekutif

- **Baseline Sebelum Perbaikan:** `36/36` unit & widget test lulus, `flutter analyze --fatal-infos` (`0 issues`), tetapi belum memiliki pengujian keamanan kredensial/API/redaksi log, mengirimkan Gemini API key di URL query string, mengizinkan `allowBackup` & cleartext traffic di Android manifest, tidak mengaktifkan R8/ProGuard & `--obfuscate`, serta belum tercakup dalam workflow CI.
- **Perbaikan Nyata yang Diterapkan:**
  1. **SEC-001 (Tinggi):** Pemindahan Gemini API key dari URL query string ke header `x-goog-api-key`, penambahan timeout 15 detik, dan penegakan skema HTTPS pada `AiService`.
  2. **SEC-002 (Tinggi):** Penguatan manajemen kredensial dengan abstraksi `SecretStore` (`SecureSecretStore` + `AndroidOptions(encryptedSharedPreferences: true)` + `IOSOptions(accessibility: KeychainAccessibility.unlocked_this_device)`), penghapusan `deleteAll()` fallback yang destruktif, serta penambahan `deleteApiKey()` dan validasi input kosong.
  3. **SEC-003 (Sedang):** Pembuatan `AppLogger` berbatas `kDebugMode` dengan fungsi redaksi pola sensitif (`AIza...`, `Bearer ...`, query/header secret) dan sanitasi pesan error di `AiService`, `Main`, `TelemetryService`, repositories, `ChatScreen`, `NotesPage`, dan `AnnouncementsPage`.
  4. **SEC-004 (Sedang):** Hardening UI input & layar sensitif: penonaktifan *prefill* plaintext API key pada `ApiKeyDialog`, `autocorrect: false`, `enableSuggestions: false`, tombol `Hapus` key, serta aktivasi Android `WindowManager.LayoutParams.FLAG_SECURE` via `ScreenSecurityService` ketika `ChatScreen` dibuka.
  5. **SEC-005 (Sedang):** Hardening konfigurasi Android & build rilis: `android:allowBackup="false"`, `android:usesCleartextTraffic="false"`, `network_security_config.xml`, R8 (`isMinifyEnabled = true`, `isShrinkResources = true`, `proguard-rules.pro`), serta Flutter `--obfuscate --split-debug-info=build/symbols`.
  6. **SEC-006 (Sedang):** Pembaruan `.gitignore` untuk secrets/keystore/symbols dan penambahan matrix `week15-secure-mobile-development` beserta *security hygiene check* pada `.github/workflows/flutter-ci.yml`.
  7. **SEC-007 & SEC-008 (Rendah / Governance):** Evaluasi *certificate pinning* domain pihak ketiga Google, *debug signing* lab, serta audit rantai pasok dependensi (`flutter pub outdated` & `aapt2` merged permissions) yang dicatat dan dikelola melalui `docs/risk-register.md`.

---

## 2. Daftar Temuan Keamanan

### `SEC-001` — Gemini API Key Dikirim melalui URL Query String & Tanpa Timeout
- **Kategori OWASP Mobile (2024):** M1 (Improper Credential Usage), M5 (Insecure Communication)
- **Lokasi Sebelum Perbaikan:** `offline_notes/lib/ai/ai_service.dart` (pemanggilan `http.post(Uri.parse('$apiUrl?key=$apiKey'), ...)` tanpa `.timeout()`).
- **Bukti & Langkah Reproduksi:**
  1. Inspeksi statis pada `lib/ai/ai_service.dart` sebelum perbaikan memperlihatkan parameter `?key=$apiKey` ditempelkan langsung pada URI request POST.
  2. Jika request gagal, tercatat pada log proxy jaringan, atau memicu error URI, kunci API berisiko ikut terekam dalam string URL.
- **Dampak:** Kebocoran Gemini API key ke server/proxy access log atau error diagnostics, serta potensi *hanging connection* tanpa batas waktu.
- **Severity:** **Tinggi**
- **Mitigasi yang Diterapkan:**
  - Memindahkan API key ke HTTP header `'x-goog-api-key': apiKey` pada `lib/ai/ai_service.dart`.
  - Menambahkan validasi eksplisit `uri.scheme == 'https'` dan `.timeout(_requestTimeout)` (default 15 detik).
  - Menangani HTTP `401`/`403`, `429`, `404` fallback, `TimeoutException`, `SocketException`, dan `http.ClientException` dengan pesan error tersanitasi.
- **Hasil Pengujian Sebelum & Sesudah:**
  - *Sebelum:* Tidak ada unit test untuk `AiService.ask()`.
  - *Sesudah:* Diuji pada `test/ai/ai_service_test.dart` menggunakan `MockClient`; terverifikasi `request.url.queryParameters.containsKey('key') == false`, `request.url` tidak mengandung API key, header `x-goog-api-key` terisi benar, serta seluruh skenario 401/403/404/429/timeout/network error lulus.
- **Status:** **Diperbaiki** (*Fixed*)

---

### `SEC-002` — Manajemen Secure Storage Berisiko (`deleteAll()` & Tanpa Opsi Platform Eksplisit)
- **Kategori OWASP Mobile (2024):** M1 (Improper Credential Usage), M9 (Insecure Data Storage)
- **Lokasi Sebelum Perbaikan:** `offline_notes/lib/ai/ai_service.dart` (`const FlutterSecureStorage()`, blok `catch` di `saveApiKey` memanggil `await _storage.deleteAll()`).
- **Bukti & Langkah Reproduksi:**
  1. `FlutterSecureStorage` diinisialisasi default tanpa `AndroidOptions(encryptedSharedPreferences: true)` dan `IOSOptions`.
  2. Apabila `write` gagal (misal error keystore), blok `catch` menjalankan `_storage.deleteAll()` yang berpotensi menghapus seluruh entri lain pada secure storage.
  3. Tidak tersedia metode untuk menghapus API key (`deleteApiKey`) atau menolak penyimpanan string kosong.
- **Dampak:** Potensi hilangnya seluruh kredensial lain bila kelak ada lebih dari satu rahasia di storage, serta ketiadaan mekanisme pencabutan kunci lokal oleh pengguna.
- **Severity:** **Tinggi**
- **Mitigasi yang Diterapkan:**
  - Membuat abstraksi `SecretStore` dan implementasi `SecureSecretStore` pada `lib/core/security/secret_store.dart` dengan `AndroidOptions(encryptedSharedPreferences: true)` dan `IOSOptions(accessibility: KeychainAccessibility.unlocked_this_device)`.
  - Menghapus `deleteAll()`, menolak key kosong/whitespace, dan menambahkan `deleteApiKey()` serta `hasApiKey()` di `AiService`.
- **Hasil Pengujian Sebelum & Sesudah:**
  - *Sebelum:* Belum ada pengujian penyimpanan/penghapusan API key pada `AiService` atau `SecretStore`.
  - *Sesudah:* Diuji pada `test/core/security/secret_store_test.dart` dan `test/ai/ai_service_test.dart`: penyimpanan, pembacaan, penghapusan terisolasi, penolakan nilai kosong, dan kegagalan write tidak menghapus key lain (`deleteAllCalls == 0`).
- **Status:** **Diperbaiki** (*Fixed*)

---

### `SEC-003` — Logging Tanpa Guard Release & Kebocoran Detail Exception Mentah ke UI
- **Kategori OWASP Mobile (2024):** M6 (Inadequate Privacy Controls), M8 (Security Misconfiguration)
- **Lokasi Sebelum Perbaikan:** `lib/main.dart` (`debugPrint`), `lib/core/telemetry_service.dart` (`developer.log`), `lib/ai/ai_service.dart` (`HTTP ${response.statusCode}: ${response.body}`), `lib/features/chat_screen.dart` (`Detail: $e`), `lib/features/notes/data/repositories/note_repository_impl.dart`, `lib/features/announcements/data/repositories/announcement_repository_impl.dart`, `lib/features/notes/presentation/pages/notes_page.dart`, `lib/features/announcements/presentation/pages/announcements_page.dart`.
- **Bukti & Langkah Reproduksi:**
  1. `debugPrint` di `main.dart` dan `developer.log` di `telemetry_service.dart` tidak dibatasi oleh `kDebugMode`.
  2. Jika respons non-200 bukan JSON valid atau exception memuat string token (`AIza...` / `Bearer ...`), pesan mentah diteruskan ke `AlertDialog` di `ChatScreen`.
  3. Error internal SQLite (`$e`) diteruskan langsung ke `LocalFailure` dan UI.
- **Dampak:** Paparan informasi internal database/HTTP atau kredensial pada pesan error UI dan log runtime.
- **Severity:** **Sedang**
- **Mitigasi yang Diterapkan:**
  - Membuat `AppLogger` (`lib/core/security/app_logger.dart`) dengan guard `if (!kDebugMode) return;`, `redactSensitive()`, dan `sanitizeErrorMessage()`.
  - Mengganti seluruh `debugPrint`/`developer.log` serta pesan error mentah pada `AiService`, repositories, dan halaman UI agar melalui `AppLogger`.
- **Hasil Pengujian Sebelum & Sesudah:**
  - *Sebelum:* Tidak ada test sanitasi log atau redaksi error.
  - *Sesudah:* Diuji pada `test/core/security/app_logger_test.dart` (5 test) dan widget test `test/features/chat_screen_test.dart` (verifikasi `AIzaSyLeakAttempt12345` tersamarkan menjadi `[REDACTED_API_KEY]` pada `AlertDialog`).
- **Status:** **Diperbaiki** (*Fixed*)

---

### `SEC-004` — Dialog API Key Mengisi Plaintext Key & Layar Chat Tanpa `FLAG_SECURE`
- **Kategori OWASP Mobile (2024):** M6 (Inadequate Privacy Controls), M9 (Insecure Data Storage)
- **Lokasi Sebelum Perbaikan:** `offline_notes/lib/features/chat_screen.dart` (`ApiKeyDialog` menerima `initialKey` plaintext dan mengisi `TextEditingController(text: widget.initialKey)`), `android/app/src/main/kotlin/com/example/week5_offline_notes/MainActivity.kt`.
- **Bukti & Langkah Reproduksi:**
  1. Saat dialog dibuka ulang setelah key disimpan, `TextField` diisi nilai key lama, dan keyboard IME tidak dinonaktifkan saran/koreksinya (`autocorrect`, `enableSuggestions`).
  2. Tidak ada tombol untuk menghapus key yang tersimpan.
  3. Layar `ChatScreen` tidak mengaktifkan `FLAG_SECURE` di Android sehingga rentan tertangkap pada *recents app switcher snapshot* atau tangkapan layar.
- **Dampak:** Risiko pengintaian panjang/isi kredensial dan tangkapan layar percakapan/pengaturan sensitif.
- **Severity:** **Sedang**
- **Mitigasi yang Diterapkan:**
  - Mengubah `ApiKeyDialog` menjadi menerima `bool hasExistingKey` tanpa mengisi nilai plaintext ke `TextEditingController`, menonaktifkan `autocorrect: false` dan `enableSuggestions: false`, serta menambahkan tombol `Hapus`.
  - Menambahkan `ScreenSecurityService` (`lib/core/security/screen_security_service.dart`) dan handler `MethodChannel` di `MainActivity.kt` untuk mengaktifkan/menonaktifkan `WindowManager.LayoutParams.FLAG_SECURE` saat masuk/keluar `ChatScreen`.
- **Hasil Pengujian Sebelum & Sesudah:**
  - *Sebelum:* Widget test hanya menguji simpan key.
  - *Sesudah:* Widget test di `test/features/chat_screen_test.dart` memverifikasi `TextField` tetap kosong (`isEmpty`) saat key sudah ada, `obscureText == true`, dan tombol `Hapus` membersihkan key hingga `getApiKey() == null`. *Catatan:* `FLAG_SECURE` diverifikasi secara statis pada kode Kotlin/Dart serta kompilasi APK rilis; uji visual di emulator `Pixel_7` terkendala status ADB `unauthorized` pada sesi non-interaktif.
- **Status:** **Diperbaiki** (*Fixed*)

---

### `SEC-005` — Konfigurasi Android & Build Release Tanpa Hardening (`allowBackup`, Cleartext, R8, `--obfuscate`)
- **Kategori OWASP Mobile (2024):** M5 (Insecure Communication), M7 (Insufficient Binary Protections), M8 (Security Misconfiguration)
- **Lokasi Sebelum Perbaikan:** `android/app/src/main/AndroidManifest.xml`, `android/app/build.gradle.kts`, dan `.github/workflows/flutter-ci.yml`.
- **Bukti & Langkah Reproduksi:**
  1. `AndroidManifest.xml` belum menetapkan `android:allowBackup="false"`, `android:usesCleartextTraffic="false"`, maupun `networkSecurityConfig`.
  2. `build.gradle.kts` (`release`) belum mengaktifkan `isMinifyEnabled` dan `isShrinkResources`.
  3. Build rilis belum memakai `--obfuscate --split-debug-info=build/symbols`.
- **Dampak:** Database `clean_notes.db` berisiko diekstrak melalui mekanisme backup Android, binary APK lebih besar dan simbol kelas Dart/Java mudah didekompilasi.
- **Severity:** **Sedang**
- **Mitigasi yang Diterapkan:**
  - Menambahkan `android/app/src/main/res/xml/network_security_config.xml` (`cleartextTrafficPermitted="false"` dan hanya mempercayai `system` CA).
  - Menetapkan `android:allowBackup="false"`, `android:usesCleartextTraffic="false"`, dan `android:networkSecurityConfig="@xml/network_security_config"` di `AndroidManifest.xml`.
  - Mengaktifkan `isMinifyEnabled = true`, `isShrinkResources = true`, dan menambahkan `android/app/proguard-rules.pro` (termasuk aturan Play Core agar R8 sukses).
  - Menambahkan `--obfuscate --split-debug-info=build/symbols` pada build APK/AAB dan CI Week 15.
- **Hasil Pengujian Sebelum & Sesudah:**
  - *Sebelum:* Ukuran `app-release.apk` (Week 14) `53.98 MB` (`53,982,450` bytes) dan `app-release.aab` `53.92 MB` (`53,920,717` bytes) tanpa R8/obfuscation.
  - *Sesudah:* Build `flutter build apk --release --obfuscate --split-debug-info=build/symbols --android-skip-build-dependency-validation` dan `flutter build appbundle ...` sukses dengan ukuran menyusut menjadi `48.8 MB`, menghasilkan simbol di `build/symbols/` (`app.android-arm.symbols`, `arm64`, `x64`), serta `aapt2 dump xmltree` memverifikasi `allowBackup=false`, `usesCleartextTraffic=false`, dan `networkSecurityConfig` terpasang pada manifest APK hasil kompilasi.
- **Status:** **Diperbaiki** (*Fixed*)

---

### `SEC-006` — Cakupan `.gitignore` & Pipeline CI Keamanan
- **Kategori OWASP Mobile (2024):** M1 (Improper Credential Usage), M2 (Inadequate Supply Chain Security), M8 (Security Misconfiguration)
- **Lokasi Sebelum Perbaikan:** `offline_notes/.gitignore` dan `.github/workflows/flutter-ci.yml`.
- **Bukti & Langkah Reproduksi:**
  1. `.gitignore` belum secara eksplisit mencantumkan `.env`, `.env.*`, `*.jks`, `*.keystore`, `key.properties`, dan `/build/symbols/`.
  2. `.github/workflows/flutter-ci.yml` hanya menguji `week13` dan `week14`, belum mencakup `week15-secure-mobile-development`.
- **Dampak:** Risiko file rahasia lokal atau debug symbols ikut ter-commit, serta perubahan Week 15 tidak tervalidasi otomatis oleh pipeline CI.
- **Severity:** **Sedang**
- **Mitigasi yang Diterapkan:**
  - Menambahkan pola `.env`, `.env.*`, `*.jks`, `*.keystore`, `key.properties`, dan `/build/symbols/` ke `offline_notes/.gitignore`.
  - Menambahkan matrix `week15-secure-mobile-development` dan step `Run security hygiene checks` (pengecekan file secret ter-track Git dan URL cleartext `http://` di `lib/`) ke `.github/workflows/flutter-ci.yml`.
- **Hasil Pengujian Sebelum & Sesudah:**
  - *Sebelum:* Tidak ada job CI untuk Week 15.
  - *Sesudah:* Pipeline GitHub Actions menjalankan seluruh langkah verifikasi Week 15 (`format`, `analyze --fatal-infos`, `security hygiene checks`, `flutter test --coverage`, `build apk`, `build appbundle`).
- **Status:** **Diperbaiki** (*Fixed*)

---

### `SEC-007` — Audit Dependensi Supply Chain & Merged Permissions (`flutter pub outdated` & `aapt2`)
- **Kategori OWASP Mobile (2024):** M2 (Inadequate Supply Chain Security), M8 (Security Misconfiguration)
- **Lokasi Terkait:** `offline_notes/pubspec.yaml`, `offline_notes/pubspec.lock`, dan merged `AndroidManifest.xml` pada APK rilis.
- **Bukti & Temuan:**
  1. `flutter pub outdated` mendeteksi `flutter_secure_storage` pada `9.2.4` (`11.2.0` tersedia), transitif `flutter_secure_storage_macos 3.1.3` dan `js 0.6.7` berstatus *discontinued*, serta `cupertino_ui 1.1.0` dan `material_ui 1.3.0` (ditarik oleh `go_router 18.0.1`) berstatus *retracted*.
  2. `dio` dan `shared_preferences` terpasang di `pubspec.yaml` tanpa digunakan di `lib/`.
  3. `aapt2 dump xmltree` memperlihatkan Firebase Analytics menambahkan permission transitif (`ACCESS_NETWORK_STATE`, `WAKE_LOCK`, `AD_ID`, `ACCESS_ADSERVICES_ATTRIBUTION`, `ACCESS_ADSERVICES_AD_ID`, `BIND_GET_INSTALL_REFERRER_SERVICE`) sementara manifest aplikasi hanya mendeklarasikan `INTERNET`.
- **Dampak:** Permukaan serangan rantai pasok lebih besar bila dependensi tidak dipantau/diperbarui secara berkala.
- **Severity:** **Rendah**
- **Mitigasi & Keputusan:** Verifikasi bahwa `shared_preferences` tidak digunakan menyimpan data sensitif; mempertahankan versi terkunci saat ini agar kompatibel dengan CI dan seluruh platform, serta mencatat jadwal pembaruan dependensi pada `docs/risk-register.md` (`RSK-04`).
- **Status:** **Diterima Sementara** (*Accepted / Monitored in Risk Register*)

---

### `SEC-008` — Evaluasi Certificate Pinning Domain Pihak Ketiga & Debug Signing Lab
- **Kategori OWASP Mobile (2024):** M5 (Insecure Communication), M8 (Security Misconfiguration)
- **Lokasi Terkait:** `offline_notes/lib/ai/ai_service.dart`, `offline_notes/android/app/build.gradle.kts`.
- **Bukti & Analisis:**
  1. `AiService` berkomunikasi ke `generativelanguage.googleapis.com` (domain Google pihak ketiga). Sesuai aturan Jobsheet 15 (*"Jangan mem-pin domain pihak ketiga yang tidak Anda kendalikan"*), certificate pinning statis tidak diterapkan agar tidak memicu *lockout* saat Google merotasi sertifikat.
  2. `build.gradle.kts` memakai `signingConfig = signingConfigs.getByName("debug")` karena tidak tersedia keystore produksi di lingkungan praktikum.
- **Severity:** **Sedang (Kontekstual)**
- **Mitigasi & Keputusan:** Menegakkan HTTPS + `network_security_config.xml` (hanya *system trust anchors*) + validasi TLS OS standar + R8 + obfuscation; kedua item diterima secara terdokumentasi di `docs/risk-register.md` (`RSK-01` dan `RSK-03`).
- **Status:** **Diterima** (*Accepted with Compensating Controls*)

---

## 3. Hasil Privacy Review & Data Minimization (Tahap 3F)

Peninjauan privasi dilakukan mengacu pada prinsip *data minimization*, klasifikasi data, dan kesesuaian dengan UU No. 27 Tahun 2022 tentang Pelindungan Data Pribadi:

| Jenis Data / Saluran | Klasifikasi | Kebutuhan Fungsional | Temuan & Kontrol yang Diterapkan |
|---|---|---|---|
| **Gemini API Key (`ai_api_key`)** | **Terbatas** | Diperlukan hanya jika pengguna memakai fitur Asisten AI (`/ai-chat`). | Disimpan di `SecureSecretStore` (`EncryptedSharedPreferences` / Keychain), dikirim via header `x-goog-api-key`, dapat dihapus lewat tombol `Hapus`, tidak pernah dicetak ke log atau ditampilkan di `ApiKeyDialog`. |
| **Catatan Lokal (`notes`: `title`, `body`, `updated_at`)** | **Internal / Konfidensial (User-Generated)** | Fungsi inti pencatatan *offline-first*. | Tidak dikirim ke Analytics/Crashlytics, hanya tersimpan di SQLite lokal privat; `android:allowBackup="false"` mencegah penyalinan data via ADB/cloud backup. |
| **Prompt & Respons AI (`ChatScreen`)** | **Konfidensial (Sementara di Memori)** | Interaksi tanya-jawab sesi berjalan. | Hanya berada di state memori `_messages` selama layar terbuka (tidak disimpan ke SQLite/log). Banner UI dan `AiService.systemPrompt` melarang pengiriman PII (NIK, nomor telepon, alamat). `FLAG_SECURE` aktif saat `ChatScreen` dibuka. |
| **Telemetri (`TelemetryService`)** | **Publik / Teknis Non-PII** | Pemantauan stabilitas beta dan adopsi fitur. | `logBetaFeedback` hanya mengirim parameter teknis `screen_name`; seluruh `developer.log`/`debugPrint` diganti `AppLogger.log` yang mati di mode release dan menyamarkan token/API key. |
| **Clipboard & Notifikasi** | **N/A** | Tidak digunakan oleh aplikasi. | Hasil audit kode memastikan tidak ada pemanggilan `Clipboard.getData`/`setData` atau plugin notifikasi lokal/FCM yang membocorkan data sensitif. |
| **Pesan Error & UI** | **Internal** | Memberi tahu pengguna saat gagal akses DB/API. | Seluruh error dari repository, `AiService`, dan UI disanitasi melalui `AppLogger.sanitizeErrorMessage()` agar payload mentah, stack detail, atau kunci API tidak muncul di layar. |

