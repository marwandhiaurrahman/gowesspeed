import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;

import '../../../../data/services/livekit_group_service.dart';
import '../../../../data/services/livekit_token_service.dart';
import '../../../../data/services/local_music_service.dart';
import '../../../../data/services/permission_service.dart';
import '../../../../data/services/ride_foreground_service.dart';
import '../../../../data/services/room_music_service.dart';
import '../../../../domain/models/group_ride_models.dart';
import '../../../../domain/models/music_models.dart';

/// ViewModel untuk mengelola sesi Gowes Bareng (LiveKit):
/// koneksi room, kontrol mikrofon (PTT / Open Mic / Mute),
/// daftar peserta + lokasi live, dan sinyal audio ducking.
class GroupRideViewModel extends ChangeNotifier {
  GroupRideViewModel({
    LiveKitGroupService? liveKitService,
    LiveKitTokenService? tokenService,
    RoomMusicService? roomMusicService,
    PermissionService? permissionService,
    RideForegroundService? foregroundService,
  }) : _liveKitService =
           liveKitService ??
           LiveKitGroupService(foregroundService: foregroundService),
       _tokenService = tokenService ?? const LiveKitTokenService(),
       _roomMusicService = roomMusicService ?? const RoomMusicService(),
       _permissionService = permissionService ?? const PermissionService(),
       _foregroundService = foregroundService {
    _bindStreams();
  }

  final LiveKitGroupService _liveKitService;
  final LiveKitTokenService _tokenService;
  final RoomMusicService _roomMusicService;
  final PermissionService _permissionService;
  final RideForegroundService? _foregroundService;

  String? _roomMusicEndpointUrl;
  String? _uploadingTrackTitle;
  String? _lastAutoSharedTrackTitle;
  String? _lastAutoSharedStreamUrl;

  /// Callback saat host selesai mengunggah lagu MP3 ke server room.
  void Function(String title, String streamUrl)? onSharedMusicUploaded;

  /// Callback saat lagu bersama di room dihapus/dihentikan oleh host.
  VoidCallback? onSharedMusicCleared;

  /// Callback untuk membaca posisi & status putar terbaru setelah auto-upload selesai.
  ({bool isPlaying, Duration position})? Function(String title)?
  onQueryLocalPlaybackState;

  StreamSubscription<GroupConnectionStatus>? _statusSub;
  StreamSubscription<List<GroupParticipant>>? _participantsSub;
  StreamSubscription<({String senderIdentity, MusicSyncCommand command})>?
  _musicSyncSub;
  StreamSubscription<({bool isLocalBroadcasting, String? remoteBroadcaster})>?
  _musicBroadcastSub;
  StreamSubscription<String>? _errorSub;

  GroupRideState _state = const GroupRideState();
  GroupRideState get state => _state;

  bool _isMusicSyncEnabled = true;
  bool get isMusicSyncEnabled => _isMusicSyncEnabled;

  void setMusicSyncEnabled(bool enabled) {
    if (_isMusicSyncEnabled == enabled) return;
    _isMusicSyncEnabled = enabled;
    notifyListeners();
  }

  /// Callback opsional saat menerima perintah sinkronisasi musik dari teman.
  void Function(MusicSyncCommand command, String senderIdentity)?
  onMusicSyncReceived;

  void _bindStreams() {
    _statusSub = _liveKitService.connectionStatusStream.listen((status) {
      _state = _state.copyWith(
        status: status,
        roomName: _liveKitService.roomName,
        clearRoom: status == GroupConnectionStatus.disconnected,
        clearError: status == GroupConnectionStatus.connected,
      );
      _syncRoomNotification();
      notifyListeners();
    });

    _participantsSub = _liveKitService.participantsStream.listen((list) {
      // Hanya lakukan ducking jika teman benar-benar membuka mic & bicara,
      // agar track siaran musik (yang mic-nya mati) tidak memicu ducking terus.
      final anyoneSpeaking = list.any(
        (p) => !p.isLocal && p.isSpeaking && p.isMicEnabled,
      );
      _state = _state.copyWith(
        participants: list,
        isDuckingAudio: anyoneSpeaking,
      );
      _syncRoomNotification();
      notifyListeners();
    });

    _musicSyncSub = _liveKitService.musicSyncStream.listen((event) {
      if (!_isMusicSyncEnabled) return;
      final streamUrl = event.command.streamUrl;
      if (streamUrl != null && streamUrl.isNotEmpty) {
        _state = _state.copyWith(
          sharedMusicTitle: event.command.trackId,
          sharedMusicUrl: streamUrl,
        );
        notifyListeners();
      }
      onMusicSyncReceived?.call(event.command, event.senderIdentity);
    });

    _musicBroadcastSub = _liveKitService.musicBroadcastStateStream.listen((
      event,
    ) {
      _state = _state.copyWith(
        isBroadcastingMusic: event.isLocalBroadcasting,
        remoteMusicBroadcaster: event.remoteBroadcaster,
        clearRemoteBroadcaster: event.remoteBroadcaster == null,
      );
      notifyListeners();
    });

    _errorSub = _liveKitService.errorStream.listen((message) {
      _state = _state.copyWith(errorMessage: message);
      notifyListeners();
    });
  }

