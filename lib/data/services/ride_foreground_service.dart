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
/// screen wakelock (`wakelock_plus`) agar pelacakan GPS & sensor BLE tetap
/// berjalan saat layar mati atau aplikasi diminimalkan.
class RideForegroundService {
  RideForegroundService();

  static const int _serviceId = 1001;
  static const String _channelId = 'gowesspeed_tracking';
  static const String _channelName = 'Pelacakan Gowes';
  static const String _channelDescription =
      'Menampilkan status kecepatan, jarak, dan durasi selama sesi gowes aktif.';

  bool _initialized = false;
  DateTime? _lastNotificationUpdate;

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
    await _setWakelock(true);
    if (!isSupported) return;

    init();
    final isRunning = await FlutterForegroundTask.isRunningService;
    final text = _formatNotificationText(
      speedKmh: speedKmh,
      distanceKm: distanceKm,
      elapsed: elapsed,
      isPaused: false,
    );

    if (isRunning) {
      await FlutterForegroundTask.updateService(
        notificationTitle: 'GowesSpeed • Tracking Aktif',
        notificationText: text,
      );
      return;
    }

    await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: const [
        ForegroundServiceTypes.location,
        ForegroundServiceTypes.connectedDevice,
      ],
      notificationTitle: 'GowesSpeed • Tracking Aktif',
      notificationText: text,
      callback: rideForegroundStartCallback,
    );
    _lastNotificationUpdate = DateTime.now();
  }

  Future<void> updateNotification({
    required double speedKmh,
    required double distanceKm,
    required Duration elapsed,
    bool isPaused = false,
    bool force = false,
  }) async {
    if (!isSupported) return;

    final now = DateTime.now();
    if (!force &&
        _lastNotificationUpdate != null &&
        now.difference(_lastNotificationUpdate!) < const Duration(seconds: 2)) {
      return;
    }

    final isRunning = await FlutterForegroundTask.isRunningService;
    if (!isRunning) return;

    _lastNotificationUpdate = now;
    await FlutterForegroundTask.updateService(
      notificationTitle: isPaused
          ? 'GowesSpeed • Dijeda'
          : 'GowesSpeed • Tracking Aktif',
      notificationText: _formatNotificationText(
        speedKmh: speedKmh,
        distanceKm: distanceKm,
        elapsed: elapsed,
        isPaused: isPaused,
      ),
    );
  }

  Future<void> stopTracking() async {
    await _setWakelock(false);
    if (!isSupported) return;

    final isRunning = await FlutterForegroundTask.isRunningService;
    if (isRunning) {
      await FlutterForegroundTask.stopService();
    }
    _lastNotificationUpdate = null;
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

  String _formatNotificationText({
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
