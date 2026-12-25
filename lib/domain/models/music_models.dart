/// Representasi satu file lagu lokal di dalam folder smartphone.
class AudioTrack {
  const AudioTrack({
    required this.path,
    required this.title,
    required this.fileName,
    required this.extension,
    required this.sizeBytes,
  });

  final String path;
  final String title;
  final String fileName;
  final String extension;
  final int sizeBytes;

  String get formattedSize {
    final mb = sizeBytes / (1024 * 1024);
    if (mb >= 1) {
      return '${mb.toStringAsFixed(1)} MB';
    }
    final kb = sizeBytes / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }
}

/// Mode pengulangan pemutar musik lokal.
enum MusicRepeatMode {
  off,
  all,
  one,
}
