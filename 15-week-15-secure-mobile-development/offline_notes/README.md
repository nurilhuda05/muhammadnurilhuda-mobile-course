# Offline Notes — Jobsheet 15: Secure Mobile Development

- **Nama:** Muhammad Nuril Huda
- **NIM:** 244107020004
- **Kelas:** TI-3G
- **Mata Kuliah:** Pemrograman Mobile
- **Modul:** Minggu 15 - Secure Mobile Development
- **Aplikasi:** Offline Notes (`offline_notes`, Versi `1.0.0+2`)
- **Branch Kerja:** `feature/week-15-secure-mobile-development`

Laporan dan implementasi pengerjaan **Jobsheet 15 – Secure Mobile Development** pada aplikasi Flutter **Offline Notes** (`15-week-15-secure-mobile-development/offline_notes`).

---

## 1. Tujuan Pengerjaan

1. Menganalisis arsitektur, alur data, penyimpanan kredensial, komunikasi jaringan, dan konfigurasi build aplikasi *Offline Notes* berdasarkan **OWASP Mobile Top 10 (2024)**.
2. Menyusun *threat model*, *security review*, dan *risk register* berbasis bukti kode dan konfigurasi aktual.
3. Menerapkan *hardening* nyata pada penyimpanan kredensial, komunikasi API, sanitasi log dan pesan error, privasi layar sensitif, konfigurasi Android release, serta pipeline CI/CD.
4. Memastikan seluruh fitur lama tetap berjalan melalui *regression testing* dan menambahkan pengujian keamanan (*unit* & *widget test*) yang terverifikasi.

---

## 2. Ruang Lingkup Security Review

- **Kode Sumber Aplikasi (`lib/`):** `main.dart`, `routes.dart`, `firebase_options.dart`, `ai/ai_service.dart`, `core/telemetry_service.dart`, `core/database/database_helper.dart`, fitur `notes`, `announcements`, dan `chat_screen.dart`.
- **Konfigurasi Platform & Build:** `android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`, `MainActivity.kt`, `network_security_config.xml`, `proguard-rules.pro`, `ios/Runner/Info.plist`, dan `project.pbxproj`.
- **Manajemen Dependensi & CI/CD:** `pubspec.yaml`, `pubspec.lock`, `.gitignore`, dan `.github/workflows/flutter-ci.yml`.
- **Catatan Ruang Lingkup Autentikasi:** Aplikasi `offline_notes` bersifat *offline-first* dan **tidak memiliki akun pengguna, endpoint login backend, maupun JWT access/refresh token**. Kredensial sensitif yang dikelola di perangkat adalah **Gemini API Key (`ai_api_key`)** untuk fitur Asisten AI.

---

## 3. Teknologi dan Alat yang Digunakan

- **Framework & SDK:** Flutter `3.47.8` (channel `stable`), Dart `3.13.7`
- **Keamanan & Penyimpanan:** `flutter_secure_storage` (`9.2.4`), Android Keystore / EncryptedSharedPreferences, iOS Keychain, Android `NetworkSecurityConfig`, Android `WindowManager.LayoutParams.FLAG_SECURE`, R8/ProGuard, dan Dart `--obfuscate --split-debug-info`
- **Jaringan & Monitoring:** `http` (`1.6.0`), `firebase_core` (`5.2.0`), `firebase_crashlytics` (`6.1.0`), `firebase_analytics` (`13.1.0`)
- **Analisis & Pengujian:** `dart format`, `flutter analyze --fatal-infos`, `flutter test --coverage`, `flutter pub outdated`, `flutter pub deps`, `aapt2.exe`, dan **GitHub Actions** (`ubuntu-latest`)

---

## 4. Ringkasan Hasil Pengerjaan & Daftar Perbaikan

