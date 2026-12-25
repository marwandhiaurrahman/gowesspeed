import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Entry point top-level wajib untuk `flutter_foreground_task`.
@pragma('vm:entry-point')
void rideForegroundStartCallback() {
  FlutterForegroundTask.setTaskHandler(_RideTaskHandler());
}

class _RideTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // Task dimulai bersamaan dengan sesi gowes aktif.
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    FlutterForegroundTask.sendDataToMain({
      'type': 'heartbeat',
      'timestampMillis': timestamp.millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    // Pembersihan dilakukan oleh UI/ViewModel saat sesi dihentikan.
  }
}

/// Mengelola Android Foreground Service (`flutter_foreground_task`) dan
/// screen wakelock (`wakelock_plus`) agar pelacakan GPS, sensor BLE, dan musik
/// tetap berjalan serta menampilkan notifikasi standby di background.
class RideForegroundService {
  RideForegroundService();

  static const int _serviceId = 1001;
  static const String _channelId = 'gowesspeed_tracking';
  static const String _channelName = 'Pelacakan & Musik Gowes';
  static const String _channelDescription =
      'Menampilkan status aplikasi saat pelacakan gowes atau musik berjalan di background.';

  bool _initialized = false;
  bool _hasLocationServiceType = false;
  bool _hasMediaProjectionServiceType = false;
  DateTime? _lastNotificationUpdate;

  bool _isRideActive = false;
  bool _isRidePaused = false;
  double _speedKmh = 0;
  double _distanceKm = 0;
  Duration _elapsed = Duration.zero;

  bool _isMusicPlaying = false;
  String? _musicTitle;

  bool _isInRoom = false;
  String? _roomName;
  int _roomParticipantCount = 0;

  bool _isAppInBackground = false;
  bool _isMediaProjectionActive = false;

  Future<void> _syncQueue = Future.value();

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void init() {
    if (!isSupported || _initialized) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: _channelId,
        channelName: _channelName,
        channelDescription: _channelDescription,
        onlyAlertOnce: true,
        priority: NotificationPriority.LOW,
        channelImportance: NotificationChannelImportance.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(5000),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
    _initialized = true;
  }

  Future<void> startTracking({
    double speedKmh = 0,
    double distanceKm = 0,
    Duration elapsed = Duration.zero,
  }) async {
    _isRideActive = true;
    _isRidePaused = false;
    _speedKmh = speedKmh;
    _distanceKm = distanceKm;
    _elapsed = elapsed;

    await _setWakelock(true);
    await _syncService(force: true);
  }

  Future<void> updateNotification({
    required double speedKmh,
    required double distanceKm,
    required Duration elapsed,
    bool isPaused = false,
    bool force = false,
  }) async {
    _isRideActive = true;
    _isRidePaused = isPaused;
    _speedKmh = speedKmh;
    _distanceKm = distanceKm;
    _elapsed = elapsed;

    await _syncService(force: force);
  }

  Future<void> stopTracking() async {
    _isRideActive = false;
    _isRidePaused = false;
    _speedKmh = 0;
    _distanceKm = 0;
    _elapsed = Duration.zero;

    await _setWakelock(false);
    await _syncService(force: true);
  }

  Future<void> updateMusicState({
    required bool isPlaying,
    String? trackTitle,
  }) async {
    final normalizedTitle = trackTitle?.trim();
    final changed =
        _isMusicPlaying != isPlaying || _musicTitle != normalizedTitle;
    _isMusicPlaying = isPlaying;
    _musicTitle = (normalizedTitle == null || normalizedTitle.isEmpty)
        ? null
        : normalizedTitle;

    if (!changed) return;
    await _syncService(force: true);
  }

