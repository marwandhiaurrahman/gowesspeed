# AGENTS.md — Panduan AI Coding Agent untuk GowesSpeed

Dokumen ini menjadi acuan bagi AI agent saat membaca, mengubah, atau menambahkan fitur pada project **GowesSpeed**.

## 1. Gambaran Project
- **Nama**: GowesSpeed (aplikasi tracking bersepeda ala Strava)
- **Framework**: Flutter **3.50.4** / Dart **3.14.4**
- **Target utama**: Android (dengan dukungan preview Web via Chrome/Edge)
- **Bahasa UI & komunikasi**: Bahasa Indonesia

## 2. Konvensi Penting di Repo Ini
1. **Gunakan `package:material_ui/material_ui.dart`**, bukan `package:flutter/material.dart`, mengikuti template Flutter 3.50 di project ini (lihat `lib/main.dart`).
2. **Arsitektur berlapis**:
   - `lib/domain/models/` — model data immutable (tanpa dependency widget Flutter).
   - `lib/data/services/` & `lib/data/repositories/` — (untuk tahap berikutnya) wrapper BLE, GPS, SQLite, dan repository.
   - `lib/ui/core/theme/` — tema & palet warna terpusat (`AppTheme`).
   - `lib/ui/features/<feature>/view_models/` — state & logika presentasi.
   - `lib/ui/features/<feature>/views/` — widget UI yang ramping dan responsif.
3. **Desain Visual**:
   - Tema gelap (`AppTheme.background` `#0E1015`, `AppTheme.surface` `#171A21`).
   - Aksen kecepatan & rute: oranye Strava (`AppTheme.primaryOrange` `#FC4C02`).
   - Aksen cadence: cyan (`AppTheme.cadenceCyan` `#00D2FF`).
   - Gunakan `FontFeature.tabularFigures()` pada angka metrik *real-time* (kecepatan, cadence, durasi, jarak, elevasi, kemiringan).
   - Peta (`LiveRideMap`) menjadi **background full-screen** di `RideView`, dengan kontrol bulat mengambang dan panel metrik dark translucent di bagian bawah.
4. **Layout Responsif**:
   - Jangan mengunci orientasi layar.
   - Gunakan `LayoutBuilder` (breakpoint `_kWideScreenBreakpoint = 600.0` di `main_shell.dart`) dan `ConstrainedBox` untuk layar lebar.

## 3. Protokol & Rumus Teknis Sepeda
- **BLE Cycling Speed and Cadence (CSC)**:
  - Service UUID: `0x1816`
  - Measurement Characteristic UUID: `0x2A5B`
  - Kecepatan dihitung dari selisih *cumulative wheel revolutions* × keliling roda (`wheelCircumferenceMm`) dibagi selisih *wheel event time* (resolusi 1/1024 detik).
  - Cadence (RPM) dihitung dari selisih *cumulative crank revolutions* dibagi selisih *crank event time* (resolusi 1/1024 detik).
  - Wajib menangani *uint32/uint16 rollover* dan kondisi berhenti (tidak ada event baru → turunkan speed/cadence ke 0 setelah timeout beberapa detik).
- **Kemiringan Medan (`gradePercent`)**:
  - $\text{grade (\%)} = (\Delta \text{elevasi meter} / \Delta \text{jarak horizontal meter}) \times 100$.
  - Hindari pembagian dengan nol atau noise jarak sangat kecil (gunakan ambang jarak minimal & *moving average*).

## 4. Aturan Kerja & Verifikasi
- Jangan menambahkan package baru jika sudah ada yang sesuai di `pubspec.yaml` (`flutter_blue_plus`, `geolocator`, `permission_handler`, `flutter_foreground_task`, `flutter_map`, `latlong2`, `flutter_riverpod`, `sqflite`, `path`, `fl_chart`, `wakelock_plus`).
- Setelah mengubah kode, selalu jalankan:
  ```bash
  flutter analyze
  ```
  Pastikan hasilnya `No issues found!`.
- Jika menambahkan field baru ke model yang sudah ada di memori (seperti `RideTelemetry`), **ingatkan pengguna untuk melakukan Hot Restart (`R` kapital)**, bukan *Hot Reload (`r`)*.
- Jangan memodifikasi folder `android/` tanpa kebutuhan jelas; saat masuk ke tahap BLE/GPS/background tracking, dokumentasikan permission yang ditambahkan ke `AndroidManifest.xml`.
