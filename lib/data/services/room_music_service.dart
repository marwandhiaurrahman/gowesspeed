import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Respons upload lagu sementara dari endpoint `server/room_music.php`.
class UploadedRoomMusic {
  const UploadedRoomMusic({
    required this.room,
    required this.title,
    required this.streamUrl,
    required this.sizeBytes,
    this.expiresAt,
  });

  final String room;
  final String title;
  final String streamUrl;
  final int sizeBytes;
  final DateTime? expiresAt;
}

/// Client HTTP untuk mengunggah dan menghapus file audio sementara per room
/// melalui endpoint `server/room_music.php` (satu folder dengan `livekit_token.php`).
class RoomMusicService {
  const RoomMusicService();

  /// Menurunkan URL `room_music.php` dari URL `livekit_token.php`.
  String resolveEndpointFromTokenServer(String tokenServerUrl) {
    final trimmed = tokenServerUrl.trim();
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return '';

    final segments = List<String>.from(uri.pathSegments);
    if (segments.isEmpty) {
      segments.add('room_music.php');
    } else if (segments.last.endsWith('.php')) {
      segments[segments.length - 1] = 'room_music.php';
    } else {
      segments.add('room_music.php');
    }

    return uri.replace(pathSegments: segments, query: null, fragment: null).toString();
  }

  Future<UploadedRoomMusic> uploadTrack({
    required String endpointUrl,
    required String roomName,
    required String title,
    String? filePath,
    Uint8List? bytes,
    String? fileName,
  }) async {
    final uri = Uri.tryParse(endpointUrl.trim());
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      throw const FormatException('URL server musik room tidak valid.');
    }

    final request = http.MultipartRequest('POST', uri)
      ..headers['ngrok-skip-browser-warning'] = 'true'
      ..fields['room'] = roomName.trim()
      ..fields['title'] = title.trim();

    if (bytes != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: (fileName == null || fileName.isEmpty) ? 'music.mp3' : fileName,
        ),
      );
    } else if (filePath != null && filePath.isNotEmpty) {
      final file = File(filePath);
      if (!await file.exists()) {
        throw const FileSystemException('File audio tidak ditemukan di perangkat.');
      }
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          filePath,
          filename: fileName,
        ),
      );
    } else {
      throw const FormatException('Data file audio kosong.');
    }

    final streamed = await request.send().timeout(const Duration(seconds: 60));
    final response = await http.Response.fromStream(streamed);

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
      final message = body['error'] as String? ?? 'Gagal mengunggah file musik.';
      throw Exception(message);
    }

    final streamUrl = (body['streamUrl'] as String?)?.trim() ?? '';
    if (streamUrl.isEmpty) {
      throw const FormatException('Respons server tidak mengandung streamUrl.');
    }

    final expiresAtSec = (body['expiresAt'] as num?)?.toInt();

    return UploadedRoomMusic(
      room: (body['room'] as String?) ?? roomName.trim(),
      title: (body['title'] as String?) ?? title.trim(),
      streamUrl: streamUrl,
      sizeBytes: (body['sizeBytes'] as num?)?.toInt() ?? 0,
      expiresAt: expiresAtSec != null
          ? DateTime.fromMillisecondsSinceEpoch(expiresAtSec * 1000)
          : null,
    );
  }

  Future<void> deleteRoomTrack({
    required String endpointUrl,
    required String roomName,
  }) async {
    final uri = Uri.tryParse(endpointUrl.trim());
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return;

    final deleteUri = uri.replace(
      queryParameters: {'room': roomName.trim()},
    );

    try {
      await http
          .delete(
            deleteUri,
            headers: const {'ngrok-skip-browser-warning': 'true'},
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Abaikan error hapus; file tetap otomatis kadaluarsa oleh TTL server.
    }
  }
}
