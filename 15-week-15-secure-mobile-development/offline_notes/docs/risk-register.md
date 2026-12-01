# Risk Register — Offline Notes (Jobsheet 15)

Dokumen ini mencatat seluruh risiko keamanan yang masih tersisa (*residual risks*) setelah penerapan kontrol *hardening* pada aplikasi **Offline Notes**, beserta penilaian kemungkinan dan dampak akhir, keputusan menerima risiko (*risk acceptance*), justifikasi teknis, dan rencana tindak lanjut.

---

## 1. Ringkasan Status Risiko Sisa

| ID Risiko | Kategori OWASP (2024) | Deskripsi Risiko Tersisa | Mitigasi yang Sudah Dilakukan | Likelihood Akhir | Impact Akhir | Risiko Akhir | Status Keputusan |
|---|---|---|---|---|---|---|---|
| **RSK-01** | **M5** (Insecure Communication) | Tidak diterapkannya *certificate pinning* statis pada endpoint pihak ketiga Google (`generativelanguage.googleapis.com` & Firebase). | Memaksa HTTPS pada `AiService`, menambahkan `network_security_config.xml` (`cleartextTrafficPermitted="false"`, hanya *system trust anchors*), serta mempertahankan validasi sertifikat TLS standar OS tanpa bypass `badCertificateCallback`. | Rendah | Tinggi | **Sedang (Rendah-Tinggi)** | **Diterima** (*Accepted*) |
| **RSK-02** | **M9** (Insecure Data Storage) | Database lokal SQLite (`clean_notes.db`) belum dienkripsi menggunakan SQLCipher pada tingkat berkas. | Data berada di sandbox privat aplikasi, `android:allowBackup="false"` memblokir ekstraksi ADB/cloud backup, serta kredensial API key dipisah ke `FlutterSecureStorage`. | Rendah | Sedang | **Rendah** | **Diterima** (*Accepted*) |
| **RSK-03** | **M8** (Security Misconfiguration) | Build APK/AAB rilis saat ini masih memakai `debug` signing config pada lingkungan praktikum/lab. | Mengaktifkan R8/ProGuard (`isMinifyEnabled = true`, `isShrinkResources = true`), `--obfuscate --split-debug-info`, dan menambahkan aturan `.gitignore` untuk `.jks`/`.keystore`/`key.properties`. | Rendah (Lab) | Tinggi (Prod) | **Sedang** | **Diterima untuk Lab** (*Mitigasi Sebelum Produksi*) |
| **RSK-04** | **M2** (Supply Chain Security) | `flutter_secure_storage` masih versi `9.2.4` (transitif `flutter_secure_storage_macos`/`js` *discontinued*), paket transitif `cupertino_ui`/`material_ui` berstatus *retracted*, serta `dio`/`shared_preferences` belum dibersihkan dari `pubspec.yaml`. | Menjalankan audit `flutter pub outdated` & `flutter pub deps`, memastikan `FlutterSecureStorage` memakai opsi aman (`encryptedSharedPreferences: true`), dan tidak memakai `shared_preferences` untuk data sensitif. | Rendah | Rendah | **Rendah** | **Diterima Sementara** (*Dipantau*) |
| **RSK-05** | **M1** (Improper Credential Usage) | Konfigurasi client Firebase (`apiKey` pada `firebase_options.dart` & `google-services.json`) tersimpan di repositori publik. | Memastikan tidak ada *service account key*, `.env`, atau private key di Git; `firebase_options.dart` hanya berisi pengenal klien proyek. | Sedang | Rendah | **Rendah** | **Diterima dengan Kontrol Konsol** |
| **RSK-06** | **M1 / M6** (Credential & Privacy) | Model *Bring Your Own Key* (BYOK) menyimpan Gemini API key di perangkat klien sehingga kunci sempat berada di memori runtime saat HTTP request dikirim. | Mengirim key via header `x-goog-api-key` (bukan query URL), tidak mem-prefill key plaintext di UI, mengaktifkan `FLAG_SECURE` di `ChatScreen`, membatasi log dengan `kDebugMode`, dan menyamarkan pola token via `AppLogger`. | Rendah | Sedang | **Rendah** | **Diterima** (*Accepted*) |

---

## 2. Detail Justifikasi Teknis dan Rencana Tindak Lanjut

### RSK-01 — Kebijakan Certificate Pinning Domain Pihak Ketiga
- **Alasan Teknis Menerima Risiko:** Satu-satunya endpoint REST yang dipanggil aplikasi adalah layanan publik Google Gemini (`generativelanguage.googleapis.com`) serta endpoint Firebase SDK. Sertifikat dan rantai CA Google dirotasi secara dinamis di luar kendali pengembang. Menanamkan pin sertifikat atau CA statis pada domain pihak ketiga tanpa mekanisme pembaruan pin dinamis dan *backup pin* dapat memutus akses pengguna (*denial of service*) ketika Google melakukan rotasi sertifikat. Hal ini selaras dengan panduan Jobsheet 15 (*"Jangan mem-pin domain pihak ketiga yang tidak Anda kendalikan"*).
- **Rencana Tindak Lanjut:** Apabila pada fase pengembangan berikutnya aplikasi terhubung ke API backend milik kampus/organisasi sendiri, siapkan backend proxy dengan sertifikat terkontrol dan implementasikan `SecurityContext` / SPKI pinning dengan minimal dua *backup pin* serta SOP rotasi sebelum masa berlaku sertifikat berakhir.

