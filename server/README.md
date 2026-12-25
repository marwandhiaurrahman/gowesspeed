# LiveKit Token Generator (PHP)

Endpoint sederhana tanpa Composer untuk membuat Access Token JWT LiveKit otomatis, sehingga pengguna di aplikasi GowesSpeed cukup mengisi **Nama Room** dan **Nama Panggilan**.

## 1. Setup Cepat di Laragon
1. Salin `server/config.example.php` menjadi `server/config.php`.
2. Isi 3 nilai dari dashboard **LiveKit Cloud → Manage API keys**:
   - `LIVEKIT_URL` (`wss://....livekit.cloud`)
   - `LIVEKIT_API_KEY`
   - `LIVEKIT_API_SECRET`
3. Pastikan Laragon aktif, lalu tes di browser:
   ```
   http://gowesspeed.test/server/livekit_token.php?room=gowes-pagi&name=Andi
   ```
   atau menggunakan built-in PHP server:
   ```bash
   php -S 0.0.0.0:8080 -t server
   ```
   lalu akses:
   ```
   http://localhost:8080/livekit_token.php?room=gowes-pagi&name=Andi
   ```

## 2. Akses dari HP Android
- **Satu Wi-Fi dengan laptop:** gunakan IP lokal laptop (cek dengan `ipconfig`), contoh:
  `http://192.168.1.10/gowesspeed/server/livekit_token.php`
  *(atau jika pakai `php -S 0.0.0.0:8080 -t server` → `http://192.168.1.10:8080/livekit_token.php`).*
- **Di luar rumah (pakai paket data saat gowes):** deploy file `livekit_token.php` + `config.php` ke hosting PHP / VPS ber-HTTPS (atau sementara pakai Cloudflare Tunnel / ngrok untuk testing).

## 3. Format Request & Response
**Request (`POST` JSON atau `GET` query):**
```json
{
  "room": "gowes-minggu",
  "name": "Budi"
}
```

**Response (`200 OK`):**
```json
{
  "url": "wss://nama-project.livekit.cloud",
  "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
  "room": "gowes-minggu",
  "identity": "budi-a1b2c3",
  "name": "Budi",
  "expiresAt": 1735160000
}
```
