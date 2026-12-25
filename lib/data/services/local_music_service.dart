import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/music_models.dart';

/// Service untuk memilih 1 folder lagu lokal menggunakan Storage Access Framework
/// (SAF) di Android tanpa perlu izin penyimpanan manual di Pengaturan Aplikasi.
class LocalMusicService {
  const LocalMusicService();

  static const MethodChannel _androidMusicChannel =
      MethodChannel('com.example.gowesspeed/local_music');

  static const String _savedFolderFileName = 'gowesspeed_music_folder.txt';

  static const Set<String> supportedExtensions = {
    '.mp3',
    '.m4a',
    '.aac',
    '.wav',
    '.ogg',
    '.flac',
    '.opus',
    '.wma',
  };

  bool get isSupportedPlatform => !kIsWeb;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Membuka dialog sistem untuk memilih 1 folder lagu.
  ///
  /// Di Android mengembalikan `content://` tree URI (SAF), di platform desktop
  /// mengembalikan path direktori biasa.
  Future<String?> pickFolder() async {
    if (!isSupportedPlatform) return null;

    if (_isAndroid) {
      final uri = await FilePicker.pickDirectory(
        dialogTitle: 'Pilih Folder Lagu Gowes',
      );
      return uri?.toString();
    }

    final uri = await FilePicker.pickDirectory(
      dialogTitle: 'Pilih Folder Lagu Gowes',
    );
    if (uri == null) return null;
    return uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
  }

  /// Menampilkan nama folder yang ramah dibaca dari `content://` URI atau path.
  String displayFolderName(String folderLocation) {
    if (folderLocation.startsWith('content://')) {
      final decoded = Uri.decodeFull(folderLocation);
      final colonIdx = decoded.lastIndexOf(':');
      if (colonIdx >= 0 && colonIdx + 1 < decoded.length) {
        final relative = decoded.substring(colonIdx + 1);
        final last = p.basename(relative);
        if (last.isNotEmpty) return last;
        return relative;
      }
      final parsed = Uri.tryParse(folderLocation);
      if (parsed != null && parsed.pathSegments.isNotEmpty) {
        return Uri.decodeComponent(parsed.pathSegments.last);
      }
      return 'Folder Lagu';
    }

    final name = p.basename(folderLocation);
    return name.isEmpty ? folderLocation : name;
  }

  /// Menampilkan subtitle path folder yang rapi.
  String displayFolderSubtitle(String folderLocation) {
    if (folderLocation.startsWith('content://')) {
      final decoded = Uri.decodeFull(folderLocation);
      final colonIdx = decoded.lastIndexOf(':');
      if (colonIdx >= 0 && colonIdx + 1 < decoded.length) {
        return decoded.substring(colonIdx + 1);
      }
      return 'Folder yang diizinkan Android';
    }
    return folderLocation;
  }

  /// Memindai file audio langsung di dalam [folderLocation] (1 folder).
  Future<List<AudioTrack>> scanFolder(String folderLocation) async {
    if (!isSupportedPlatform) return const [];

    if (_isAndroid && folderLocation.startsWith('content://')) {
      return _scanAndroidSafFolder(folderLocation);
    }

    return _scanFileSystemFolder(folderLocation);
  }

  Future<List<AudioTrack>> _scanAndroidSafFolder(String treeUri) async {
    final raw = await _androidMusicChannel.invokeMethod<List<Object?>>(
      'listAudioFiles',
      <String, Object?>{'treeUri': treeUri},
    );

    final tracks = <AudioTrack>[];
    for (final item in raw ?? const <Object?>[]) {
      if (item is! Map) continue;
      final uri = item['uri'] as String? ?? '';
      final fileName = item['name'] as String? ?? '';
      final ext = (item['extension'] as String? ?? 'AUDIO').toUpperCase();
      final sizeRaw = item['sizeBytes'];
      final sizeBytes = sizeRaw is int
          ? sizeRaw
          : sizeRaw is num
              ? sizeRaw.toInt()
              : 0;

      if (uri.isEmpty || fileName.isEmpty) continue;

      final title = p.basenameWithoutExtension(fileName).replaceAll('_', ' ').trim();
      tracks.add(
        AudioTrack(
          path: uri,
          title: title.isEmpty ? fileName : title,
          fileName: fileName,
          extension: ext,
          sizeBytes: sizeBytes,
        ),
      );
    }

    tracks.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return tracks;
  }

  Future<List<AudioTrack>> _scanFileSystemFolder(String folderPath) async {
    final dir = Directory(folderPath);
    if (!await dir.exists()) {
      throw const FileSystemException(
        'Folder tidak ditemukan atau sudah dipindahkan.',
      );
    }

    final tracks = <AudioTrack>[];

    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;

      final ext = p.extension(entity.path).toLowerCase();
      if (!supportedExtensions.contains(ext)) continue;

      final fileName = p.basename(entity.path);
      final title =
          p.basenameWithoutExtension(entity.path).replaceAll('_', ' ').trim();
      final stat = await entity.stat();

      tracks.add(
        AudioTrack(
          path: entity.path,
          title: title.isEmpty ? fileName : title,
          fileName: fileName,
          extension: ext.replaceFirst('.', '').toUpperCase(),
          sizeBytes: stat.size,
        ),
      );
    }

    tracks.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return tracks;
  }

  /// Menyimpan lokasi folder musik terakhir ke direktori data aplikasi.
  Future<void> saveLastFolderPath(String? folderLocation) async {
    if (!isSupportedPlatform) return;

    final file = await _getConfigFile();
    if (folderLocation == null || folderLocation.trim().isEmpty) {
      if (await file.exists()) {
        await file.delete();
      }
      return;
    }

    await file.writeAsString(folderLocation.trim(), flush: true);
  }

  /// Memuat lokasi folder musik terakhir yang pernah dipilih pengguna.
  Future<String?> loadLastFolderPath() async {
    if (!isSupportedPlatform) return null;

    try {
      final file = await _getConfigFile();
      if (!await file.exists()) return null;
      final saved = (await file.readAsString()).trim();
      return saved.isEmpty ? null : saved;
    } catch (_) {
      return null;
    }
  }

  /// Menyiapkan file lokal yang dapat diunggah melalui HTTP MultipartRequest.
  /// Di Android, `content://` URI disalin sementara ke `cacheDir`.
  Future<({String path, bool isTemp})> prepareUploadableFile(
    AudioTrack track,
  ) async {
    if (!track.path.startsWith('content://')) {
      return (path: track.path, isTemp: false);
    }

    final tempPath = await _androidMusicChannel.invokeMethod<String>(
      'copyAudioToTempFile',
      <String, dynamic>{
        'uri': track.path,
        'fileName': track.fileName,
      },
    );
    if (tempPath == null || tempPath.isEmpty) {
      throw const FileSystemException('Gagal menyalin file audio sementara.');
    }
    return (path: tempPath, isTemp: true);
  }

  Future<File> _getConfigFile() async {
    final baseDir = await getDatabasesPath();
    final dir = Directory(baseDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File(p.join(baseDir, _savedFolderFileName));
  }
}