  /// Mengambil token otomatis dari endpoint PHP (`livekit_token.php`)
  /// lalu bergabung ke room LiveKit hanya dengan Nama Room & Nama Panggilan.
  Future<bool> joinWithTokenServer({
    required String serverUrl,
    required String roomName,
    required String displayName,
  }) async {
    final trimmedServer = serverUrl.trim();
    final trimmedRoom = roomName.trim();
    final trimmedName = displayName.trim();

    if (trimmedServer.isEmpty || trimmedRoom.isEmpty || trimmedName.isEmpty) {
      _state = _state.copyWith(
        status: GroupConnectionStatus.error,
        errorMessage:
            'URL Token Server, Nama Room, dan Nama Panggilan wajib diisi.',
      );
      notifyListeners();
      return false;
    }

    _state = _state.copyWith(
      status: GroupConnectionStatus.connecting,
      clearError: true,
    );
    notifyListeners();

    try {
      final tokenData = await _tokenService.fetchToken(
        endpointUrl: trimmedServer,
        roomName: trimmedRoom,
        displayName: trimmedName,
      );
      _roomMusicEndpointUrl = _roomMusicService
          .resolveEndpointFromTokenServer(trimmedServer);
      return await joinRoom(url: tokenData.url, token: tokenData.token);
    } catch (e) {
      final message = e.toString().replaceFirst('Exception: ', '');
      _state = _state.copyWith(
        status: GroupConnectionStatus.error,
        errorMessage: 'Gagal mengambil token: $message',
      );
      notifyListeners();
      return false;
    }
  }

