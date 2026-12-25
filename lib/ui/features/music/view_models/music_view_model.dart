import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../../../data/services/local_music_service.dart';
import '../../../../data/services/permission_service.dart';
import '../../../../data/services/ride_foreground_service.dart';
import '../../../../domain/models/music_models.dart';

/// ViewModel untuk mengelola pemutar musik lokal dari 1 folder di smartphone.
class MusicViewModel extends ChangeNotifier {
  MusicViewModel({
    this._musicService = const LocalMusicService(),
    this._permissionService = const PermissionService(),
    RideForegroundService? foregroundService,
    AudioPlayer? audioPlayer,
  }) : _foregroundService = foregroundService ?? RideForegroundService(),
       _player = audioPlayer ?? AudioPlayer() {
    _bindPlayerStreams();
    unawaited(_restoreLastFolder());
  }

  final LocalMusicService _musicService;
  final PermissionService _permissionService;
  final RideForegroundService _foregroundService;
  final AudioPlayer _player;
  final Random _random = Random();

  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;

  String? _selectedFolderPath;
  List<AudioTrack> _tracks = const [];
  int? _currentIndex;
  bool _isPlaying = false;
  bool _isLoadingTrack = false;
  bool _isScanning = false;
  bool _isShuffleEnabled = false;
  bool _permissionDenied = false;
  MusicRepeatMode _repeatMode = MusicRepeatMode.all;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _errorMessage;

  bool get isSupportedPlatform => _musicService.isSupportedPlatform;
  String? get selectedFolderPath => _selectedFolderPath;
  String? get folderName => _selectedFolderPath == null
      ? null
      : _musicService.displayFolderName(_selectedFolderPath!);
  String? get folderSubtitle => _selectedFolderPath == null
      ? null
      : _musicService.displayFolderSubtitle(_selectedFolderPath!);
  List<AudioTrack> get tracks => _tracks;
  int? get currentIndex => _currentIndex;
  AudioTrack? get currentTrack {
    final idx = _currentIndex;
    if (idx == null || idx < 0 || idx >= _tracks.length) return null;
    return _tracks[idx];
  }

  bool get isPlaying => _isPlaying;
  bool get isLoadingTrack => _isLoadingTrack;
  bool get isScanning => _isScanning;
  bool get isShuffleEnabled => _isShuffleEnabled;
  bool get permissionDenied => _permissionDenied;
  MusicRepeatMode get repeatMode => _repeatMode;
  Duration get position => _position;
  Duration get duration => _duration;
  String? get errorMessage => _errorMessage;
  bool get hasTracks => _tracks.isNotEmpty;

  void _bindPlayerStreams() {
    _playerStateSub = _player.playerStateStream.listen((state) {
      final playing = state.playing;
      final loading = state.processingState == ProcessingState.loading ||
          state.processingState == ProcessingState.buffering;

      final changed = playing != _isPlaying || loading != _isLoadingTrack;
      _isPlaying = playing;
      _isLoadingTrack = loading;

      if (state.processingState == ProcessingState.completed) {
        unawaited(_handleTrackCompleted());
        return;
      }

      if (changed) {
        _syncMusicNotification();
        notifyListeners();
      }
    });

    _positionSub = _player.positionStream.listen((pos) {
      if (pos != _position) {
        _position = pos;
        notifyListeners();
      }
    });

    _durationSub = _player.durationStream.listen((dur) {
      final next = dur ?? Duration.zero;
      if (next != _duration) {
        _duration = next;
        notifyListeners();
      }
    });
  }

  Future<void> _restoreLastFolder() async {
    if (!isSupportedPlatform) return;
    final savedPath = await _musicService.loadLastFolderPath();
    if (savedPath == null) return;
    await _loadFolder(savedPath);
  }

  /// Memilih 1 folder musik menggunakan picker sistem (SAF di Android)
  /// sehingga tidak perlu izin penyimpanan manual di Pengaturan Aplikasi.
  Future<void> pickAndLoadFolder() async {
    if (!isSupportedPlatform) {
      _errorMessage =
          'Pemutar folder lokal hanya tersedia di Android/perangkat fisik (tidak didukung di Web preview).';
      notifyListeners();
      return;
    }

    _errorMessage = null;
    _permissionDenied = false;
    notifyListeners();

    try {
      final folderLocation = await _musicService.pickFolder();
      if (folderLocation == null || folderLocation.trim().isEmpty) {
        return;
      }
      await _loadFolder(folderLocation);
    } catch (e) {
      _errorMessage = 'Gagal membuka pemilih folder: $e';
      notifyListeners();
    }
  }

  /// Memindai ulang folder yang sedang dipilih.
  Future<void> rescanCurrentFolder() async {
    final path = _selectedFolderPath;
    if (path == null) return;
    await _loadFolder(path);
  }

