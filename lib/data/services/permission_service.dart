import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// Ringkasan status izin yang dibutuhkan GowesSpeed untuk pelacakan BLE & GPS.
class AppPermissionStatus {
  const AppPermissionStatus({
    required this.bluetoothScanGranted,
    required this.bluetoothConnectGranted,
    required this.locationGranted,
    required this.notificationGranted,
    this.permanentlyDenied = false,
  });

  /// Status default untuk platform non-Android (mis. Web preview).
  const AppPermissionStatus.unsupported()
      : bluetoothScanGranted = true,
        bluetoothConnectGranted = true,
        locationGranted = true,
        notificationGranted = true,
        permanentlyDenied = false;

  final bool bluetoothScanGranted;
  final bool bluetoothConnectGranted;
  final bool locationGranted;
  final bool notificationGranted;
  final bool permanentlyDenied;

  /// Semua izin inti untuk BLE + GPS sudah aktif.
  bool get hasCoreTrackingPermissions =>
      bluetoothScanGranted && bluetoothConnectGranted && locationGranted;

  /// Semua izin (termasuk notifikasi Foreground Service) sudah aktif.
  bool get allGranted => hasCoreTrackingPermissions && notificationGranted;
}

/// Service terpusat untuk memeriksa dan meminta izin runtime Android.
class PermissionService {
  const PermissionService();

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<AppPermissionStatus> checkStatus() async {
    if (!_isAndroid) {
      return const AppPermissionStatus.unsupported();
    }

    final statuses = await Future.wait<PermissionStatus>([
      Permission.bluetoothScan.status,
      Permission.bluetoothConnect.status,
      Permission.locationWhenInUse.status,
      Permission.notification.status,
    ]);

    return _mapStatuses(statuses);
  }

  /// Meminta izin BLE (scan & connect), lokasi presisi, dan notifikasi
  /// Foreground Service sekaligus.
  Future<AppPermissionStatus> requestTrackingPermissions() async {
    if (!_isAndroid) {
      return const AppPermissionStatus.unsupported();
    }

    final results = await <Permission>[
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
      Permission.notification,
    ].request();

    final statuses = [
      results[Permission.bluetoothScan] ?? PermissionStatus.denied,
      results[Permission.bluetoothConnect] ?? PermissionStatus.denied,
      results[Permission.locationWhenInUse] ?? PermissionStatus.denied,
      results[Permission.notification] ?? PermissionStatus.denied,
    ];

    return _mapStatuses(statuses);
  }

  Future<bool> requestNotificationPermission() async {
    if (!_isAndroid) {
      return true;
    }

    final status = await Permission.notification.status;
    if (status.isGranted || status.isLimited) {
      return true;
    }

    final result = await Permission.notification.request();
    return result.isGranted || result.isLimited;
  }

  Future<bool> requestAudioStoragePermission() async {
    if (!_isAndroid) {
      return true;
    }

    // Android 13+ menggunakan Permission.audio (READ_MEDIA_AUDIO),
    // sedangkan Android 12 ke bawah menggunakan Permission.storage.
    final audioStatus = await Permission.audio.status;
    if (audioStatus.isGranted || audioStatus.isLimited) {
      return true;
    }

    final audioResult = await Permission.audio.request();
    if (audioResult.isGranted || audioResult.isLimited) {
      return true;
    }

    final storageResult = await Permission.storage.request();
    return storageResult.isGranted || storageResult.isLimited;
  }

  /// Meminta izin mikrofon untuk voice chat grup (LiveKit).
  Future<bool> requestMicrophonePermission() async {
    if (!_isAndroid) {
      return true;
    }

    final status = await Permission.microphone.status;
    if (status.isGranted || status.isLimited) {
      return true;
    }

    final result = await Permission.microphone.request();
    return result.isGranted || result.isLimited;
  }

  Future<bool> openAppSettingsPage() async {
    if (!_isAndroid) return false;
    return openAppSettings();
  }

  AppPermissionStatus _mapStatuses(List<PermissionStatus> statuses) {
    final scan = statuses[0];
    final connect = statuses[1];
    final location = statuses[2];
    final notification = statuses[3];

    bool isAllowed(PermissionStatus s) => s.isGranted || s.isLimited;

    return AppPermissionStatus(
      bluetoothScanGranted: isAllowed(scan),
      bluetoothConnectGranted: isAllowed(connect),
      locationGranted: isAllowed(location),
      notificationGranted: isAllowed(notification),
      permanentlyDenied: statuses.any((s) => s.isPermanentlyDenied),
    );
  }
}