| Area | Perbaikan yang Diterapkan | Lokasi Utama |
|---|---|---|
| **Keamanan API & Transport** | Memindahkan Gemini API key dari URL query string (`?key=...`) ke HTTP header `x-goog-api-key`, menegakkan skema `https`, menambah timeout 15 detik, dan menangani error HTTP `401/403/404/429` serta `TimeoutException`/`SocketException`. | [ai_service.dart](lib/ai/ai_service.dart) |
| **Secure Storage & Kredensial** | Membuat abstraksi `SecretStore` (`SecureSecretStore`) dengan `AndroidOptions(encryptedSharedPreferences: true)` dan `IOSOptions(accessibility: KeychainAccessibility.unlocked_this_device)`, menghapus `deleteAll()` fallback destruktif, menolak input kosong, serta menambah `deleteApiKey()` & `hasApiKey()`. | [secret_store.dart](lib/core/security/secret_store.dart), [ai_service.dart](lib/ai/ai_service.dart) |
| **Redaksi Log & Sanitasi Error** | Membuat `AppLogger` berbatas `kDebugMode` dengan redaksi pola `AIza...`, `Bearer ...`, dan secret pada query/header; mengganti `debugPrint`/`developer.log` dan menyamarkan seluruh pesan error di `AiService`, repositories, `NotesPage`, `AnnouncementsPage`, dan `ChatScreen`. | [app_logger.dart](lib/core/security/app_logger.dart), [main.dart](lib/main.dart), [telemetry_service.dart](lib/core/telemetry_service.dart) |
| **Privasi UI & `FLAG_SECURE`** | Menghapus *prefill* plaintext API key di `ApiKeyDialog`, menonaktifkan `autocorrect`/`enableSuggestions`, menambah tombol `Hapus`, serta mengaktifkan `FLAG_SECURE` via `MethodChannel` saat `ChatScreen` dibuka. | [chat_screen.dart](lib/features/chat_screen.dart), [screen_security_service.dart](lib/core/security/screen_security_service.dart), [MainActivity.kt](android/app/src/main/kotlin/com/example/week5_offline_notes/MainActivity.kt) |
| **Hardening Android & Build** | Menambah `network_security_config.xml` (`cleartextTrafficPermitted="false"`, hanya `system` CAs), menetapkan `android:allowBackup="false"` dan `android:usesCleartextTraffic="false"`, serta mengaktifkan R8 (`isMinifyEnabled = true`, `isShrinkResources = true`, `proguard-rules.pro`) dan `--obfuscate --split-debug-info=build/symbols` (ukuran APK menyusut dari `53.98 MB` ke `48.8 MB`). | [AndroidManifest.xml](android/app/src/main/AndroidManifest.xml), [network_security_config.xml](android/app/src/main/res/xml/network_security_config.xml), [build.gradle.kts](android/app/build.gradle.kts), [proguard-rules.pro](android/app/proguard-rules.pro) |
| **Repo Hygiene & CI/CD** | Menambahkan pola `.env*`, `*.jks`, `*.keystore`, `key.properties`, dan `/build/symbols/` ke `.gitignore`; menambahkan matrix `week15-secure-mobile-development` beserta *security hygiene checks* dan obfuscated build di GitHub Actions. | [.gitignore](.gitignore), [flutter-ci.yml](../../.github/workflows/flutter-ci.yml) |
| **Pengujian Keamanan & Regresi** | Menambahkan 17 unit & widget test keamanan (`AppLogger`, `SecureSecretStore`, `AiService`, dan `ChatScreen`), meningkatkan total kelulusan test dari `36` menjadi `53` test lulus. | [app_logger_test.dart](test/core/security/app_logger_test.dart), [secret_store_test.dart](test/core/security/secret_store_test.dart), [ai_service_test.dart](test/ai/ai_service_test.dart), [chat_screen_test.dart](test/features/chat_screen_test.dart) |

---

## 5. Cara Menjalankan Test dan Verifikasi

Jalankan seluruh perintah berikut dari direktori `15-week-15-secure-mobile-development/offline_notes`:

```bash
# 1. Instal dependensi
flutter pub get

# 2. Pemeriksaan format kode
dart format --output=none --set-exit-if-changed .

# 3. Analisis statis ketat
flutter analyze --fatal-infos

# 4. Seluruh unit & widget test (53 tests) dengan coverage
flutter test --coverage

# 5. Build release APK & AAB dengan R8 dan Dart obfuscation
flutter build apk --release --obfuscate --split-debug-info=build/symbols --android-skip-build-dependency-validation
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols --android-skip-build-dependency-validation

# 6. Audit dependensi
flutter pub outdated
flutter pub deps --style=compact
```