  /// Memperbarui status koneksi room Gowes Bareng agar notifikasi tetap
  /// tampil saat pengguna sudah masuk ke room.
  Future<void> updateRoomState({
    required bool isConnected,
    String? roomName,
    int participantCount = 0,
  }) async {
    final normalizedRoom = isConnected ? roomName?.trim() : null;
    final finalRoom = (normalizedRoom == null || normalizedRoom.isEmpty)
        ? null
        : normalizedRoom;
    final finalCount = isConnected ? participantCount : 0;

    final changed =
        _isInRoom != isConnected ||
        _roomName != finalRoom ||
        _roomParticipantCount != finalCount;
    _isInRoom = isConnected;
    _roomName = finalRoom;
    _roomParticipantCount = finalCount;

    if (!changed) return;
    await _syncService(force: true);
  }

  /// Menandai apakah aplikasi sedang berada di belakang layar (background)
  /// sehingga notifikasi standby tetap muncul.
  Future<void> setAppInBackground(bool inBackground) async {
    if (_isAppInBackground == inBackground) return;
    _isAppInBackground = inBackground;
    await _syncService(force: true);
  }

  /// Mengaktifkan atau menonaktifkan tipe `mediaProjection` pada foreground
  /// service. Wajib dipanggil **setelah** user menyetujui dialog izin
  /// `MediaProjection` (`Hardware.instance.requestCapturePermission()`) dan
  /// **sebelum** `getMediaProjection()` dipanggil (Android 14+ / API 34+).
  Future<void> setMediaProjectionActive(bool active) async {
    if (_isMediaProjectionActive == active) return;
    _isMediaProjectionActive = active;
    await _syncService(force: true);
  }

  Future<void> _syncService({bool force = false}) {
    final next = _syncQueue.then((_) => _performSync(force: force));
    _syncQueue = next.catchError((_) {});
    return next;
  }

  Future<void> _performSync({bool force = false}) async {
    if (!isSupported) return;

    try {
      final shouldRun =
          _isRideActive ||
          _isMusicPlaying ||
          _isMediaProjectionActive ||
          _isInRoom ||
          _isAppInBackground;
      final isRunning = await FlutterForegroundTask.isRunningService;

      if (!shouldRun) {
        if (isRunning) {
          await FlutterForegroundTask.stopService();
        }
        _hasLocationServiceType = false;
        _hasMediaProjectionServiceType = false;
        _lastNotificationUpdate = null;
        return;
      }

      final now = DateTime.now();
      if (!force &&
          isRunning &&
          _lastNotificationUpdate != null &&
          now.difference(_lastNotificationUpdate!) <
              const Duration(seconds: 2)) {
        return;
      }

      init();
      final title = _buildNotificationTitle();
      final text = _buildNotificationText();
      final desiredTypes = _desiredServiceTypes();

      if (!isRunning) {
        await FlutterForegroundTask.startService(
          serviceId: _serviceId,
          serviceTypes: desiredTypes,
          notificationTitle: title,
          notificationText: text,
          callback: rideForegroundStartCallback,
        );
        _hasLocationServiceType = _isRideActive;
        _hasMediaProjectionServiceType = _isMediaProjectionActive;
        _lastNotificationUpdate = now;
        return;
      }

      // Jika service sebelumnya berjalan tanpa tipe yang baru dibutuhkan
      // (location atau mediaProjection), restart service agar tipe baru
      // terdaftar di Android 14+.
      final needsLocationUpgrade = _isRideActive && !_hasLocationServiceType;
      final needsProjectionUpgrade =
          _isMediaProjectionActive && !_hasMediaProjectionServiceType;
      if (needsLocationUpgrade || needsProjectionUpgrade) {
        await FlutterForegroundTask.stopService();
        await FlutterForegroundTask.startService(
          serviceId: _serviceId,
          serviceTypes: desiredTypes,
          notificationTitle: title,
          notificationText: text,
          callback: rideForegroundStartCallback,
        );
        _hasLocationServiceType = _isRideActive;
        _hasMediaProjectionServiceType = _isMediaProjectionActive;
        _lastNotificationUpdate = now;
        return;
      }

      _lastNotificationUpdate = now;
      await FlutterForegroundTask.updateService(
        notificationTitle: title,
        notificationText: text,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('RideForegroundService sync error: $e');
      }
    }
  }

