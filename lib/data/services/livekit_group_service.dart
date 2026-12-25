import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../domain/models/group_ride_models.dart';
import 'ride_foreground_service.dart';

/// Service wrapper di atas SDK `livekit_client` untuk fitur Gowes Bareng:
/// - Voice chat grup (SFU)
/// - Broadcast & terima lokasi teman via Data Channel
/// - Sinkronisasi musik bersama via Data Channel
class LiveKitGroupService {
  LiveKitGroupService({this._foregroundService});

  final RideForegroundService? _foregroundService;
  Room? _room;
  EventsListener<RoomEvent>? _listener;
  LocalTrackPublication<LocalAudioTrack>? _musicBroadcastPub;
  LocalAudioTrack? _musicBroadcastTrack;
  bool _isStartingBroadcast = false;

  final _connectionStatusController =
      StreamController<GroupConnectionStatus>.broadcast();
  final _participantsController =
      StreamController<List<GroupParticipant>>.broadcast();
  final _locationPacketController =
      StreamController<({String senderIdentity, GroupLocationPacket packet})>.broadcast();
  final _musicSyncController =
      StreamController<({String senderIdentity, MusicSyncCommand command})>.broadcast();
  final _musicBroadcastStateController =
      StreamController<({bool isLocalBroadcasting, String? remoteBroadcaster})>.broadcast();
  final _errorController = StreamController<String>.broadcast();

  Stream<GroupConnectionStatus> get connectionStatusStream =>
      _connectionStatusController.stream;
  Stream<List<GroupParticipant>> get participantsStream =>
      _participantsController.stream;
  Stream<({String senderIdentity, GroupLocationPacket packet})>
  get locationPacketStream => _locationPacketController.stream;
  Stream<({String senderIdentity, MusicSyncCommand command})>
  get musicSyncStream => _musicSyncController.stream;
  Stream<({bool isLocalBroadcasting, String? remoteBroadcaster})>
  get musicBroadcastStateStream => _musicBroadcastStateController.stream;
  Stream<String> get errorStream => _errorController.stream;

  bool get isBroadcastingMusic => _musicBroadcastPub != null;

  bool get isConnected =>
      _room != null && _room!.connectionState == ConnectionState.connected;

  String? get roomName => _room?.name;

  final Map<String, GroupLocationPacket> _lastLocations = {};

  /// Menghubungkan ke room LiveKit menggunakan WebSocket URL dan access token.
  Future<void> connect({
    required String url,
    required String token,
    bool enableMicOnJoin = false,
  }) async {
    await disconnect();

    _connectionStatusController.add(GroupConnectionStatus.connecting);

    try {
      await _configureAudioForMusicCoexistence();

      final room = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultAudioCaptureOptions: AudioCaptureOptions(
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true,
          ),
          defaultAudioPublishOptions: AudioPublishOptions(
            dtx: true,
            red: true,
          ),
        ),
      );

      _room = room;
      final listener = room.createListener();
      _listener = listener;
      _bindRoomEvents(listener);

      await room.connect(url.trim(), token.trim());

      if (enableMicOnJoin) {
        await room.localParticipant?.setMicrophoneEnabled(true);
      }

