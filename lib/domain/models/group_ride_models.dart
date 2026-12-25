import 'dart:convert';

import 'package:latlong2/latlong.dart';

/// Status koneksi ke room Gowes Bareng (LiveKit).
enum GroupConnectionStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error;

  String get label => switch (this) {
    GroupConnectionStatus.disconnected => 'Terputus',
    GroupConnectionStatus.connecting => 'Menghubungkan...',
    GroupConnectionStatus.connected => 'Terhubung',
    GroupConnectionStatus.reconnecting => 'Menyambung ulang...',
    GroupConnectionStatus.error => 'Gagal Terhubung',
  };
}

/// Mode mikrofon saat gowes bareng.
enum GroupMicMode {
  muted,
  pushToTalk,
  openMic;

  String get label => switch (this) {
    GroupMicMode.muted => 'Mute',
    GroupMicMode.pushToTalk => 'Push-to-Talk',
    GroupMicMode.openMic => 'Open Mic',
  };
}

/// Informasi anggota lain (atau diri sendiri) di dalam room LiveKit.
class GroupParticipant {
  const GroupParticipant({
    required this.identity,
    required this.displayName,
    this.isLocal = false,
    this.isSpeaking = false,
    this.isMicEnabled = false,
    this.lastLocation,
    this.speedKmh = 0.0,
    this.cadenceRpm = 0,
    this.headingDeg,
    this.lastUpdatedAt,
  });

  final String identity;
  final String displayName;
  final bool isLocal;
  final bool isSpeaking;
  final bool isMicEnabled;
  final LatLng? lastLocation;
  final double speedKmh;
  final int cadenceRpm;
  final double? headingDeg;
  final DateTime? lastUpdatedAt;

  GroupParticipant copyWith({
    String? displayName,
    bool? isLocal,
    bool? isSpeaking,
    bool? isMicEnabled,
    LatLng? lastLocation,
    double? speedKmh,
    int? cadenceRpm,
    double? headingDeg,
    DateTime? lastUpdatedAt,
  }) {
    return GroupParticipant(
      identity: identity,
      displayName: displayName ?? this.displayName,
      isLocal: isLocal ?? this.isLocal,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      isMicEnabled: isMicEnabled ?? this.isMicEnabled,
      lastLocation: lastLocation ?? this.lastLocation,
      speedKmh: speedKmh ?? this.speedKmh,
      cadenceRpm: cadenceRpm ?? this.cadenceRpm,
      headingDeg: headingDeg ?? this.headingDeg,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
    );
  }
}

/// Paket JSON ringan untuk broadcast lokasi & metrik via LiveKit Data Channel.
class GroupLocationPacket {
  const GroupLocationPacket({
    required this.latitude,
    required this.longitude,
    required this.speedKmh,
    required this.cadenceRpm,
    this.headingDeg,
    required this.sentAtMs,
  });

  static const String topic = 'gowes_location';

  final double latitude;
  final double longitude;
  final double speedKmh;
  final int cadenceRpm;
  final double? headingDeg;
  final int sentAtMs;

  LatLng get latLng => LatLng(latitude, longitude);

  Map<String, dynamic> toJson() => {
    'type': topic,
    'lat': latitude,
    'lng': longitude,
    'speed': speedKmh,
    'cadence': cadenceRpm,
    if (headingDeg != null) 'heading': headingDeg,
    'ts': sentAtMs,
  };

  List<int> toBytes() => utf8.encode(jsonEncode(toJson()));

  static GroupLocationPacket? tryFromBytes(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['type'] != topic) return null;