  List<ForegroundServiceTypes> _desiredServiceTypes() {
    final types = <ForegroundServiceTypes>[];
    if (_isRideActive) {
      types.add(ForegroundServiceTypes.location);
      types.add(ForegroundServiceTypes.connectedDevice);
    }
    if (_isMusicPlaying) {
      types.add(ForegroundServiceTypes.mediaPlayback);
    }
    if (_isMediaProjectionActive) {
      types.add(ForegroundServiceTypes.mediaProjection);
    }
    if (types.isEmpty) {
      types.add(ForegroundServiceTypes.mediaPlayback);
    }
    return types;
  }

  String _buildNotificationTitle() {
    if (_isMediaProjectionActive && !_isRideActive) {
      return 'GowesSpeed • Siaran Musik Aktif';
    }
    if (_isRideActive) {
      final parts = <String>[_isRidePaused ? 'Dijeda' : 'Tracking'];
      if (_isInRoom) parts.add('Room');
      if (_isMusicPlaying) parts.add('Musik');

      if (parts.length == 1) {
        return _isRidePaused
            ? 'GowesSpeed • Dijeda'
            : 'GowesSpeed • Tracking Aktif';
      }
      if (parts.length == 2 && _isMusicPlaying && !_isRidePaused) {
        return 'GowesSpeed • Tracking & Musik Aktif';
      }
      return 'GowesSpeed • ${parts.join(' • ')}';
    }
    if (_isInRoom) {
      return _isMusicPlaying
          ? 'GowesSpeed • Room & Musik Aktif'
          : 'GowesSpeed • Terhubung ke Room';
    }
    if (_isMusicPlaying) {
      return 'GowesSpeed • Musik Aktif';
    }
    return 'GowesSpeed • Siaga di Background';
  }

  String _buildNotificationText() {
    final musicPart = _musicTitle != null ? '♪ $_musicTitle' : '♪ Musik aktif';
    final roomPart = _formatRoomLabel();

    if (_isMediaProjectionActive && !_isRideActive) {
      return _roomName != null
          ? 'Menyiarkan audio musik ke $roomPart'
          : 'Menyiarkan audio musik ke room Gowes Bareng';
    }

    if (_isRideActive) {
      final parts = <String>[
        _formatRideText(
          speedKmh: _speedKmh,
          distanceKm: _distanceKm,
          elapsed: _elapsed,
          isPaused: _isRidePaused,
        ),
      ];
      if (_isInRoom) parts.add(roomPart);
      if (_isMusicPlaying) parts.add(musicPart);
      return parts.join(' • ');
    }

    if (_isInRoom) {
      return _isMusicPlaying
          ? '$roomPart • $musicPart'
          : '$roomPart • Standby di background';
    }

    if (_isMusicPlaying) {
      return '$musicPart • Berjalan di background';
    }

    return 'Aplikasi standby di background • Ketuk untuk membuka';
  }

  String _formatRoomLabel() {
    final base = _roomName != null ? 'Room $_roomName' : 'Gowes Bareng';
    if (_roomParticipantCount > 0) {
      return '$base ($_roomParticipantCount)';
    }
    return base;
  }

  Future<void> _setWakelock(bool enabled) async {
    try {
      if (enabled) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {
      // Abaikan jika platform tidak mendukung wakelock (mis. sebagian browser).
    }
  }

  String _formatRideText({
    required double speedKmh,
    required double distanceKm,
    required Duration elapsed,
    required bool isPaused,
  }) {
    final hours = elapsed.inHours;
    final minutes = elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    final timeLabel = hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
    final distanceLabel = '${distanceKm.toStringAsFixed(2)} km';

    if (isPaused) {
      return 'Dijeda • $distanceLabel • $timeLabel';
    }
    return '${speedKmh.toStringAsFixed(1)} km/j • $distanceLabel • $timeLabel';
  }
}
