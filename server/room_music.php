<?php
declare(strict_types=1);

/**
 * GowesSpeed — Temporary Room Music Share Endpoint (Pure PHP)
 *
 * Menyimpan file audio sementara per room agar semua anggota di room LiveKit
 * bisa memutar lagu yang sama via URL (just_audio) + sinkronisasi timestamp.
 * File otomatis dibersihkan jika lebih tua dari TTL (default 3 jam).
 *
 * Endpoints:
 *   POST   /server/room_music.php          (multipart/form-data: room, file, title?)
 *   GET    /server/room_music.php?room=... (info lagu aktif room)
 *   GET    /server/room_music.php?room=...&file=... (stream/download audio dengan Range)
 *   DELETE /server/room_music.php?room=... (hapus file audio sementara milik room)
 */

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization, ngrok-skip-browser-warning');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

const MAX_FILE_BYTES = 25 * 1024 * 1024; // 25 MB
const FILE_TTL_SECONDS = 3 * 60 * 60;    // 3 jam
const ALLOWED_EXTENSIONS = ['mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'opus'];

const MIME_BY_EXT = [
    'mp3' => 'audio/mpeg',
    'm4a' => 'audio/mp4',
    'aac' => 'audio/aac',
    'wav' => 'audio/wav',
    'ogg' => 'audio/ogg',
    'flac' => 'audio/flac',
    'opus' => 'audio/opus',
];

function respondJson(int $status, array $payload): never
{
    header('Content-Type: application/json; charset=utf-8');
    http_response_code($status);
    echo json_encode($payload, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    exit;
}

function sanitizeRoom(string $raw): string
{
    $cleaned = strtolower(trim($raw));
    $cleaned = preg_replace('/[^a-z0-9_-]+/', '-', $cleaned) ?? '';
    return trim($cleaned, '-_');
}

function sanitizeFileName(string $raw): string
{
    $base = basename($raw);
    return preg_replace('/[^a-zA-Z0-9._-]+/', '_', $base) ?? '';
}

function getStorageDir(): string
{
    $dir = __DIR__ . '/uploads/room_music';
    if (!is_dir($dir)) {
        @mkdir($dir, 0775, true);
    }
    return $dir;
}

function cleanupExpiredFiles(string $dir): void
{
    $now = time();
    $items = @scandir($dir);
    if (!is_array($items)) {
        return;
    }
    foreach ($items as $item) {
        if ($item === '.' || $item === '..') {
            continue;
        }
        $path = $dir . '/' . $item;
        if (!is_file($path)) {
            continue;
        }
        $mtime = @filemtime($path);
        if ($mtime !== false && ($now - $mtime) > FILE_TTL_SECONDS) {
            @unlink($path);
        }
    }
}

function removeRoomFiles(string $dir, string $room): void
{
    $prefix = $room . '__';
    $items = @scandir($dir);
    if (!is_array($items)) {
        return;
    }
    foreach ($items as $item) {
        if (str_starts_with($item, $prefix)) {
            @unlink($dir . '/' . $item);
        }
    }
}

function buildPublicBaseUrl(): string
{
    $forwardedProto = $_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '';
    $isHttps = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off')
        || strtolower($forwardedProto) === 'https';
    $scheme = $isHttps ? 'https' : 'http';
    $host = $_SERVER['HTTP_X_FORWARDED_HOST'] ?? ($_SERVER['HTTP_HOST'] ?? 'localhost');
    $script = $_SERVER['SCRIPT_NAME'] ?? '/server/room_music.php';
    return $scheme . '://' . $host . $script;
}

function streamAudioFile(string $filePath, string $ext): never
{
    if (!is_file($filePath)) {
        respondJson(404, ['error' => 'File audio tidak ditemukan atau sudah kedaluwarsa.']);
    }

    $size = filesize($filePath);
    if ($size === false) {
        respondJson(500, ['error' => 'Gagal membaca ukuran file audio.']);
    }

    $mime = MIME_BY_EXT[$ext] ?? 'application/octet-stream';
    header('Content-Type: ' . $mime);
    header('Accept-Ranges: bytes');
    header('Cache-Control: no-store');

    $start = 0;
    $end = $size - 1;
    $range = $_SERVER['HTTP_RANGE'] ?? '';

    if ($range !== '' && preg_match('/bytes=(\d*)-(\d*)/i', $range, $matches)) {
        if ($matches[1] !== '') {
            $start = (int) $matches[1];
        }
        if ($matches[2] !== '') {
            $end = (int) $matches[2];
        }
        if ($start > $end || $start >= $size) {
            header("Content-Range: bytes */$size");
            http_response_code(416);
            exit;
        }
        $end = min($end, $size - 1);
        http_response_code(206);
        header("Content-Range: bytes $start-$end/$size");
    } else {
        http_response_code(200);
    }

    $length = $end - $start + 1;
    header('Content-Length: ' . $length);

    while (ob_get_level() > 0) {
        @ob_end_clean();
    }

    $handle = fopen($filePath, 'rb');
    if ($handle === false) {
        http_response_code(500);
        exit;
    }

    fseek($handle, $start);
    $remaining = $length;
    while ($remaining > 0 && !feof($handle)) {
        $chunkSize = min(65536, $remaining);
        $buffer = fread($handle, $chunkSize);
        if ($buffer === false) {
            break;
        }
        echo $buffer;
        flush();
        $remaining -= strlen($buffer);
    }
    fclose($handle);
    exit;
}

$storageDir = getStorageDir();
cleanupExpiredFiles($storageDir);

$method = $_SERVER['REQUEST_METHOD'];

// --- GET: Stream file atau cek metadata lagu room ---
if ($method === 'GET') {
    $room = sanitizeRoom((string) ($_GET['room'] ?? ''));
    if ($room === '') {
        respondJson(400, ['error' => 'Parameter room wajib diisi.']);
    }

    $fileParam = sanitizeFileName((string) ($_GET['file'] ?? ''));
    if ($fileParam !== '') {
        if (!str_starts_with($fileParam, $room . '__')) {
            respondJson(403, ['error' => 'Akses file tidak diizinkan untuk room ini.']);
        }
        $ext = strtolower(pathinfo($fileParam, PATHINFO_EXTENSION));
        if (!in_array($ext, ALLOWED_EXTENSIONS, true)) {
            respondJson(400, ['error' => 'Format file tidak didukung.']);
        }
        streamAudioFile($storageDir . '/' . $fileParam, $ext);
    }

    $metaPath = $storageDir . '/' . $room . '__meta.json';
    if (!is_file($metaPath)) {
        respondJson(200, ['room' => $room, 'track' => null]);
    }
    $meta = json_decode((string) file_get_contents($metaPath), true);
    respondJson(200, [
        'room' => $room,
        'track' => is_array($meta) ? $meta : null,
    ]);
}

// --- DELETE: Hapus file sementara milik room ---
if ($method === 'DELETE') {
    $room = sanitizeRoom((string) ($_GET['room'] ?? ''));
    if ($room === '') {
        respondJson(400, ['error' => 'Parameter room wajib diisi.']);
    }
    removeRoomFiles($storageDir, $room);
    respondJson(200, ['room' => $room, 'deleted' => true]);
}

// --- POST: Upload file MP3/audio sementara untuk room ---
if ($method === 'POST') {
    $room = sanitizeRoom((string) ($_POST['room'] ?? ''));
    if ($room === '') {
        respondJson(400, ['error' => 'Parameter room wajib diisi.']);
    }

    if (!isset($_FILES['file']) || !is_array($_FILES['file'])) {
        respondJson(400, ['error' => 'File audio wajib diunggah (field "file").']);
    }

    $file = $_FILES['file'];
    $errorCode = (int) ($file['error'] ?? UPLOAD_ERR_NO_FILE);
    if ($errorCode !== UPLOAD_ERR_OK) {
        $msg = match ($errorCode) {
            UPLOAD_ERR_INI_SIZE, UPLOAD_ERR_FORM_SIZE => 'Ukuran file melebihi batas server PHP (upload_max_filesize).',
            UPLOAD_ERR_PARTIAL => 'File hanya terunggah sebagian. Coba lagi.',
            UPLOAD_ERR_NO_FILE => 'Tidak ada file yang dipilih.',
            default => 'Gagal menerima file upload (kode ' . $errorCode . ').',
        };
        respondJson(400, ['error' => $msg]);
    }

    $size = (int) ($file['size'] ?? 0);
    if ($size <= 0 || $size > MAX_FILE_BYTES) {
        respondJson(400, ['error' => 'Ukuran file harus antara 1 byte hingga 25 MB.']);
    }

    $originalName = (string) ($file['name'] ?? 'audio.mp3');
    $ext = strtolower(pathinfo($originalName, PATHINFO_EXTENSION));
    if (!in_array($ext, ALLOWED_EXTENSIONS, true)) {
        respondJson(400, ['error' => 'Format tidak didukung. Gunakan MP3, M4A, AAC, WAV, OGG, FLAC, atau OPUS.']);
    }

    $tmpPath = (string) ($file['tmp_name'] ?? '');
    if ($tmpPath === '' || !is_uploaded_file($tmpPath)) {
        respondJson(400, ['error' => 'Upload tidak valid.']);
    }

    // Hapus file lama di room ini agar hemat ruang server.
    removeRoomFiles($storageDir, $room);

    $token = bin2hex(random_bytes(6));
    $storedName = $room . '__' . $token . '.' . $ext;
    $destPath = $storageDir . '/' . $storedName;

    if (!move_uploaded_file($tmpPath, $destPath)) {
        respondJson(500, ['error' => 'Gagal menyimpan file audio di server.']);
    }

    $rawTitle = trim((string) ($_POST['title'] ?? ''));
    $title = $rawTitle !== ''
        ? $rawTitle
        : pathinfo($originalName, PATHINFO_FILENAME);

    $baseUrl = buildPublicBaseUrl();
    $streamUrl = $baseUrl . '?room=' . rawurlencode($room) . '&file=' . rawurlencode($storedName);
    $expiresAt = time() + FILE_TTL_SECONDS;

    $meta = [
        'room' => $room,
        'title' => $title,
        'fileName' => $storedName,
        'sizeBytes' => $size,
        'streamUrl' => $streamUrl,
        'uploadedAt' => time(),
        'expiresAt' => $expiresAt,
    ];

    @file_put_contents(
        $storageDir . '/' . $room . '__meta.json',
        json_encode($meta, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE)
    );

    respondJson(200, $meta);
}

respondJson(405, ['error' => 'Metode HTTP tidak didukung.']);
