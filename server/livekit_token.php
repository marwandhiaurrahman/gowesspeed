<?php
declare(strict_types=1);

/**
 * GowesSpeed — LiveKit Access Token Generator (Pure PHP, tanpa Composer)
 *
 * Cara pakai:
 *   POST atau GET /server/livekit_token.php
 *   Parameter:
 *     - room (wajib)     : nama room, mis. "gowes-minggu"
 *     - name (wajib)     : nama panggilan, mis. "Andi"
 *     - identity (opsional): ID unik peserta (otomatis dibuat jika kosong)
 *
 * Respons JSON:
 *   {
 *     "url": "wss://....livekit.cloud",
 *     "token": "eyJ...",
 *     "room": "gowes-minggu",
 *     "identity": "andi-a1b2c3",
 *     "name": "Andi",
 *     "expiresAt": 1735160000
 *   }
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

function respondJson(int $status, array $payload): never
{
    http_response_code($status);
    echo json_encode($payload, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    exit;
}

function base64UrlEncode(string $data): string
{
    return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
}

function generateLiveKitJwt(
    string $apiKey,
    string $apiSecret,
    string $room,
    string $identity,
    string $name,
    int $ttlSeconds = 21600
): array {
    $now = time();
    $exp = $now + $ttlSeconds;

    $header = [
        'alg' => 'HS256',
        'typ' => 'JWT',
    ];

    $claims = [
        'iss' => $apiKey,
        'sub' => $identity,
        'name' => $name,
        'nbf' => $now - 5,
        'exp' => $exp,
        'video' => [
            'room' => $room,
            'roomJoin' => true,
            'canPublish' => true,
            'canSubscribe' => true,
            'canPublishData' => true,
        ],
    ];

    $encodedHeader = base64UrlEncode(json_encode($header, JSON_THROW_ON_ERROR));
    $encodedPayload = base64UrlEncode(json_encode($claims, JSON_THROW_ON_ERROR));
    $signingInput = $encodedHeader . '.' . $encodedPayload;
    $signature = hash_hmac('sha256', $signingInput, $apiSecret, true);

    return [
        'token' => $signingInput . '.' . base64UrlEncode($signature),
        'expiresAt' => $exp,
    ];
}

// 1. Muat konfigurasi dari config.php (jika ada) atau environment variable.
$config = [];
$configFile = __DIR__ . '/config.php';
if (is_file($configFile)) {
    $loaded = require $configFile;
    if (is_array($loaded)) {
        $config = $loaded;
    }
}

$liveKitUrl = trim((string) ($config['LIVEKIT_URL'] ?? getenv('LIVEKIT_URL') ?: ''));
$apiKey = trim((string) ($config['LIVEKIT_API_KEY'] ?? getenv('LIVEKIT_API_KEY') ?: ''));
$apiSecret = trim((string) ($config['LIVEKIT_API_SECRET'] ?? getenv('LIVEKIT_API_SECRET') ?: ''));
$ttlSeconds = (int) ($config['TOKEN_TTL_SECONDS'] ?? 21600); // default 6 jam

if ($liveKitUrl === '' || $apiKey === '' || $apiSecret === '') {
    respondJson(500, [
        'error' => 'Konfigurasi LiveKit belum lengkap. Salin server/config.example.php menjadi server/config.php lalu isi LIVEKIT_URL, LIVEKIT_API_KEY, dan LIVEKIT_API_SECRET.',
    ]);
}

// 2. Baca input dari JSON body (POST) atau query string (GET).
$input = $_GET;
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $rawBody = file_get_contents('php://input');
    if (is_string($rawBody) && trim($rawBody) !== '') {
        $decoded = json_decode($rawBody, true);
        if (is_array($decoded)) {
            $input = array_merge($input, $decoded);
        }
    }
    if (!empty($_POST)) {
        $input = array_merge($input, $_POST);
    }
}

$room = trim((string) ($input['room'] ?? ''));
$name = trim((string) ($input['name'] ?? ''));
$identity = trim((string) ($input['identity'] ?? ''));

if ($room === '' || $name === '') {
    respondJson(400, [
        'error' => 'Parameter "room" dan "name" wajib diisi.',
    ]);
}

// Batasi karakter agar nama room rapi & aman.
$safeRoom = preg_replace('/[^a-zA-Z0-9_-]/', '-', $room) ?? $room;
$safeRoom = trim(preg_replace('/-+/', '-', $safeRoom) ?? $safeRoom, '-');
if ($safeRoom === '') {
    respondJson(400, [
        'error' => 'Nama room tidak valid.',
    ]);
}

if ($identity === '') {
    $slug = strtolower(preg_replace('/[^a-zA-Z0-9]+/', '-', $name) ?? 'rider');
    $slug = trim($slug, '-');
    if ($slug === '') {
        $slug = 'rider';
    }
    $identity = substr($slug, 0, 24) . '-' . bin2hex(random_bytes(3));
}

try {
    $jwt = generateLiveKitJwt(
        apiKey: $apiKey,
        apiSecret: $apiSecret,
        room: $safeRoom,
        identity: $identity,
        name: $name,
        ttlSeconds: max(300, $ttlSeconds),
    );
} catch (Throwable $e) {
    respondJson(500, [
        'error' => 'Gagal membuat token LiveKit: ' . $e->getMessage(),
    ]);
}

respondJson(200, [
    'url' => $liveKitUrl,
    'token' => $jwt['token'],
    'room' => $safeRoom,
    'identity' => $identity,
    'name' => $name,
    'expiresAt' => $jwt['expiresAt'],
]);