### RSK-02 — Penyimpanan Catatan Lokal SQLite Non-Enkripsi
- **Alasan Teknis Menerima Risiko:** Aplikasi saat ini berfungsi sebagai pencatat belajar *offline-first* yang tidak mewajibkan akun pengguna maupun menyimpan data medis/finansial. Mengganti `sqflite` ke `sqflite_sqlcipher` membutuhkan dependensi native C/OpenSSL tambahan, pengelolaan *database passphrase* per perangkat, serta migrasi skema `clean_notes.db` v2 agar tetap kompatibel dengan `sqflite_common_ffi` pada CI Linux/Windows. Dengan `android:allowBackup="false"`, risiko ekstraksi via backup telah dimitigasi pada perangkat non-root.
- **Rencana Tindak Lanjut:** Apabila fitur aplikasi diperluas untuk menyimpan data rahasia atau catatan akademik terautentikasi, migrasikan SQLite ke `sqflite_sqlcipher` dengan kunci acak yang disimpan di `SecureSecretStore`.

### RSK-03 — Debug Signing Key pada Build Lingkungan Lab
- **Alasan Teknis Menerima Risiko:** Keystore produksi dan akses Google Play App Signing tidak tersedia di lingkungan praktikum, serta pedoman tugas melarang pengubahan konfigurasi signing/keystore tanpa informasi resmi. Pengaturan `isMinifyEnabled = true`, `isShrinkResources = true`, dan `--obfuscate` sudah diterapkan dan diverifikasi berhasil menghasilkan APK/AAB rilis.
- **Rencana Tindak Lanjut:** Sebelum publikasi ke Google Play Console atau distribusi eksternal, buat release keystore terpisah (disimpan di luar repositori), konfigurasi `signingConfigs.release` membaca variabel environment/CI secrets (`KEYSTORE_BASE64`, `KEY_ALIAS`, `KEYSTORE_PASSWORD`), dan aktifkan Play App Signing.

### RSK-04 — Audit Rantai Pasok Dependensi (`pubspec.yaml` / `pubspec.lock`)
- **Alasan Teknis Menerima Risiko:** Pembaruan mayor `flutter_secure_storage` dari `9.2.4` ke `11.2.0` berpotensi membawa *breaking changes* pada plugin platform (`AndroidOptions` / migrasi storage lokal), sementara `cupertino_ui` dan `material_ui` merupakan dependensi transitif dari `go_router 18.0.1` (versi `18.1.5` tersedia). Paket `dio` dan `shared_preferences` saat ini tercatat di `pubspec.yaml` tanpa diimpor di `lib/`. Demi menjaga stabilitas lintas platform dan tidak mengganti dependensi secara mendadak tanpa regresi penuh pada perangkat iOS/Android fisik, versi terkunci saat ini dipertahankan sementara.
- **Rencana Tindak Lanjut:** Jadwalkan sprint pemeliharaan dependensi untuk: (1) menghapus `dio` dan `shared_preferences` dari `pubspec.yaml` jika tidak lagi dibutuhkan, (2) menguji peningkatan `go_router` ke versi terbaru guna mengganti transitif `cupertino_ui`/`material_ui` yang *retracted*, serta (3) menguji migrasi `flutter_secure_storage` ke versi 11.x.

### RSK-05 — Konfigurasi Client Firebase di Repositori
- **Alasan Teknis Menerima Risiko:** Sesuai arsitektur Firebase, `apiKey` pada `google-services.json` dan `lib/firebase_options.dart` adalah pengenal aplikasi klien yang secara bawaan ikut terkemas di APK/IPA publik dan tidak bersifat rahasia seperti *service account key*.
- **Rencana Tindak Lanjut:** Pada Google Cloud Console untuk project `campusnotify-62201`, aktifkan *Application Restrictions* (Android package `com.example.week5_offline_notes` + SHA-1 fingerprint sertifikat rilis) dan *API Restrictions* agar kunci hanya dapat memanggil API Firebase yang diaktifkan.

### RSK-06 — Paparan Memori Runtime dan Arsitektur BYOK Gemini API
- **Alasan Teknis Menerima Risiko:** Karena aplikasi tidak memiliki backend server perantara, kunci API yang dimasukkan pengguna harus dibaca ke memori sesaat ketika mengirimkan header `x-goog-api-key` ke Gemini REST API. Risiko kebocoran pasif telah ditekan lewat penyimpanan aman (`EncryptedSharedPreferences` / Keychain), penghapusan key dari UI/log, dan `FLAG_SECURE`.
- **Rencana Tindak Lanjut:** Pindahkan integrasi AI ke backend gateway terautentikasi ketika backend kampus tersedia, sehingga perangkat klien tidak lagi menyimpan maupun mengirimkan API key pihak ketiga secara langsung.
