import 'dart:convert';

import 'package:http/http.dart' as http;

/// Respons token akses dari endpoint PHP `server/livekit_token.php`.
class LiveKitTokenResponse {
  const LiveKitTokenResponse({
    required this.url,
    required this.token,
    required this.room,
    required this.identity,
    required this.name,
  });

  final String url;
  final String token;
  final String room;
  final String identity;
  final String name;
}

/// Client HTTP ringan untuk mengambil Access Token LiveKit otomatis
/// tanpa menyimpan API Secret di aplikasi Flutter.
class LiveKitTokenService {
  const LiveKitTokenService();

  Future<LiveKitTokenResponse> fetchToken({
    required String endpointUrl,
    required String roomName,
    required String displayName,
  }) async {
    final uri = Uri.tryParse(endpointUrl.trim());
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      throw const FormatException(
        'URL Token Server tidak valid. Contoh: http://192.168.1.10/gowesspeed/server/livekit_token.php',
      );
    }

    final response = await http
        .post(
          uri,
          headers: const {
            'Content-Type': 'application/json',
            'ngrok-skip-browser-warning': 'true',
          },
          body: jsonEncode({
            'room': roomName.trim(),
            'name': displayName.trim(),
          }),
        )
        .timeout(const Duration(seconds: 12));

    Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Respons server bukan JSON yang valid.');
      }
      body = decoded;
    } catch (_) {
      throw FormatException(
        'Respons server tidak valid (HTTP ${response.statusCode}).',
      );
    }

    if (response.statusCode != 200) {
      final message = body['error'] as String? ?? 'Gagal mengambil token.';
      throw Exception(message);
    }

    final wsUrl = (body['url'] as String?)?.trim() ?? '';
    final token = (body['token'] as String?)?.trim() ?? '';
    if (wsUrl.isEmpty || token.isEmpty) {
      throw const FormatException(
        'Respons server tidak mengandung url/token LiveKit.',
      );
    }

    return LiveKitTokenResponse(
      url: wsUrl,
      token: token,
      room: (body['room'] as String?) ?? roomName.trim(),
      identity: (body['identity'] as String?) ?? '',
      name: (body['name'] as String?) ?? displayName.trim(),
    );
  }
}
