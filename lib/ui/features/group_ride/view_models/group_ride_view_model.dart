import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../../data/services/livekit_group_service.dart';
import '../../../../data/services/livekit_token_service.dart';
import '../../../../data/services/permission_service.dart';
import '../../../../data/services/ride_foreground_service.dart';
import '../../../../domain/models/group_ride_models.dart';

/// ViewModel untuk mengelola sesi Gowes Bareng (LiveKit):
/// koneksi room, kontrol mikrofon (PTT / Open Mic / Mute),
/// daftar peserta + lokasi live, dan sinyal audio ducking.
class GroupRideViewModel extends ChangeNotifier {
  GroupRideViewModel({
    LiveKitGroupService? liveKitService,
    LiveKitTokenService? tokenService,
    PermissionService? permissionService,
    RideForegroundService? foregroundService,
  }) : _liveKitService =
           liveKitService ??
           LiveKitGroupService(foregroundService: foregroundService),
       _tokenService = tokenService ?? const LiveKitTokenService(),
       _permissionService = permissionService ?? const PermissionService() {
    _bindStreams();
  }

  final LiveKitGroupService _liveKitService;
  final LiveKitTokenService _tokenService;
  final PermissionService _permissionService;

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
      notifyListeners();
    });

    _musicSyncSub = _liveKitService.musicSyncStream.listen((event) {
      if (!_isMusicSyncEnabled) return;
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

  /// Keluar dari room aktif.
  Future<void> leaveRoom() async {
    await _liveKitService.disconnect();
    _state = const GroupRideState();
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

  /// Mengirim perintah sinkronisasi musik (play/pause/posisi) ke seluruh room.
  /// Dilewati otomatis saat sedang menyiarkan/menerima track musik LiveKit
  /// agar tidak terjadi audio ganda (echo) di sisi pendengar.
  Future<void> broadcastMusicSync({
    required String trackId,
    required bool isPlaying,
    required Duration position,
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
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_statusSub?.cancel());
    unawaited(_participantsSub?.cancel());
    unawaited(_musicSyncSub?.cancel());
    unawaited(_musicBroadcastSub?.cancel());
    unawaited(_errorSub?.cancel());
    unawaited(_liveKitService.dispose());
    super.dispose();
  }
}