  Future<void> _loadFolder(String folderPath) async {
    _isScanning = true;
    _errorMessage = null;
    _permissionDenied = false;
    notifyListeners();

    try {
      final previousTrackPath = currentTrack?.path;
      final scannedTracks = await _musicService.scanFolder(folderPath);

      _selectedFolderPath = folderPath;
      _tracks = scannedTracks;
      await _musicService.saveLastFolderPath(folderPath);

      if (scannedTracks.isEmpty) {
        await _player.stop();
        _currentIndex = null;
        _position = Duration.zero;
        _duration = Duration.zero;
      } else if (previousTrackPath != null) {
        final matchIndex =
            scannedTracks.indexWhere((t) => t.path == previousTrackPath);
        _currentIndex = matchIndex >= 0 ? matchIndex : 0;
      } else {
        _currentIndex = 0;
        await _prepareTrack(0);
      }
    } on PlatformException catch (e) {
      _permissionDenied = e.code == 'PERMISSION_DENIED';
      _errorMessage = e.message ?? 'Tidak dapat membaca folder lagu.';
    } on FileSystemException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Tidak dapat membaca folder lagu: $e';
    } finally {
      _isScanning = false;
      notifyListeners();
    }
  }

  Future<void> _setSourceForTrack(AudioTrack track) async {
    if (track.path.startsWith('content://')) {
      await _player.setAudioSource(AudioSource.uri(Uri.parse(track.path)));
    } else {
      await _player.setFilePath(track.path);
    }
  }

  Future<void> _prepareTrack(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    try {
      await _setSourceForTrack(_tracks[index]);
      _position = Duration.zero;
      _duration = _player.duration ?? Duration.zero;
    } catch (e) {
      _errorMessage = 'Gagal memuat lagu "${_tracks[index].title}": $e';
      notifyListeners();
    }
  }

  /// Memutar lagu pada [index] tertentu di daftar folder.
  Future<void> playTrackAt(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    _errorMessage = null;
    _currentIndex = index;
    _isLoadingTrack = true;
    notifyListeners();

    try {
      await _permissionService.requestNotificationPermission();
      await _setSourceForTrack(_tracks[index]);
      await _player.play();
      _syncMusicNotification();
    } catch (e) {
      _errorMessage = 'Tidak bisa memutar "${_tracks[index].title}".';
      _isLoadingTrack = false;
      notifyListeners();
    }
  }

  /// Play atau Pause lagu aktif.
  Future<void> togglePlayPause() async {
    if (_tracks.isEmpty) return;
    _errorMessage = null;

    if (_player.playing) {
      await _player.pause();
      return;
    }

    if (_currentIndex == null) {
      await playTrackAt(0);
      return;
    }

    if (_player.processingState == ProcessingState.idle) {
      await playTrackAt(_currentIndex!);
      return;
    }

    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }

    await _permissionService.requestNotificationPermission();
    await _player.play();
  }

  /// Pindah ke lagu berikutnya.
  Future<void> playNext() async {
    if (_tracks.isEmpty) return;
    final nextIndex = _computeNextIndex(manual: true);
    if (nextIndex == null) return;
    await playTrackAt(nextIndex);
  }

  /// Pindah ke lagu sebelumnya (atau ulang dari awal jika durasi > 3 detik).
  Future<void> playPrevious() async {
    if (_tracks.isEmpty) return;
    if (_position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }

    final current = _currentIndex ?? 0;
    final prevIndex = (current - 1 + _tracks.length) % _tracks.length;
    await playTrackAt(prevIndex);
  }

  Future<void> seek(Duration target) async {
    final clamped = target < Duration.zero
        ? Duration.zero
        : (_duration > Duration.zero && target > _duration ? _duration : target);
    await _player.seek(clamped);
    _position = clamped;
    notifyListeners();
  }

  void toggleShuffle() {
    _isShuffleEnabled = !_isShuffleEnabled;
    notifyListeners();
  }

  void cycleRepeatMode() {
    _repeatMode = switch (_repeatMode) {
      MusicRepeatMode.off => MusicRepeatMode.all,
      MusicRepeatMode.all => MusicRepeatMode.one,
      MusicRepeatMode.one => MusicRepeatMode.off,
    };
    notifyListeners();
  }

  Future<void> clearFolder() async {
    await _player.stop();
    await _musicService.saveLastFolderPath(null);
    _selectedFolderPath = null;
    _tracks = const [];
    _currentIndex = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> openSettings() async {
    await pickAndLoadFolder();
  }

  Future<void> _handleTrackCompleted() async {
    if (_tracks.isEmpty) return;

    if (_repeatMode == MusicRepeatMode.one && _currentIndex != null) {
      await _player.seek(Duration.zero);
      await _player.play();
      return;
    }

    final nextIndex = _computeNextIndex(manual: false);
    if (nextIndex == null) {
      await _player.seek(Duration.zero);
      await _player.pause();
      notifyListeners();
      return;
    }

    await playTrackAt(nextIndex);
  }

  int? _computeNextIndex({required bool manual}) {
    if (_tracks.isEmpty) return null;
    final current = _currentIndex ?? 0;

    if (_isShuffleEnabled && _tracks.length > 1) {
      int candidate;
      do {
        candidate = _random.nextInt(_tracks.length);
      } while (candidate == current);
      return candidate;
    }

    if (current + 1 < _tracks.length) {
      return current + 1;
    }

    if (manual || _repeatMode == MusicRepeatMode.all) {
      return 0;
    }

    return null;
  }

  void _syncMusicNotification() {
    unawaited(
      _foregroundService.updateMusicState(
        isPlaying: _isPlaying,
        trackTitle: currentTrack?.title,
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_playerStateSub?.cancel());
    unawaited(_positionSub?.cancel());
    unawaited(_durationSub?.cancel());
    unawaited(_foregroundService.updateMusicState(isPlaying: false));
    unawaited(_player.dispose());
    super.dispose();
  }
}
