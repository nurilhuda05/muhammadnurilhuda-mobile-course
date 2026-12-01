# Threat Model — Offline Notes (Jobsheet 15)

Dokumen ini memetakan aset penting, pelaku ancaman, jalur serangan, kontrol keamanan yang tersedia maupun yang belum tersedia, serta penilaian risiko awal pada aplikasi Flutter **Offline Notes** (`15-week-15-secure-mobile-development/offline_notes`) mengacu pada kerangka **OWASP Mobile Top 10 (2024)**.

---

## 1. Ruang Lingkup dan Konteks Arsitektur

- **Target Evaluasi:** Aplikasi Flutter `offline_notes` versi `1.0.0+2` (arsitektur Clean Architecture dengan `flutter_riverpod`, `go_router`, `sqflite`, `flutter_secure_storage`, `http`, `firebase_core`, `firebase_crashlytics`, dan `firebase_analytics`).
- **Autentikasi Pengguna:** Aplikasi bersifat *offline-first* dan **tidak memiliki akun pengguna, endpoint login backend, maupun JWT access/refresh token**. Kredensial sensitif yang dikelola di perangkat adalah **Gemini API Key** (`ai_api_key`) yang dimasukkan pengguna untuk fitur Asisten AI (`/ai-chat`).
- **Komunikasi Jaringan:**
  1. `AiService` → `https://generativelanguage.googleapis.com/...` (REST API Gemini).
  2. Firebase SDK → layanan Firebase Analytics dan Crashlytics (`projectId: campusnotify-62201`).
- **Penyimpanan Lokal:**
  1. `FlutterSecureStorage` untuk `ai_api_key`.
  2. SQLite (`clean_notes.db` versi 2) untuk tabel `notes` dan `announcements`.

---

## 2. Empat Pertanyaan Threat Modeling

1. **Apa yang dilindungi?**
   - **Aset 1:** Gemini API Key (`ai_api_key`) milik pengguna yang disimpan dan dikirim saat memanggil layanan AI.
   - **Aset 2:** Data catatan pengguna & pengumuman (`clean_notes.db`: `title`, `body`, `updated_at`, `content`) yang berpotensi memuat informasi pribadi atau catatan akademik sensitif.
   - **Aset 3:** Prompt percakapan AI dan respons Asisten AI pada memori/UI `ChatScreen`.
   - **Aset 4:** Konfigurasi Firebase (`firebase_options.dart`, `google-services.json`) serta aliran telemetri Crashlytics/Analytics.
   - **Aset 5:** Integritas artefak binary rilis (`app-release.apk`, `app-release.aab`) dan rantai pasok dependensi (`pubspec.yaml` / `pubspec.lock`).
