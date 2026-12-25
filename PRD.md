# Product Requirements Document (PRD) — GowesSpeed

## 1. Ringkasan Produk
**GowesSpeed** adalah aplikasi Android tracking bersepeda (terinspirasi dari Strava dan *bike computer*) yang memungkinkan pesepeda memantau data performa secara *real-time* dari sensor **Bluetooth Low Energy (BLE)** dan **GPS**, lengkap dengan peta rute full-screen, elevasi, dan persentase kemiringan medan.

## 2. Tujuan & Masalah yang Diselesaikan
- Pesepeda membutuhkan tampilan data yang **kontras tinggi, mudah dibaca sekilas** saat ponsel dipasang di *handlebar*.
- Kecepatan dari GPS saja kurang stabil di area pepohonan/gedung dan tidak menyediakan data **cadence (RPM)**.
- Memantau **persentase kemiringan (`grade %`)** membantu pesepeda mengatur ritme kayuhan saat menghadapi tanjakan.

## 3. Target Pengguna
- Pesepeda *road bike*, *MTB*, maupun *commuter* yang menggunakan sensor *speed & cadence* BLE (seperti Magene, CooSpo, Garmin, Bryton, dll.).
- Pengguna Android yang menginginkan aplikasi ringan dengan penyimpanan lokal offline-first.

## 4. Fitur Utama (MVP)

### 4.1 Layar Rekam & Peta Live (`RideView`)
- **Peta full-screen sebagai background utama** menggunakan OpenStreetMap (`flutter_map`) dengan toggle mode **gelap / terang**.
- Garis rute berwarna oranye (`#FC4C02`), penanda titik start (hijau), marker posisi pengendara (biru berpinggir putih), dan tombol *re-center*.
- **Panel metrik mengambang (dark translucent)**:
  - **Durasi (`Waktu`)**: format `HH:MM:SS`
  - **Kecepatan (`km/j`)**: nilai utama paling besar di tengah
  - **Jarak (`km`)**: 2 angka desimal
  - **Cadence (`RPM`)**: dari sensor BLE CSC
  - **Rata-rata Kecepatan (`Avg km/j`)**
  - **Elevasi (`+m`)**
  - **Kemiringan Medan (`%`)**: rumus $\text{Grade (\%)} = \frac{\Delta \text{Elevasi}}{\Delta \text{Jarak Horizontal}} \times 100$ dengan indikator warna:
    - `≥ +7.0%`: oranye (tanjakan curam)
    - `+3.0% s/d +6.9%`: kuning (tanjakan sedang)
    - `≤ -2.0%`: hijau (turunan)
    - Datar: putih
- Grafik tren kecepatan & cadence (`fl_chart`) yang dapat dibuka/tutup di dalam panel.
- Tombol kontrol penuh di bagian bawah: **Mulai**, **Jeda**, **Lanjut**, dan **Simpan**.

### 4.2 Manajemen Sensor BLE (`SensorsView`)
- Memindai dan menghubungkan sensor BLE standar **Cycling Speed and Cadence (CSC)**:
  - Service UUID: `0x1816`
  - Measurement Characteristic UUID: `0x2A5B`
- Menampilkan nama perangkat, tipe sensor (Speed / Cadence / Combo), kekuatan sinyal (RSSI), dan level baterai.
- Pengaturan **ukuran keliling roda (mm)** (preset `700x23c`, `700x25c`, `700x28c`, `27.5" MTB`, `29" MTB`) untuk perhitungan kecepatan yang akurat dari putaran roda.

### 4.3 Riwayat Aktivitas (`HistoryView`)
- Ringkasan statistik: **Total Jarak**, **Jumlah Sesi**, **Rata-rata Kecepatan**.
- Grafik batang jarak mingguan (`fl_chart`).
- Daftar sesi tersimpan (judul, waktu, jarak, durasi, avg speed, avg cadence, elevasi).

### 4.4 Dukungan Background & Layar (Tahap Integrasi Android)
- *Foreground service* Android (`flutter_foreground_task`) agar perekaman GPS & koneksi BLE tidak dimatikan oleh sistem saat layar mati.
- *Wake lock* (`wakelock_plus`) agar layar tetap menyala saat mode *bike computer*.

## 5. Kebutuhan Non-Fungsional
- **Offline-first**: Tracking, kalkulasi sensor, peta cache dasar, dan penyimpanan riwayat bekerja tanpa ketergantungan akun cloud.
- **Responsif**: Mendukung layar HP (`≤ 600px`, `NavigationBar`) dan layar lebar/tablet/web (`> 600px`, `NavigationRail`).
- **Keterbacaan tinggi**: Tema gelap, angka *tabular figures* (`FontFeature.tabularFigures()`) agar angka tidak bergeser saat berubah tiap detik.
- **Akurasi sensor**: Menangani *rollover* counter 16-bit/32-bit pada protokol BLE CSC `0x2A5B` dan melakukan *smoothing* singkat untuk angka kemiringan (`grade %`) agar tidak loncat akibat noise GPS.

## 6. Di Luar Cakupan MVP (Rencana Lanjutan)
- Autentikasi akun, feed sosial, leaderboard, dan segmen ala Strava.
- Sensor *heart rate* (`0x180D`) dan *power meter* (`0x1818`).
- Export/import file `.gpx` / `.fit` dan sinkronisasi ke backend REST API.

## 7. Metrik Keberhasilan
- Aplikasi mampu membaca data `speed` dan `cadence` secara stabil (< 1 detik latensi update UI) dari minimal 1 sensor BLE CSC.
- Tracking berjalan konsisten di background Android minimal 60 menit tanpa kehilangan titik rute.
- `flutter analyze` bersih tanpa error atau warning.