      _connectionStatusController.add(GroupConnectionStatus.connected);
      _emitParticipants();
    } catch (e) {
      _errorController.add('Gagal terhubung ke LiveKit: $e');
      _connectionStatusController.add(GroupConnectionStatus.error);
      await disconnect(emitDisconnected: false);
      rethrow;
    }
  }

  /// Mengaktifkan atau menonaktifkan mikrofon lokal.
  Future<void> setMicrophoneEnabled(bool enabled) async {
    final local = _room?.localParticipant;
    if (local == null) return;
    await local.setMicrophoneEnabled(enabled);
    _emitParticipants();
  }

  /// Memulai siaran audio musik/perangkat (audio-only) lewat track LiveKit.
  /// Di Android 10+ dan browser Web, sistem akan meminta izin capture audio.
  Future<bool> startMusicBroadcast() async {
    final local = _room?.localParticipant;
    if (local == null || !isConnected) {
      _errorController.add('Harus terhubung ke room sebelum menyiarkan musik.');
      return false;
    }

    if (_musicBroadcastPub != null || _isStartingBroadcast) {
      return _musicBroadcastPub != null;
    }

    _isStartingBroadcast = true;
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    try {
      // Android 14+ / 16 (API 34+): user harus menyetujui izin MediaProjection
      // lebih dulu, lalu foreground service bertipe `mediaProjection` wajib
      // berjalan sebelum `getMediaProjection()` dipanggil.
      if (isAndroid) {
        // ignore: experimental_member_use
        final granted = await Hardware.instance.requestCapturePermission();
        if (!granted) {
          _errorController.add(
            'Izin berbagi audio perangkat ditolak. Aktifkan izin saat dialog muncul.',
          );
          return false;
        }
        await _foregroundService?.setMediaProjectionActive(true);
      }

      final tracks = await LocalVideoTrack.createScreenShareTracksWithAudio(
        const ScreenShareCaptureOptions(captureScreenAudio: true),
      );

      LocalAudioTrack? capturedAudio;
      for (final track in tracks) {
        if (track is LocalAudioTrack && capturedAudio == null) {
          capturedAudio = track;
        } else {
          // Audio-only: tutup track video layar agar hemat kuota & baterai.
          try {
            await track.stop();
          } catch (_) {}
          try {
            await track.dispose();
          } catch (_) {}
        }
      }

      if (capturedAudio == null) {
        await _foregroundService?.setMediaProjectionActive(false);
        _errorController.add(
          'Audio perangkat tidak berhasil ditangkap. Pastikan izin "Share audio" diaktifkan (Android 10+ / tab audio browser).',
        );
        return false;
      }

      _musicBroadcastTrack = capturedAudio;
      _musicBroadcastPub = await local.publishAudioTrack(
        capturedAudio,
        publishOptions: const AudioPublishOptions(
          name: 'gowes_music_broadcast',
          dtx: true,
          red: true,
        ),
      );

      _emitMusicBroadcastState();
      return true;
    } catch (e) {
      _errorController.add('Gagal menyiarkan audio musik: $e');
      await stopMusicBroadcast();
      return false;
    } finally {
      _isStartingBroadcast = false;
    }
  }

  /// Menghentikan siaran audio musik lokal dan melepas track LiveKit.
  Future<void> stopMusicBroadcast() async {
    final local = _room?.localParticipant;
    final pub = _musicBroadcastPub;
    final track = _musicBroadcastTrack;
    _musicBroadcastPub = null;
    _musicBroadcastTrack = null;

    if (local != null && pub != null) {
      try {
        await local.removePublishedTrack(pub.sid);
      } catch (_) {}
    }

    if (track != null) {
      try {
        await track.stop();
      } catch (_) {}
      try {
        await track.dispose();
      } catch (_) {}
    }

    await _foregroundService?.setMediaProjectionActive(false);
    _emitMusicBroadcastState();
  }

  /// Mengirim posisi GPS & metrik saat ini ke seluruh anggota room.
  Future<void> broadcastLocation(GroupLocationPacket packet) async {
    final local = _room?.localParticipant;
    if (local == null || !isConnected) return;

    await local.publishData(
      packet.toBytes(),
      reliable: false,
      topic: GroupLocationPacket.topic,
    );
  }

  /// Mengirim perintah sinkronisasi musik (play/pause/posisi) ke room.
  Future<void> broadcastMusicSync(MusicSyncCommand command) async {
    final local = _room?.localParticipant;
    if (local == null || !isConnected) return;

    await local.publishData(
      command.toBytes(),
      reliable: true,
      topic: MusicSyncCommand.topic,
    );
  }

  /// Memutuskan koneksi dari room aktif dan membersihkan resource.
  Future<void> disconnect({bool emitDisconnected = true}) async {
    await stopMusicBroadcast();
    await _listener?.dispose();
    _listener = null;

    final room = _room;
    _room = null;
    _lastLocations.clear();

    if (room != null) {
      try {
        await room.disconnect();
      } catch (_) {}
      try {
        await room.dispose();
      } catch (_) {}
    }

    if (emitDisconnected) {
      await _releaseAudioSession();
      _connectionStatusController.add(GroupConnectionStatus.disconnected);
      _participantsController.add(const []);
    }
  }

  /// Menyesuaikan audio session LiveKit di Android agar tidak merebut fokus
  /// audio eksklusif dari `just_audio` dan tidak mengarahkan suara ke earpiece
  /// sehingga musik lokal tetap terdengar jelas selama voice chat.
  Future<void> _configureAudioForMusicCoexistence() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      // ignore: experimental_member_use
      await AudioManager.instance.setAudioSessionOptions(
        // ignore: experimental_member_use
        const AudioSessionOptions.communication(
          // ignore: experimental_member_use
          android: AndroidAudioSessionConfiguration(
            // ignore: experimental_member_use
            audioMode: AndroidAudioMode.inCommunication,
            manageAudioFocus: false,
            // ignore: experimental_member_use
            streamType: AndroidAudioStreamType.music,
            // ignore: experimental_member_use
            usageType: AndroidAudioAttributesUsageType.media,
            // ignore: experimental_member_use
            contentType: AndroidAudioAttributesContentType.music,
            forceAudioRouting: false,
          ),
        ),
      );
      await AudioManager.instance.setSpeakerOutputPreferred(true);
    } catch (_) {
      // Abaikan jika perangkat tidak mendukung penyesuaian audio session ini.
    }
  }

  Future<void> _releaseAudioSession() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      // ignore: experimental_member_use
      await AudioManager.instance.deactivateAudioSession();
    } catch (_) {}
  }

  void _bindRoomEvents(EventsListener<RoomEvent> listener) {
    listener
      ..on<RoomDisconnectedEvent>((_) {
        _lastLocations.clear();
        _connectionStatusController.add(GroupConnectionStatus.disconnected);
        _participantsController.add(const []);
      })
      ..on<RoomReconnectingEvent>((_) {
        _connectionStatusController.add(GroupConnectionStatus.reconnecting);
      })
      ..on<RoomReconnectedEvent>((_) {
        _connectionStatusController.add(GroupConnectionStatus.connected);
        _emitParticipants();
      })
      ..on<ParticipantConnectedEvent>((_) => _emitParticipants())
      ..on<ParticipantDisconnectedEvent>((event) {
        _lastLocations.remove(event.participant.identity);
        _emitParticipants();
      })
      ..on<ActiveSpeakersChangedEvent>((_) => _emitParticipants())
      ..on<TrackMutedEvent>((_) => _emitParticipants())
      ..on<TrackUnmutedEvent>((_) => _emitParticipants())
      ..on<TrackPublishedEvent>((_) => _emitMusicBroadcastState())
      ..on<TrackUnpublishedEvent>((_) => _emitMusicBroadcastState())
      ..on<LocalTrackPublishedEvent>((_) => _emitParticipants())
      ..on<LocalTrackUnpublishedEvent>((_) => _emitParticipants())
      ..on<DataReceivedEvent>(_handleDataReceived);
  }

  void _emitMusicBroadcastState() {
    String? remoteBroadcaster;
    final room = _room;
    if (room != null) {
      for (final remote in room.remoteParticipants.values) {
        final hasMusicTrack = remote.audioTrackPublications.any(
          (pub) =>
              pub.source == TrackSource.screenShareAudio ||
              pub.name == 'gowes_music_broadcast',
        );
        if (hasMusicTrack) {
          remoteBroadcaster = remote.name.isNotEmpty
              ? remote.name
              : remote.identity;
          break;
        }
      }
    }

    _musicBroadcastStateController.add((
      isLocalBroadcasting: _musicBroadcastPub != null,
      remoteBroadcaster: remoteBroadcaster,
    ));
  }

  void _handleDataReceived(DataReceivedEvent event) {
    final senderId = event.participant?.identity ?? 'unknown';
    final topic = event.topic;

    if (topic == GroupLocationPacket.topic || topic == null) {
      final location = GroupLocationPacket.tryFromBytes(event.data);
      if (location != null) {
        _lastLocations[senderId] = location;
        _locationPacketController.add((
          senderIdentity: senderId,
          packet: location,
        ));
        _emitParticipants();
        return;
      }
    }

    if (topic == MusicSyncCommand.topic || topic == null) {
      final musicCmd = MusicSyncCommand.tryFromBytes(event.data);
      if (musicCmd != null) {
        _musicSyncController.add((
          senderIdentity: senderId,
          command: musicCmd,
        ));
      }
    }
  }

  void _emitParticipants() {
    final room = _room;
    if (room == null) {
      _participantsController.add(const []);
      return;
    }

    final result = <GroupParticipant>[];

    final local = room.localParticipant;
    if (local != null) {
      final id = local.identity;
      final name = local.name.isNotEmpty ? local.name : id;
      result.add(
        GroupParticipant(
          identity: id,
          displayName: name,
          isLocal: true,
          isSpeaking: local.isSpeaking,
          isMicEnabled: local.isMicrophoneEnabled(),
        ),
      );
    }

    for (final remote in room.remoteParticipants.values) {
      final id = remote.identity;
      final name = remote.name.isNotEmpty ? remote.name : id;
      final loc = _lastLocations[id];
      result.add(
        GroupParticipant(
          identity: id,
          displayName: name,
          isLocal: false,
          isSpeaking: remote.isSpeaking,
          isMicEnabled: remote.isMicrophoneEnabled(),
          lastLocation: loc?.latLng,
          speedKmh: loc?.speedKmh ?? 0.0,
          cadenceRpm: loc?.cadenceRpm ?? 0,
          headingDeg: loc?.headingDeg,
          lastUpdatedAt: loc != null
              ? DateTime.fromMillisecondsSinceEpoch(loc.sentAtMs)
              : null,
        ),
      );
    }

    _participantsController.add(result);
  }

  Future<void> dispose() async {
    await disconnect(emitDisconnected: false);
    await _connectionStatusController.close();
    await _participantsController.close();
    await _locationPacketController.close();
    await _musicSyncController.close();
    await _musicBroadcastStateController.close();
    await _errorController.close();
  }
}