2. **Siapa yang berpotensi menyalahgunakan?**
   - Penyerang jaringan pada Wi-Fi publik atau proxy perantara (*Man-in-the-Middle* / penyadap log proxy).
   - Pihak dengan akses fisik ke perangkat tidak terkunci, perangkat yang di-*root*/*jailbreak*, atau akses ADB/backup perangkat.
   - Pengambil alih aplikasi melalui *reverse engineering* APK rilis tanpa obfuscation atau eksploitasi komponen/dependensi usang.
3. **Bagaimana jalur serangannya?**
   - Query string URL (`?key=...`), pesan error UI, log `debugPrint` / `developer.log` pada release build, backup Android (`allowBackup`), penyimpanan plaintext SQLite, tangkapan layar/*app switcher snapshot*, dan dependensi transitif yang usang/retracted.
4. **Kontrol apa yang tersedia dan perlu diterapkan?**
   - Sudah ada: penggunaan `FlutterSecureStorage` untuk `ai_api_key`, warning privasi pada `ChatScreen` dan `AiService.systemPrompt`, ATS default pada iOS, tidak ada permission berlebih (hanya `INTERNET`), dan tidak ada hardcoded Gemini API key di kode sumber.
   - Perlu diterapkan/diperbaiki: pengiriman API key via header `x-goog-api-key` (bukan URL query), konfigurasi eksplisit `AndroidOptions(encryptedSharedPreferences: true)` dan `IOSOptions`, penghapusan `deleteAll()` fallback yang berisiko, fungsi hapus/pencabutan API key, sanitasi log & pesan error (gated `kDebugMode` + redaksi pola rahasia), `allowBackup="false"`, `network_security_config.xml` (`cleartextTrafficPermitted="false"`), `FLAG_SECURE` pada layar sensitif (`ChatScreen`), R8/ProGuard + Flutter `--obfuscate`, serta audit dependensi & CI.

---

## 3. Matriks Aset, Ancaman, Jalur Serangan, dan Penilaian Risiko Awal

Skala penilaian awal (sebelum *hardening* Jobsheet 15):
- **Likelihood (Kemungkinan):** Rendah, Sedang, Tinggi.
- **Impact (Dampak):** Rendah, Sedang, Tinggi.
- **Tingkat Risiko Awal:** Rendah, Sedang, Tinggi, Kritis.

| ID Aset | Aset Aplikasi | Ancaman & Jalur Serangan | OWASP Mobile (2024) | Kontrol Sudah Tersedia | Kontrol yang Perlu Diterapkan | Likelihood | Impact | Risiko Awal |
|---|---|---|---|---|---|---|---|---|
| **AST-01** | **Gemini API Key (`ai_api_key`)** | Kebocoran kunci melalui URL query string (`?key=$apiKey`) pada log proxy/network, error exception mentah (`response.body` di `AlertDialog`), atau kegagalan write yang memicu `deleteAll()`, serta tidak adanya opsi hapus/revoke lokal. | **M1** (Improper Credential Usage), **M5** (Insecure Communication), **M9** (Insecure Data Storage) | Disimpan di `FlutterSecureStorage`; `TextField` dialog memakai `obscureText: true`; kunci tidak di-hardcode di repo. | Kirim API key via header `x-goog-api-key`; hapus `deleteAll()`; tambah `AndroidOptions(encryptedSharedPreferences: true)` & `IOSOptions`; tambah `deleteApiKey()`; nonaktifkan suggestions/prefill plaintext di dialog; sanitasi error & timeout. | Tinggi | Tinggi | **Kritis** |
| **AST-02** | **Database Lokal SQLite (`clean_notes.db`)** | Ekstraksi data catatan & pengumuman melalui ADB backup / cloud backup (`allowBackup` default `true`) atau akses fisik pada perangkat *rooted*. | **M9** (Insecure Data Storage), **M8** (Security Misconfiguration) | Data tersimpan di sandbox privat aplikasi (`getDatabasesPath()`), bukan external storage; validasi judul tidak kosong. | Nonaktifkan backup di `AndroidManifest.xml` (`android:allowBackup="false"`); sanitasi pesan `LocalFailure` agar detail internal SQLite tidak bocor ke UI; dokumentasikan batas SQLite non-enkripsi pada *risk register*. | Sedang | Sedang | **Sedang** |
| **AST-03** | **Konten Chat AI, Error Log, & Telemetri** | Kebocoran data sensitif / stack detail internal / pesan error HTTP mentah melalui `debugPrint` (aktif di release), `developer.log` tanpa guard `kDebugMode`, layar sensitif di-*screenshot* / *recents preview*, atau kesalahan input pengguna ke AI. | **M6** (Inadequate Privacy Controls), **M4** (Insufficient Input/Output Validation) | Banner peringatan privasi di `ChatScreen`; `systemPrompt` menolak PII (NIK, telepon, alamat); event Analytics hanya mengirim `screen_name`. | Buat `AppLogger` berbatas `kDebugMode` + fungsi redaksi pola sensitif; sanitasi seluruh pesan error di `AiService`, repositories, dan UI; aktifkan `FLAG_SECURE` saat `ChatScreen` dibuka. | Sedang | Sedang | **Sedang** |
| **AST-04** | **Komunikasi Jaringan & Konfigurasi Transport** | Potensi lalu lintas HTTP cleartext tidak sengaja, ketiadaan batas timeout request, serta risiko MiTM apabila konfigurasi TLS/sertifikat melemah di masa depan. | **M5** (Insecure Communication) | Endpoint Gemini memakai HTTPS; iOS ATS aktif secara default; tidak ada `badCertificateCallback` yang mengembalikan `true`. | Tambah `network_security_config.xml` (`cleartextTrafficPermitted="false"`) + `android:usesCleartextTraffic="false"`; tambah timeout 15 detik di `AiService`; evaluasi certificate pinning untuk domain pihak ketiga Google (didokumentasikan tanpa pin statis berisiko lockout). | Rendah | Tinggi | **Sedang** |
| **AST-05** | **Konfigurasi Firebase (`firebase_options.dart`, `google-services.json`)** | Penyalahgunaan API key client Firebase oleh pihak luar untuk kuota/request tidak sah jika tidak dibatasi di Google Cloud Console. | **M1** (Improper Credential Usage), **M8** (Security Misconfiguration) | Key Firebase hanya identifikasi client project (bukan service account / admin secret); Crashlytics & Analytics tidak mencatat PII. | Audit agar tidak ada `.env`, service account, atau keystore produksi di Git; perketat `.gitignore`; dokumentasikan kebutuhan *API key restrictions* (Android package + SHA-1) di Google Cloud Console. | Sedang | Rendah | **Rendah** |
| **AST-06** | **Binary Rilis & Rantai Pasok Dependensi** | *Reverse engineering* APK rilis karena belum ada R8 shrinking & Dart `--obfuscate`, serta penggunaan versi package yang terkunci lama (`flutter_secure_storage 9.2.4`), transitif *discontinued* (`flutter_secure_storage_macos`, `js`), atau *retracted* (`cupertino_ui`, `material_ui`), serta package tak terpakai (`dio`, `shared_preferences`). | **M2** (Inadequate Supply Chain Security), **M7** (Insufficient Binary Protections), **M8** (Security Misconfiguration) | `flutter analyze --fatal-infos` bersih; CI GitHub Actions berjalan; permission Android minimal (`INTERNET` saja); `MainActivity` saja yang `exported="true"`. | Aktifkan R8 (`isMinifyEnabled = true`, `isShrinkResources = true`) di `build.gradle.kts`; aktifkan `--obfuscate --split-debug-info=build/symbols` di CI & build rilis; catat audit `flutter pub outdated` & evaluasi dependensi di *risk register*. | Sedang | Sedang | **Sedang** |

---

## 4. Ringkasan Prioritas Penanganan

1. **Prioritas 1 (Tinggi/Kritis – Harus Diperbaiki):** `AST-01` (header `x-goog-api-key`, eliminasi `deleteAll()`, konfigurasi `FlutterSecureStorage`, fungsi hapus key, timeout & sanitasi error).
2. **Prioritas 2 (Sedang – Hardening Kode & Privasi):** `AST-03` (`AppLogger` gated `kDebugMode` + redaksi sensitif, sanitasi error UI, `FLAG_SECURE` di `ChatScreen`).
3. **Prioritas 3 (Sedang – Hardening Platform & Supply Chain):** `AST-02`, `AST-04`, `AST-06` (`allowBackup="false"`, `usesCleartextTraffic="false"`, `network_security_config.xml`, R8 + `--obfuscate`, `.gitignore`, dan CI matrix Week 15).
4. **Prioritas 4 (Rendah / Residual Governance):** `AST-05` & kebijakan *certificate pinning* domain pihak ketiga serta *debug signing* lokal (didokumentasikan dengan kontrol kompensasi pada `docs/risk-register.md`).