---

## 6. Dokumentasi dan Bukti Pengujian

### Dokumen Keamanan
- Threat Model: [docs/threat-model.md](docs/threat-model.md)
- Security Review & Privacy Assessment: [docs/security-review.md](docs/security-review.md)
- Risk Register & Residual Risk Acceptance: [docs/risk-register.md](docs/risk-register.md)

### Bukti Screenshot (`screenshots/`)
1. **Pipeline GitHub Actions CI Berhasil (Seluruh Matrix Job Hijau):**  
   ![GitHub Actions CI Success](screenshots/01_github_actions_ci_success.png)
2. **Riwayat Commit Bertahap pada Branch `feature/week-15-secure-mobile-development`:**  
   ![GitHub Branch Commits](screenshots/02_github_branch_commits.png)
3. **Detail Langkah Job `Build & Test (week15-secure-mobile-development)`:**  
   ![CI Week 15 Job Steps](screenshots/03_ci_week15_job_steps.png)
4. **Konfigurasi Hardening `AndroidManifest.xml` di Repository:**  
   ![AndroidManifest Hardening](screenshots/04_android_security_config_github.png)

### Catatan Keterbatasan Lingkungan Uji Perangkat
- **Android Emulator (`Pixel_7`):** Emulator berhasil dijalankan dari AVD lokal, namun koneksi ADB berstatus `unauthorized` karena dialog otorisasi kunci RSA USB debugging pada GUI emulator memerlukan interaksi pengguna secara langsung pada sesi desktop. Oleh karena itu, verifikasi binary Android dilakukan melalui kompilasi APK/AAB rilis R8+obfuscation dan inspeksi manifest hasil kompilasi menggunakan `aapt2 dump xmltree`.
- **Windows Desktop Integration Test (`integration_test/app_test.dart`):** Tidak dapat dikompilasi di workstation lokal karena toolchain C++ Visual Studio belum terpasang (`Unable to find suitable Visual Studio toolchain`).

---

## 7. Jawaban Pertanyaan Refleksi

### 1. Risiko keamanan apa yang paling berdampak pada aplikasi Anda dan mengapa?
Risiko yang paling berdampak pada aplikasi `offline_notes` adalah **kebocoran dan penyalahgunaan Gemini API Key (`ai_api_key`)** (`AST-01`, kategori **M1 – Improper Credential Usage**, **M5 – Insecure Communication**, dan **M9 – Insecure Data Storage**). Alasannya, aplikasi ini bekerja secara *offline-first* dan *client-only* tanpa backend autentikasi pengguna, sehingga API key Gemini milik pengguna merupakan satu-satunya kredensial sensitif bernilai kuota/biaya yang dikelola langsung oleh perangkat. Sebelum *hardening*, API key dikirim lewat URL query string (`?key=$apiKey`) yang mudah tercatat pada log jaringan/proxy, pesan error mentah (`response.body`) diteruskan ke UI, blok `catch` di `saveApiKey()` memanggil `deleteAll()`, dan belum tersedia opsi penghapusan key maupun `FLAG_SECURE`.

### 2. Kontrol mana yang gagal atau belum ada, dan bagaimana Anda memprioritaskan perbaikannya?
Kontrol yang sebelumnya belum tersedia atau bermasalah meliputi:
- Pengiriman API key via HTTP header (`x-goog-api-key`), penegakan `https`, dan batas *timeout* request pada `AiService`.
- Abstraksi `SecretStore` dengan opsi enkripsi platform eksplisit (`EncryptedSharedPreferences` pada Android dan `KeychainAccessibility.unlocked_this_device` pada iOS), penghapusan `deleteAll()`, validasi input kosong, serta metode `deleteApiKey()`.
- Pembatasan logging hanya saat `kDebugMode` beserta redaksi pola sensitif dan sanitasi error UI (`AppLogger`).
- Hardening UI `ApiKeyDialog` (tanpa prefill plaintext, `autocorrect: false`, `enableSuggestions: false`, tombol `Hapus`) dan aktivasi Android `FLAG_SECURE` di `ChatScreen`.
- Hardening Android & pipeline build (`allowBackup="false"`, `usesCleartextTraffic="false"`, `network_security_config.xml`, R8 `isMinifyEnabled`/`isShrinkResources`, `--obfuscate --split-debug-info=build/symbols`, `.gitignore`, dan *security hygiene checks* di CI).

