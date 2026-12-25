# GowesSpeed

Aplikasi tracking bersepeda ala Strava berbasis **Flutter** untuk Android (dan preview web) yang dirancang untuk memantau **kecepatan**, **cadence (RPM)** dari sensor BLE, **rute GPS live**, **elevasi**, dan **kemiringan medan (%)**.

> Status saat ini: **UI & Simulasi Aktif** — antarmuka gaya *bike computer* dengan peta full-screen OpenStreetMap sudah berjalan menggunakan data simulasi. Integrasi sensor BLE fisik (`CSC 0x1816`) dan GPS asli akan ditambahkan pada tahap berikutnya.

---

## Fitur yang Sudah Ada

- **Peta Full-Screen Live (Background Utama)** — tile OpenStreetMap gratis (tanpa API key) dengan toggle mode **gelap/terang**, garis rute oranye (`#FC4C02`), titik start, marker posisi, dan tombol *re-center*.
- **Panel Metrik Mengambang Gaya Strava**:
  - Baris utama: **Waktu (Durasi)**, **Kecepatan (km/j)**, **Jarak (km)**.
  - Baris kedua: **Cadence (RPM)**, **Rata-rata Kecepatan (`Avg km/j`)**, **Elevasi (`+m`)**, dan **Kemiringan Medan (`%`)** dengan warna otomatis untuk tanjakan/turunan.
  - Grafik tren kecepatan & cadence (`fl_chart`) yang bisa di-*expand* / di-*collapse*.
- **Manajemen Sensor Sepeda (UI)**: daftar sensor BLE profil **CSC (`0x1816` / `0x2A5B`)**, tombol scan, indikator baterai & RSSI, serta pengaturan **ukuran keliling roda** (`700x23c` hingga `29" MTB`).
- **Riwayat Gowes**: ringkasan total jarak, jumlah sesi, rata-rata kecepatan, grafik batang jarak mingguan, dan daftar aktivitas terbaru.
- **Layout Adaptif**: `NavigationBar` di layar HP (`≤ 600px`) dan `NavigationRail` otomatis di layar lebar (`> 600px`).

---

## Tech Stack & Dependency Utama

- **Flutter 3.50.4** / **Dart 3.14.4** (`package:material_ui/material_ui.dart`)
- **Peta**: `flutter_map`, `latlong2`
- **Sensor BLE**: `flutter_blue_plus` *(siap diintegrasikan)*
- **GPS & Permission**: `geolocator`, `permission_handler` *(siap diintegrasikan)*
- **Background Tracking**: `flutter_foreground_task` *(siap diintegrasikan)*
- **State Management**: `flutter_riverpod` & `ChangeNotifier`
- **Database Lokal**: `sqflite`, `path` *(siap diintegrasikan)*
- **Grafik & Layar**: `fl_chart`, `wakelock_plus`

---

## Struktur Project

```text
lib/
├── main.dart
├── domain/
│   └── models/
│       └── ride_models.dart              # RideStatus, SensorDevice, RideTelemetry, RideSession
└── ui/
    ├── core/
    │   └── theme/
    │       └── app_theme.dart            # Tema gelap GowesSpeed (#FC4C02, #00D2FF)
    └── features/
        ├── shell/views/main_shell.dart   # Navigasi adaptif (Rekam, Sensor, Riwayat)
        ├── ride/
        │   ├── view_models/ride_view_model.dart
        │   └── views/
        │       ├── ride_view.dart        # Peta full-screen + HUD metrik & kontrol
        │       └── widgets/route_map_card.dart
        ├── sensors/views/sensors_view.dart
        └── history/views/history_view.dart
```

---

## Cara Menjalankan

1. Install dependency:
   ```bash
   flutter pub get
   ```
2. Jalankan di Web (Chrome/Edge) untuk preview UI & simulasi:
   ```bash
   flutter run -d chrome
   # atau
   flutter run -d edge
   ```
3. Jalankan di perangkat Android (disarankan untuk pengujian sensor BLE & GPS asli):
   ```bash
   flutter run
   ```
4. Cek kualitas kode:
   ```bash
   flutter analyze
   ```

> **Tips:** Jika kamu menambah field baru di class model (seperti `RideTelemetry`), gunakan **Hot Restart (`R` kapital)** bukan *Hot Reload (`r` kecil)* agar objek di memori diperbarui.

---

## Roadmap

- [x] Setup project & dependency inti
- [x] Desain UI gelap gaya Strava (peta full-screen + panel metrik + sensor + riwayat)
- [x] Metrik persentase kemiringan medan (`grade %`)
- [ ] Setup permission Android (`BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`, `ACCESS_FINE_LOCATION`, Foreground Service)
- [ ] Integrasi parser **BLE CSC (`0x1816` / `0x2A5B`)** untuk speed & cadence sensor fisik
- [ ] Integrasi **GPS live** (`geolocator`) + kalkulasi kemiringan real-time
- [ ] Penyimpanan riwayat lokal (`sqflite`) & export GPX
- [ ] Sinkronisasi backend API (opsional)