  /// Bergabung ke room LiveKit dengan WebSocket URL dan access token.
  Future<bool> joinRoom({
    required String url,
    required String token,
  }) async {
    final trimmedUrl = url.trim();
    final trimmedToken = token.trim();

    if (trimmedUrl.isEmpty || trimmedToken.isEmpty) {
      _state = _state.copyWith(
        status: GroupConnectionStatus.error,
        errorMessage: 'WebSocket URL dan Token wajib diisi.',
      );
      notifyListeners();
      return false;
    }

    final micGranted = await _permissionService.requestMicrophonePermission();
    if (!micGranted) {
      _state = _state.copyWith(
        status: GroupConnectionStatus.error,
        errorMessage:
            'Izin mikrofon ditolak. Aktifkan izin mikrofon untuk voice chat.',
      );
      notifyListeners();
      return false;
    }

    _state = _state.copyWith(clearError: true);
    notifyListeners();

    try {
      await _liveKitService.connect(
        url: trimmedUrl,
        token: trimmedToken,
        enableMicOnJoin: _state.micMode == GroupMicMode.openMic,
      );
      _state = _state.copyWith(
        isMicEnabled: _state.micMode == GroupMicMode.openMic,
      );
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _syncRoomNotification() {
    final fg = _foregroundService;
    if (fg == null) return;
    final connected = _state.isConnected;
    unawaited(
      fg.updateRoomState(
        isConnected: connected,
        roomName: connected ? _state.roomName : null,
        participantCount: connected ? _state.participants.length : 0,
      ),
    );
  }

  /// Keluar dari room aktif.
  Future<void> leaveRoom() async {
    _roomMusicEndpointUrl = null;
    _uploadingTrackTitle = null;
    _lastAutoSharedTrackTitle = null;
    _lastAutoSharedStreamUrl = null;
    await _liveKitService.disconnect();
    _state = const GroupRideState();
    _syncRoomNotification();
    notifyListeners();
  }

  /// Mengganti mode mikrofon (Mute / Push-to-Talk / Open Mic).
  Future<void> setMicMode(GroupMicMode mode) async {
    final enableMic = mode == GroupMicMode.openMic && _state.isConnected;
    _state = _state.copyWith(micMode: mode, isMicEnabled: enableMic);
    notifyListeners();

    if (_state.isConnected) {
      await _liveKitService.setMicrophoneEnabled(enableMic);
    }
  }

  /// Dipanggil saat tombol Push-to-Talk ditekan (`true`) atau dilepas (`false`).
  Future<void> setPushToTalkPressed(bool pressed) async {
    if (!_state.isConnected) return;
    if (_state.micMode != GroupMicMode.pushToTalk) return;

    _state = _state.copyWith(isMicEnabled: pressed);
    notifyListeners();
    await _liveKitService.setMicrophoneEnabled(pressed);
  }

  /// Mengirim posisi GPS & metrik terbaru ke room.
  Future<void> broadcastLocation({
    required LatLng position,
    required double speedKmh,
    required int cadenceRpm,
    double? headingDeg,
  }) async {
    if (!_state.isConnected) return;

    await _liveKitService.broadcastLocation(
      GroupLocationPacket(
        latitude: position.latitude,
        longitude: position.longitude,
        speedKmh: speedKmh,
        cadenceRpm: cadenceRpm,
        headingDeg: headingDeg,
        sentAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  /// Menyalakan / mematikan siaran audio musik langsung via LiveKit Track.
  Future<void> toggleMusicBroadcast() async {
    if (!_state.isConnected) return;
    _state = _state.copyWith(clearError: true);
    notifyListeners();

    if (_state.isBroadcastingMusic) {
      await _liveKitService.stopMusicBroadcast();
    } else {
      await _liveKitService.startMusicBroadcast();
    }
  }

  /// Memilih file audio lokal (MP3/M4A/WAV/dll), mengunggahnya ke server
  /// sementara milik room, lalu memutar & menyinkronkannya ke seluruh anggota.
  Future<bool> pickAndShareMusicFile() async {
    if (!_state.isConnected) return false;
    final endpoint = _roomMusicEndpointUrl;
    final roomName = _state.roomName;
    if (endpoint == null ||
        endpoint.isEmpty ||
        roomName == null ||
        roomName.isEmpty) {
      _state = _state.copyWith(
        errorMessage:
            'Fitur unggah MP3 memerlukan koneksi lewat Token Server PHP.',
      );
      notifyListeners();
      return false;
    }

    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: 'Pilih Lagu untuk Dibagikan ke Grup',
        type: FileType.custom,
        allowedExtensions: const [
          'mp3',
          'm4a',
          'aac',
          'wav',
          'ogg',
          'flac',
          'opus',
        ],
      );
      if (picked.isEmpty) return false;

      final file = picked.first;
      final rawTitle = p.basenameWithoutExtension(file.name).trim();
      final title = rawTitle.isEmpty ? 'Musik Bersama' : rawTitle;

      _state = _state.copyWith(isUploadingMusic: true, clearError: true);
      notifyListeners();

      final localPath = kIsWeb ? null : file.path;
      final fileBytes = localPath == null ? await file.readAsBytes() : null;

      final uploaded = await _roomMusicService.uploadTrack(
        endpointUrl: endpoint,
        roomName: roomName,
        title: title,
        filePath: localPath,
        bytes: fileBytes,
        fileName: file.name,
      );

      _state = _state.copyWith(
        isUploadingMusic: false,
        sharedMusicTitle: uploaded.title,
        sharedMusicUrl: uploaded.streamUrl,
        clearError: true,
      );
      _lastAutoSharedTrackTitle = uploaded.title;
      _lastAutoSharedStreamUrl = uploaded.streamUrl;
      notifyListeners();

      // Putar lokal & broadcast URL ke semua anggota di room.
      onSharedMusicUploaded?.call(uploaded.title, uploaded.streamUrl);
      await broadcastMusicSync(
        trackId: uploaded.title,
        isPlaying: true,
        position: Duration.zero,
        streamUrl: uploaded.streamUrl,
      );
      return true;
    } catch (e) {
      final message = e.toString().replaceFirst('Exception: ', '');
      _state = _state.copyWith(
        isUploadingMusic: false,
        errorMessage: 'Gagal membagikan MP3: $message',
      );
      notifyListeners();
      return false;
    }
  }

  /// Otomatis mengunggah lagu lokal yang sedang diputar user di tab Musik
  /// ke server room (sekali per lagu), lalu mengirim `streamUrl` ke semua
  /// anggota room tanpa mengganggu pemutaran lokal di HP pengirim.
  Future<void> autoShareLocalTrack({
    required AudioTrack track,
    required bool isPlaying,
    required Duration position,
    required LocalMusicService musicService,
  }) async {
    if (!_state.isConnected || !_isMusicSyncEnabled) return;
    if (_state.isBroadcastingMusic || _state.remoteMusicBroadcaster != null) {
      return;
    }

    // Jika lagu ini sudah pernah diunggah, langsung kirim sync dengan URL cache.
    if (_lastAutoSharedTrackTitle == track.title &&
        _lastAutoSharedStreamUrl != null) {
      await broadcastMusicSync(
        trackId: track.title,
        isPlaying: isPlaying,
        position: position,
        streamUrl: _lastAutoSharedStreamUrl,
      );
      return;
    }

    // Hanya mulai auto-upload saat user menekan Play (bukan Pause).
    if (!isPlaying) return;

    final endpoint = _roomMusicEndpointUrl;
    final roomName = _state.roomName;
    if (endpoint == null ||
        endpoint.isEmpty ||
        roomName == null ||
        roomName.isEmpty) {
      await broadcastMusicSync(
        trackId: track.title,
        isPlaying: isPlaying,
        position: position,
      );
      return;
    }

    // Hindari upload ganda jika lagu yang sama sedang diunggah.
    if (_uploadingTrackTitle == track.title) return;
    _uploadingTrackTitle = track.title;

    _state = _state.copyWith(isUploadingMusic: true, clearError: true);
    notifyListeners();

    String? tempPathToDelete;
    try {
      final prepared = await musicService.prepareUploadableFile(track);
      if (prepared.isTemp) {
        tempPathToDelete = prepared.path;
      }

      final uploaded = await _roomMusicService.uploadTrack(
        endpointUrl: endpoint,
        roomName: roomName,
        title: track.title,
        filePath: prepared.path,
        fileName: track.fileName,
      );

      _lastAutoSharedTrackTitle = track.title;
      _lastAutoSharedStreamUrl = uploaded.streamUrl;

      _state = _state.copyWith(
        isUploadingMusic: false,
        sharedMusicTitle: uploaded.title,
        sharedMusicUrl: uploaded.streamUrl,
        clearError: true,
      );
      notifyListeners();

      final latest = onQueryLocalPlaybackState?.call(track.title);
      await broadcastMusicSync(
        trackId: uploaded.title,
        isPlaying: latest?.isPlaying ?? isPlaying,
        position: latest?.position ?? position,
        streamUrl: uploaded.streamUrl,
      );
    } catch (e) {
      final raw = e.toString();
      final message = raw.contains('MissingPluginException')
          ? 'Aplikasi belum di-rebuild. Jalankan ulang "flutter run" / install APK baru.'
          : raw.replaceFirst('Exception: ', '');
      _state = _state.copyWith(
        isUploadingMusic: false,
        errorMessage: 'Gagal auto-share "${track.title}": $message',
      );
      notifyListeners();
      // Tetap kirim perintah sinkronisasi judul agar anggota yang punya file sama
      // tetap ikut tersinkronisasi meskipun auto-upload gagal.
      await broadcastMusicSync(
        trackId: track.title,
        isPlaying: isPlaying,
        position: position,
      );
    } finally {
      _uploadingTrackTitle = null;
      if (tempPathToDelete != null) {
        try {
          final tempFile = File(tempPathToDelete);
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
      }
    }
  }

  /// Menghapus file MP3 sementara dari server room dan menghentikan musik bersama.
  Future<void> clearSharedMusic() async {
    final endpoint = _roomMusicEndpointUrl;
    final roomName = _state.roomName;
    if (endpoint != null && roomName != null && roomName.isNotEmpty) {
      await _roomMusicService.deleteRoomTrack(
        endpointUrl: endpoint,
        roomName: roomName,
      );
    }

    _lastAutoSharedTrackTitle = null;
    _lastAutoSharedStreamUrl = null;
    _state = _state.copyWith(clearSharedMusic: true);
    notifyListeners();
    onSharedMusicCleared?.call();
  }

  /// Mengirim perintah sinkronisasi musik (play/pause/posisi) ke seluruh room.
  /// Dilewati otomatis saat sedang menyiarkan/menerima track musik LiveKit
  /// agar tidak terjadi audio ganda (echo) di sisi pendengar.
  Future<void> broadcastMusicSync({
    required String trackId,
    required bool isPlaying,
    required Duration position,
    String? streamUrl,
  }) async {
    if (!_state.isConnected || !_isMusicSyncEnabled) return;
    if (_state.isBroadcastingMusic || _state.remoteMusicBroadcaster != null) {
      return;
    }

    await _liveKitService.broadcastMusicSync(
      MusicSyncCommand(
        trackId: trackId,
        isPlaying: isPlaying,
        positionMs: position.inMilliseconds,
        sentAtMs: DateTime.now().millisecondsSinceEpoch,
        streamUrl: streamUrl,
      ),
    );
  }

  @override
  void dispose() {
    final fg = _foregroundService;
    if (fg != null) {
      unawaited(fg.updateRoomState(isConnected: false));
    }
    unawaited(_statusSub?.cancel());
    unawaited(_participantsSub?.cancel());
    unawaited(_musicSyncSub?.cancel());
    unawaited(_musicBroadcastSub?.cancel());
    unawaited(_errorSub?.cancel());
    unawaited(_liveKitService.dispose());
    super.dispose();
  }
}
