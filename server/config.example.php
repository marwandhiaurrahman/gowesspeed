<?php
/**
 * Salin file ini menjadi `config.php` di folder yang sama (`server/config.php`).
 * JANGAN commit `config.php` ke Git karena berisi LIVEKIT_API_SECRET!
 */
return [
    'LIVEKIT_URL' => 'wss://GANTI-DENGAN-URL-PROJECT.livekit.cloud',
    'LIVEKIT_API_KEY' => 'API_KEY_KAMU',
    'LIVEKIT_API_SECRET' => 'API_SECRET_KAMU',
    // Masa berlaku token dalam detik (21600 = 6 jam).
    'TOKEN_TTL_SECONDS' => 21600,
];