Prioritas perbaikan ditentukan berdasarkan penilaian *likelihood × impact* pada [docs/threat-model.md](docs/threat-model.md): perbaikan berisiko **Kritis/Tinggi** pada kredensial & komunikasi API (`AST-01`) dikerjakan lebih dahulu, disusul sanitasi log/error & privasi layar (`AST-03`), lalu hardening platform, binary obfuscation, dan CI/CD (`AST-02`, `AST-04`, `AST-06`), serta pengujian unit/widget keamanan (`53/53` test lulus) untuk mencegah regresi.

### 3. Bagian mana dari hasil AI yang Anda tolak setelah verifikasi, dan apa alasannya?
Beberapa rekomendasi generik yang ditolak setelah verifikasi langsung terhadap kode sumber dan pedoman Jobsheet 15 antara lain:
1. **Penerapan *certificate pinning* statis pada `generativelanguage.googleapis.com`:** Ditolak karena domain tersebut dikelola pihak ketiga (Google) yang melakukan rotasi sertifikat dan CA secara dinamis tanpa koordinasi dengan aplikasi klien; pinning statis tanpa rotasi terkontrol justru berisiko memicu *app lockout* massal, dan hal ini juga dilarang oleh panduan Jobsheet 15 (*"Jangan mem-pin domain pihak ketiga yang tidak Anda kendalikan"*).
2. **Penambahan simulasi alur login JWT / refresh token fiktif:** Ditolak karena hasil analisis kode membuktikan `offline_notes` memang tidak memiliki akun pengguna maupun endpoint autentikasi backend, sehingga mengarang fitur/endpoint auth akan menyalahi arsitektur dan aturan kejujuran implementasi.
3. **Upgrade paksa `flutter_secure_storage` dari `9.2.4` ke `11.2.0` dan penghapusan mendadak paket `pubspec.yaml`:** Ditunda secara terencana ke *risk register* (`RSK-04`) karena perubahan mayor berpotensi memicu *breaking changes* pada konfigurasi platform Android/iOS yang belum diuji penuh di perangkat fisik.

### 4. Risiko sisa apa yang Anda terima, dan dengan justifikasi apa?
Seluruh risiko sisa didokumentasikan secara eksplisit pada [docs/risk-register.md](docs/risk-register.md), yaitu:
- **`RSK-01` (Tidak ada *certificate pinning* statis pada endpoint Google):** Diterima karena domain pihak ketiga dikelola Google; dikompensasi dengan penegakan HTTPS, `network_security_config.xml` (`cleartextTrafficPermitted="false"`, hanya *system trust anchors*), dan validasi sertifikat TLS standar OS.
- **`RSK-02` (SQLite `clean_notes.db` belum memakai SQLCipher):** Diterima sementara untuk catatan belajar lokal non-finansial dengan kompensasi `android:allowBackup="false"` dan pemisahan API key ke `SecureSecretStore`.
- **`RSK-03` (Build release memakai `debug` signing di lingkungan lab):** Diterima khusus lingkungan praktikum karena tidak tersedia keystore produksi dan mengikuti batas tugas agar tidak mengubah keystore tanpa informasi resmi; mitigasi sebelum produksi menggunakan release keystore via CI Secrets.
- **`RSK-04` (Dependensi lama/discontinued/retracted & paket tak terpakai di `pubspec.yaml`):** Diterima sementara demi stabilitas build lintas platform dan dijadwalkan untuk sprint pemeliharaan dependensi berikutnya.
- **`RSK-05` & `RSK-06` (Firebase client `apiKey` publik & model BYOK di memori runtime):** Client `apiKey` Firebase merupakan pengenal klien non-rahasia (ditindaklanjuti pembatasan Android package + SHA-1 di Google Cloud Console), sedangkan paparan runtime BYOK ditekan melalui header `x-goog-api-key`, redaksi log, dan `FLAG_SECURE` hingga tersedia backend proxy kampus.