      final lat = (decoded['lat'] as num?)?.toDouble();
      final lng = (decoded['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;

      return GroupLocationPacket(
        latitude: lat,
        longitude: lng,
        speedKmh: (decoded['speed'] as num?)?.toDouble() ?? 0.0,
        cadenceRpm: (decoded['cadence'] as num?)?.toInt() ?? 0,
        headingDeg: (decoded['heading'] as num?)?.toDouble(),
        sentAtMs:
            (decoded['ts'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Paket sinkronisasi musik bersama via LiveKit Data Channel (Timestamp Sync).
class MusicSyncCommand {
  const MusicSyncCommand({
    required this.trackId,
    required this.isPlaying,
    required this.positionMs,
    required this.sentAtMs,
    this.streamUrl,
  });

  static const String topic = 'gowes_music_sync';

  final String trackId;
  final bool isPlaying;
  final int positionMs;
  final int sentAtMs;
  final String? streamUrl;

  Map<String, dynamic> toJson() => {
    'type': topic,
    'trackId': trackId,
    'isPlaying': isPlaying,
    'positionMs': positionMs,
    'ts': sentAtMs,
    if (streamUrl != null && streamUrl!.isNotEmpty) 'streamUrl': streamUrl,
  };

  List<int> toBytes() => utf8.encode(jsonEncode(toJson()));

  static MusicSyncCommand? tryFromBytes(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['type'] != topic) return null;

      final trackId = decoded['trackId'] as String?;
      if (trackId == null || trackId.isEmpty) return null;

      final rawUrl = decoded['streamUrl'] as String?;

      return MusicSyncCommand(
        trackId: trackId,
        isPlaying: decoded['isPlaying'] as bool? ?? false,
        positionMs: (decoded['positionMs'] as num?)?.toInt() ?? 0,
        sentAtMs:
            (decoded['ts'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
        streamUrl: (rawUrl == null || rawUrl.trim().isEmpty)
            ? null
            : rawUrl.trim(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Snapshot state sesi Gowes Bareng.
class GroupRideState {
  const GroupRideState({
    this.status = GroupConnectionStatus.disconnected,
    this.roomName,
    this.micMode = GroupMicMode.pushToTalk,
    this.isMicEnabled = false,
    this.isDuckingAudio = false,
    this.isBroadcastingMusic = false,
    this.isUploadingMusic = false,
    this.sharedMusicTitle,
    this.sharedMusicUrl,
    this.remoteMusicBroadcaster,
    this.participants = const [],
    this.errorMessage,
  });

  final GroupConnectionStatus status;
  final String? roomName;
  final GroupMicMode micMode;
  final bool isMicEnabled;
  final bool isDuckingAudio;
  final bool isBroadcastingMusic;
  final bool isUploadingMusic;
  final String? sharedMusicTitle;
  final String? sharedMusicUrl;
  final String? remoteMusicBroadcaster;
  final List<GroupParticipant> participants;
  final String? errorMessage;

  bool get isConnected => status == GroupConnectionStatus.connected;

  List<GroupParticipant> get remoteParticipants =>
      participants.where((p) => !p.isLocal).toList(growable: false);

  bool get anyoneElseSpeaking =>
      participants.any((p) => !p.isLocal && p.isSpeaking);

  GroupRideState copyWith({
    GroupConnectionStatus? status,
    String? roomName,
    GroupMicMode? micMode,
    bool? isMicEnabled,
    bool? isDuckingAudio,
    bool? isBroadcastingMusic,
    bool? isUploadingMusic,
    String? sharedMusicTitle,
    String? sharedMusicUrl,
    String? remoteMusicBroadcaster,
    List<GroupParticipant>? participants,
    String? errorMessage,
    bool clearError = false,
    bool clearRoom = false,
    bool clearRemoteBroadcaster = false,
    bool clearSharedMusic = false,
  }) {
    return GroupRideState(
      status: status ?? this.status,
      roomName: clearRoom ? null : (roomName ?? this.roomName),
      micMode: micMode ?? this.micMode,
      isMicEnabled: isMicEnabled ?? this.isMicEnabled,
      isDuckingAudio: isDuckingAudio ?? this.isDuckingAudio,
      isBroadcastingMusic: isBroadcastingMusic ?? this.isBroadcastingMusic,
      isUploadingMusic: isUploadingMusic ?? this.isUploadingMusic,
      sharedMusicTitle: clearSharedMusic
          ? null
          : (sharedMusicTitle ?? this.sharedMusicTitle),
      sharedMusicUrl: clearSharedMusic
          ? null
          : (sharedMusicUrl ?? this.sharedMusicUrl),
      remoteMusicBroadcaster: clearRemoteBroadcaster
          ? null
          : (remoteMusicBroadcaster ?? this.remoteMusicBroadcaster),
      participants: participants ?? this.participants,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
