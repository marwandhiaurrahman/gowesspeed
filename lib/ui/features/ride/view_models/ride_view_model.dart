import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../../data/repositories/ride_session_repository.dart';
import '../../../../data/services/ble_csc_service.dart';
import '../../../../data/services/ble_heart_rate_service.dart';
import '../../../../data/services/csc_parser.dart';
import '../../../../data/services/gps_tracking_service.dart';
import '../../../../data/services/permission_service.dart';
import '../../../../data/services/ride_foreground_service.dart';
import '../../../../domain/models/ride_models.dart';

enum ScanStartResult {
  started,
  permissionDenied,
  bluetoothDisabled,
  alreadyScanning,
}

class RideViewModel extends ChangeNotifier {
  RideViewModel({
    this._permissionService = const PermissionService(),
    RideForegroundService? foregroundService,
    BleCscService? bleCscService,
    BleHeartRateService? bleHeartRateService,
    GpsTrackingService? gpsTrackingService,
    RideSessionRepository? sessionRepository,
  }) : _foregroundService = foregroundService ?? RideForegroundService(),
       _bleCscService = bleCscService ?? BleCscService(),
       _bleHeartRateService = bleHeartRateService ?? BleHeartRateService(),
       _gpsTrackingService = gpsTrackingService ?? GpsTrackingService(),
       _sessionRepository = sessionRepository ?? RideSessionRepository() {
    if (isHardwareMode) {
      _sensors = const [];
      _sessions = const [];
      _telemetry = const RideTelemetry(status: RideStatus.idle);
      _initHardwareListeners();
      unawaited(loadSessions());
      unawaited(locateCurrentPosition());
    }
  }

  final PermissionService _permissionService;
  final RideForegroundService _foregroundService;
  final BleCscService _bleCscService;
  final BleHeartRateService _bleHeartRateService;
  final GpsTrackingService _gpsTrackingService;
  final RideSessionRepository _sessionRepository;

  bool get isHardwareMode =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  StreamSubscription<List<SensorDevice>>? _bleScanSub;
  StreamSubscription<CscMetrics>? _bleMetricsSub;
  StreamSubscription<String?>? _bleConnectedSub;
  StreamSubscription<List<SensorDevice>>? _watchScanSub;
  StreamSubscription<SmartwatchState>? _watchStateSub;
  StreamSubscription<GpsTrackPoint>? _gpsTrackSub;

  double _latestBleSpeedKmh = 0;
  int _latestBleCadenceRpm = 0;
  bool _hasBleWheelData = false;
  bool _hasBleCrankData = false;
  CscSensorMode _cscSensorMode = CscSensorMode.auto;
  CscSensorMode get cscSensorMode => _cscSensorMode;

  /// Mode efektif sensor saat ini (untuk tampilan & sumber kecepatan).
  CscSensorMode get effectiveCscMode {
    if (_cscSensorMode != CscSensorMode.auto) return _cscSensorMode;
    if (_hasBleCrankData && !_hasBleWheelData) return CscSensorMode.cadence;
    if (_hasBleWheelData && !_hasBleCrankData) return CscSensorMode.speed;
    return CscSensorMode.auto;
  }

  void setCscSensorMode(CscSensorMode mode) {
    _cscSensorMode = mode;
    notifyListeners();
  }
  int _latestHeartRateBpm = 0;
  int _heartRateSum = 0;
  int _heartRateSamples = 0;
  int _maxHeartRateBpm = 0;
  double _latestGpsSpeedKmh = 0;
  double _elevationGainAccumulatorM = 0;

  static const List<LatLng> _demoLoopWaypoints = [
    LatLng(-6.2186, 106.8025),
    LatLng(-6.2155, 106.8048),
    LatLng(-6.2128, 106.8070),
    LatLng(-6.2102, 106.8092),
    LatLng(-6.2122, 106.8118),
    LatLng(-6.2165, 106.8102),
    LatLng(-6.2202, 106.8080),
    LatLng(-6.2225, 106.8050),
    LatLng(-6.2210, 106.8016),
    LatLng(-6.2186, 106.8025),
  ];

  Timer? _timer;
  final Random _random = Random();
  static const Distance _distance = Distance();
  int _routeSegmentIndex = 0;
  double _routeSegmentT = 0.0;

  RideTelemetry _telemetry = RideTelemetry(
    speedHistory: const [0, 12, 18, 22, 25, 24, 27, 29, 28, 26],
    cadenceHistory: const [0, 62, 74, 80, 84, 82, 88, 90, 87, 85],
    routePoints: _demoLoopWaypoints.sublist(0, 5),
    currentPosition: _demoLoopWaypoints[4],
    headingDeg: (_distance.bearing(
              _demoLoopWaypoints[3],
              _demoLoopWaypoints[4],
            ) +
            360.0) %
        360.0,
  );
  RideTelemetry get telemetry => _telemetry;

  int _wheelCircumferenceMm = 2105; // Standard 700x25c
  int get wheelCircumferenceMm => _wheelCircumferenceMm;

  bool _isScanning = false;
  bool get isScanning => _isScanning;

  bool _isScanningWatches = false;
  bool get isScanningWatches => _isScanningWatches;

  bool _showAllBleDevices = false;
  bool get showAllBleDevices => _showAllBleDevices;

  List<SensorDevice> _watchDevices = const [];
  List<SensorDevice> get watchDevices => _watchDevices;

  SmartwatchState _smartwatchState = const SmartwatchState();
  SmartwatchState get smartwatchState => _smartwatchState;

  AppPermissionStatus _permissionStatus =
      const AppPermissionStatus.unsupported();
  AppPermissionStatus get permissionStatus => _permissionStatus;

  bool _isRequestingPermissions = false;
  bool get isRequestingPermissions => _isRequestingPermissions;

  bool _hasCheckedPermissions = false;
  bool get hasCheckedPermissions => _hasCheckedPermissions;

  double _speedSum = 0;
  int _cadenceSum = 0;
  int _sampleCount = 0;

  List<SensorDevice> _sensors = const [
    SensorDevice(
      id: 'csc-01',
      name: 'Magene S3+ Speed/Cadence',
      type: SensorType.speedAndCadence,
      isConnected: true,
      rssi: -58,
      batteryPercent: 86,
    ),
    SensorDevice(
      id: 'cad-02',
      name: 'CooSpo BK467 Cadence',
      type: SensorType.cadence,
      isConnected: false,
      rssi: -71,
      batteryPercent: 64,
    ),
    SensorDevice(
      id: 'spd-03',
      name: 'Garmin Speed Sensor 2',
      type: SensorType.speed,
      isConnected: false,
      rssi: -79,
      batteryPercent: 92,
    ),
  ];
  List<SensorDevice> get sensors => _sensors;

  List<RideSession> _sessions = const [
    RideSession(
      id: 'ride-1',
      title: 'Gowes Pagi Car Free Day',
      dateLabel: 'Hari ini • 06:15',
      distanceKm: 28.4,
      duration: Duration(hours: 1, minutes: 4),
      avgSpeedKmh: 26.6,
      avgCadenceRpm: 84,
      elevationGainM: 145,
    ),
    RideSession(
      id: 'ride-2',
      title: 'Tempo Ride Lingkar Luar',
      dateLabel: '2 hari lalu • 16:40',
      distanceKm: 42.1,
      duration: Duration(hours: 1, minutes: 29),
      avgSpeedKmh: 28.4,
      avgCadenceRpm: 88,
      elevationGainM: 290,
    ),
    RideSession(
      id: 'ride-3',
      title: 'Recovery Ride Taman Kota',
      dateLabel: '5 hari lalu • 07:05',
      distanceKm: 18.7,
      duration: Duration(minutes: 49),
      avgSpeedKmh: 22.9,
      avgCadenceRpm: 76,
      elevationGainM: 68,
    ),
  ];
  List<RideSession> get sessions => _sessions;

  bool get hasConnectedSensor => _sensors.any((s) => s.isConnected);

  SensorDevice? get primaryConnectedSensor {
    for (final sensor in _sensors) {
      if (sensor.isConnected) return sensor;
    }
    return null;
  }

  void _initHardwareListeners() {
    _bleScanSub = _bleCscService.discoveredSensors.listen((devices) {
      _sensors = devices;
      notifyListeners();
    });

    _bleConnectedSub = _bleCscService.connectedDeviceIdStream.listen((id) {
      _sensors = _sensors
          .map((sensor) => sensor.copyWith(isConnected: sensor.id == id))
          .toList();
      if (id == null) {
        _latestBleSpeedKmh = 0;
        _latestBleCadenceRpm = 0;
        _hasBleWheelData = false;
        _hasBleCrankData = false;
        if (_telemetry.status == RideStatus.idle) {
          _telemetry = _copyTelemetry(speedKmh: 0, cadenceRpm: 0);
        }
      }
      notifyListeners();
    });

    _bleMetricsSub = _bleCscService.metricsStream.listen((metrics) {
      _latestBleSpeedKmh = metrics.speedKmh;
      _latestBleCadenceRpm = metrics.cadenceRpm;
      if (metrics.hasWheelData) {
        _hasBleWheelData = true;
      }
      if (metrics.hasCrankData) {
        _hasBleCrankData = true;
      }

      if (_telemetry.status == RideStatus.idle) {
        // Izinkan pengecekan langsung sensor cadence (dan speed roda bila ada)
        // saat standby tanpa merekam jarak, durasi, atau rute.
        final nextSpeed = _hasBleWheelData
            ? _latestBleSpeedKmh
            : _telemetry.speedKmh;
        if (_telemetry.cadenceRpm != _latestBleCadenceRpm ||
            _telemetry.speedKmh != nextSpeed) {
          _telemetry = _copyTelemetry(
            speedKmh: nextSpeed,
            cadenceRpm: _latestBleCadenceRpm,
          );
          notifyListeners();
        }
        return;
      }

      if (_telemetry.status == RideStatus.recording &&
          (metrics.wheelDistanceDeltaM > 0 ||
              metrics.hasCrankData ||
              _telemetry.cadenceRpm != _latestBleCadenceRpm)) {
        final nextDistanceKm =
            _telemetry.distanceKm + (metrics.wheelDistanceDeltaM / 1000.0);
        _telemetry = _copyTelemetry(
          speedKmh: _activeSpeedKmh(),
          cadenceRpm: _latestBleCadenceRpm,
          distanceKm: nextDistanceKm,
        );
        notifyListeners();
      }
    });

    _watchScanSub = _bleHeartRateService.discoveredWatches.listen((devices) {
      _watchDevices = devices;
      notifyListeners();
    });

    _watchStateSub = _bleHeartRateService.stateStream.listen((watchState) {
      _smartwatchState = watchState;
      _latestHeartRateBpm = watchState.heartRateBpm;
      _watchDevices = _watchDevices
          .map(
            (d) => d.copyWith(
              isConnected: d.id == watchState.connectedDeviceId,
            ),
          )
          .toList();

      if (_telemetry.status == RideStatus.idle) {
        if (_telemetry.heartRateBpm != _latestHeartRateBpm) {
          _telemetry = _copyTelemetry(heartRateBpm: _latestHeartRateBpm);
        }
      } else if (_telemetry.status == RideStatus.recording) {
        if (_latestHeartRateBpm > 0) {
          _heartRateSum += _latestHeartRateBpm;
          _heartRateSamples++;
          if (_latestHeartRateBpm > _maxHeartRateBpm) {
            _maxHeartRateBpm = _latestHeartRateBpm;
          }
        }
        _telemetry = _copyTelemetry(
          heartRateBpm: _latestHeartRateBpm,
          avgHeartRateBpm: _heartRateSamples > 0
              ? (_heartRateSum / _heartRateSamples).round()
              : 0,
          maxHeartRateBpm: _maxHeartRateBpm,
        );
      }
      notifyListeners();
    });

    _gpsTrackSub = _gpsTrackingService.trackStream.listen((point) {
      _latestGpsSpeedKmh = point.speedKmh;
      final nextHeading = point.headingDeg ?? _telemetry.headingDeg;
      if (_telemetry.status == RideStatus.idle) {
        _telemetry = _copyTelemetry(
          currentPosition: point.position,
          headingDeg: nextHeading,
        );
        notifyListeners();
        return;
      }
      if (_telemetry.status != RideStatus.recording) return;

      final nextRoutePoints = [..._telemetry.routePoints, point.position];
      if (nextRoutePoints.length > 500) {
        nextRoutePoints.removeAt(0);
      }

      // Gunakan jarak GPS jika tidak ada sensor roda BLE yang terhubung.
      final distanceDeltaKm = _hasBleWheelData
          ? 0.0
          : (point.distanceDeltaM / 1000.0);
      _elevationGainAccumulatorM += point.elevationGainDeltaM;

      _telemetry = _copyTelemetry(
        speedKmh: _activeSpeedKmh(),
        distanceKm: _telemetry.distanceKm + distanceDeltaKm,
        elevationGainM: _elevationGainAccumulatorM.round(),
        gradePercent: point.gradePercent,
        routePoints: nextRoutePoints,
        currentPosition: point.position,
        headingDeg: nextHeading,
      );
      notifyListeners();
    });
  }

  double _activeSpeedKmh() {
    final useWheelSpeed =
        _hasBleWheelData &&
        hasConnectedSensor &&
        _cscSensorMode != CscSensorMode.cadence;
    if (useWheelSpeed) {
      return _latestBleSpeedKmh;
    }
    return _latestGpsSpeedKmh;
  }

  Future<void> locateCurrentPosition({
    bool requestPermissionIfNeeded = false,
  }) async {
    if (!isHardwareMode || _telemetry.status != RideStatus.idle) return;

    var status = await _permissionService.checkStatus();
    _permissionStatus = status;
    _hasCheckedPermissions = true;

    if (!status.locationGranted) {
      if (!requestPermissionIfNeeded) {
        notifyListeners();
        return;
      }
      status = await requestPermissions();
      if (!status.locationGranted) {
        return;
      }
    }

    final lastKnown = await _gpsTrackingService.getLastKnownPosition();
    if (lastKnown != null &&
        _telemetry.status == RideStatus.idle &&
        _telemetry.currentPosition == null) {
      _telemetry = _copyTelemetry(currentPosition: lastKnown);
      notifyListeners();
    }

    final current = await _gpsTrackingService.getCurrentPosition();
    if (current != null && _telemetry.status == RideStatus.idle) {
      _telemetry = _copyTelemetry(currentPosition: current);
      notifyListeners();
    }
  }

  void startRide() {
    if (_telemetry.status == RideStatus.recording) return;

    if (_telemetry.status == RideStatus.idle) {
      _speedSum = 0;
      _cadenceSum = 0;
      _sampleCount = 0;
      _heartRateSum = 0;
      _heartRateSamples = 0;
      _maxHeartRateBpm = 0;
      _routeSegmentIndex = 0;
      _routeSegmentT = 0.0;
      _elevationGainAccumulatorM = 0;
      _latestGpsSpeedKmh = 0;

      final startPoint = isHardwareMode
          ? _telemetry.currentPosition
          : _demoLoopWaypoints.first;
      _telemetry = RideTelemetry(
        status: RideStatus.recording,
        speedHistory: const [0],
        cadenceHistory: const [0],
        routePoints: isHardwareMode
            ? (startPoint != null ? [startPoint] : const [])
            : [startPoint!],
        currentPosition: startPoint,
        headingDeg: isHardwareMode
            ? _telemetry.headingDeg
            : (_distance.bearing(
                      _demoLoopWaypoints[0],
                      _demoLoopWaypoints[1],
                    ) +
                    360.0) %
                360.0,
      );
    } else {
      _telemetry = _copyTelemetry(status: RideStatus.recording);
    }

    _timer?.cancel();
    if (isHardwareMode) {
      unawaited(_gpsTrackingService.startTracking());
      _bleHeartRateService.startAutoSync();
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _tickHardware(),
      );
    } else {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tickDemo());
    }

    unawaited(
      _foregroundService.startTracking(
        speedKmh: _telemetry.speedKmh,
        distanceKm: _telemetry.distanceKm,
        elapsed: _telemetry.elapsed,
      ),
    );
    notifyListeners();
  }

  void pauseRide() {
    if (_telemetry.status != RideStatus.recording) return;
    _timer?.cancel();
    if (isHardwareMode) {
      unawaited(_gpsTrackingService.stopTracking());
      _bleHeartRateService.stopAutoSync();
    }
    _telemetry = _copyTelemetry(
      status: RideStatus.paused,
      speedKmh: 0,
      cadenceRpm: 0,
    );
    unawaited(
      _foregroundService.updateNotification(
        speedKmh: 0,
        distanceKm: _telemetry.distanceKm,
        elapsed: _telemetry.elapsed,
        isPaused: true,
        force: true,
      ),
    );
    notifyListeners();
  }

  Future<void> loadSessions() async {
    if (!_sessionRepository.isSupported) return;
    try {
      final loaded = await _sessionRepository.loadSessions();
      _sessions = loaded;
      notifyListeners();
    } catch (_) {
      // Abaikan kegagalan baca database agar UI tetap responsif.
    }
  }

  Future<void> deleteSession(String id) async {
    _sessions = _sessions.where((session) => session.id != id).toList();
    notifyListeners();
    if (_sessionRepository.isSupported) {
      await _sessionRepository.deleteSession(id);
    }
  }

  void stopAndSaveRide() {
    _timer?.cancel();
    if (isHardwareMode) {
      unawaited(_gpsTrackingService.stopTracking());
      _bleHeartRateService.stopAutoSync();
    }
    unawaited(_foregroundService.stopTracking());
    if (_telemetry.elapsed.inSeconds > 0 && _telemetry.distanceKm > 0) {
      final now = DateTime.now();
      final hour = now.hour.toString().padLeft(2, '0');
      final minute = now.minute.toString().padLeft(2, '0');
      final newSession = RideSession(
        id: 'ride-${now.millisecondsSinceEpoch}',
        title: 'Sesi Gowes Baru',
        dateLabel: '${now.day}/${now.month}/${now.year} • $hour:$minute',
        distanceKm: _telemetry.distanceKm,
        duration: _telemetry.elapsed,
        avgSpeedKmh: _telemetry.avgSpeedKmh,
        avgCadenceRpm: _telemetry.avgCadenceRpm,
        elevationGainM: _telemetry.elevationGainM,
      );
      _sessions = [newSession, ..._sessions];
      unawaited(_sessionRepository.saveSession(newSession));
    }

    _speedSum = 0;
    _cadenceSum = 0;
    _sampleCount = 0;
    _heartRateSum = 0;
    _heartRateSamples = 0;
    _maxHeartRateBpm = 0;
    _routeSegmentIndex = 0;
    _routeSegmentT = 0.0;
    _telemetry = isHardwareMode
        ? RideTelemetry(
            status: RideStatus.idle,
            heartRateBpm: _latestHeartRateBpm,
            currentPosition: _telemetry.currentPosition,
            headingDeg: _telemetry.headingDeg,
          )
        : RideTelemetry(
            status: RideStatus.idle,
            speedHistory: const [0, 12, 18, 22, 25, 24, 27, 29, 28, 26],
            cadenceHistory: const [0, 62, 74, 80, 84, 82, 88, 90, 87, 85],
            routePoints: _demoLoopWaypoints.sublist(0, 5),
            currentPosition: _demoLoopWaypoints[4],
            headingDeg: (_distance.bearing(
                      _demoLoopWaypoints[3],
                      _demoLoopWaypoints[4],
                    ) +
                    360.0) %
                360.0,
          );
    if (isHardwareMode) {
      unawaited(locateCurrentPosition());
    }
    notifyListeners();
  }

  void toggleSensorConnection(String id) {
    if (isHardwareMode) {
      final isAlreadyConnected = _bleCscService.connectedDeviceId == id;
      if (isAlreadyConnected) {
        unawaited(_bleCscService.disconnect());
      } else {
        unawaited(_bleCscService.connect(id));
      }
      return;
    }

    _sensors = _sensors
        .map(
          (sensor) => sensor.id == id
              ? sensor.copyWith(isConnected: !sensor.isConnected)
              : sensor,
        )
        .toList();
    notifyListeners();
  }

  Future<void> refreshPermissions() async {
    _permissionStatus = await _permissionService.checkStatus();
    _hasCheckedPermissions = true;
    notifyListeners();
    if (_permissionStatus.locationGranted &&
        _telemetry.status == RideStatus.idle) {
      unawaited(locateCurrentPosition());
    }
  }

  Future<AppPermissionStatus> requestPermissions() async {
    if (_isRequestingPermissions) return _permissionStatus;
    _isRequestingPermissions = true;
    notifyListeners();
    try {
      _permissionStatus = await _permissionService.requestTrackingPermissions();
      _hasCheckedPermissions = true;
      return _permissionStatus;
    } finally {
      _isRequestingPermissions = false;
      notifyListeners();
      if (_permissionStatus.locationGranted &&
          _telemetry.status == RideStatus.idle) {
        unawaited(locateCurrentPosition());
      }
    }
  }

  Future<void> openPermissionSettings() async {
    await _permissionService.openAppSettingsPage();
  }

  Future<bool> turnOnBluetooth() async {
    return _bleCscService.turnOnBluetooth();
  }

  Future<ScanStartResult> triggerScan() async {
    if (_isScanning) return ScanStartResult.alreadyScanning;

    final status = await _permissionService.checkStatus();
    _permissionStatus = status;
    _hasCheckedPermissions = true;
    if (!status.hasCoreTrackingPermissions) {
      final updated = await requestPermissions();
      if (!updated.hasCoreTrackingPermissions) {
        return ScanStartResult.permissionDenied;
      }
    }

    if (isHardwareMode) {
      final btEnabled = await _bleCscService.isBluetoothEnabled();
      if (!btEnabled) {
        return ScanStartResult.bluetoothDisabled;
      }
      if (_isScanningWatches) {
        await _bleHeartRateService.stopScan();
        _isScanningWatches = false;
      }
    }

    _isScanning = true;
    notifyListeners();
    if (isHardwareMode) {
      try {
        await _bleCscService.startScan(timeout: const Duration(seconds: 8));
      } catch (_) {
        // Biarkan UI keluar dari status scanning bila adapter Bluetooth mati.
      }
      Future<void>.delayed(const Duration(seconds: 8), () {
        _isScanning = false;
        notifyListeners();
      });
      return ScanStartResult.started;
    }

    Future<void>.delayed(const Duration(seconds: 2), () {
      _isScanning = false;
      notifyListeners();
    });
    return ScanStartResult.started;
  }

  void setShowAllBleDevices(bool value) {
    _showAllBleDevices = value;
    notifyListeners();
  }

  Future<void> queryEastApexInfo() async {
    if (!isHardwareMode) return;
    await _bleHeartRateService.queryEastApexInfo();
  }

  Future<void> testHeartRate() async {
    if (isHardwareMode) {
      await _bleHeartRateService.testHeartRate();
      return;
    }

    // Preview mode (web): simulasi pengujian detak jantung.
    _smartwatchState = SmartwatchState(
      connectedDeviceId: _smartwatchState.connectedDeviceId,
      connectedDeviceName: _smartwatchState.connectedDeviceName,
      isEastApexProtocol: _smartwatchState.isEastApexProtocol,
      isTestingHeartRate: true,
      batteryPercent: _smartwatchState.batteryPercent,
      services: _smartwatchState.services,
      statusMessage:
          'Memeriksa detak jantung (mode preview)...',
    );
    notifyListeners();

    await Future<void>.delayed(const Duration(seconds: 2));
    _latestHeartRateBpm = 78;
    _telemetry = _copyTelemetry(heartRateBpm: 78);
    _smartwatchState = SmartwatchState(
      connectedDeviceId: _smartwatchState.connectedDeviceId,
      connectedDeviceName: _smartwatchState.connectedDeviceName,
      isEastApexProtocol: _smartwatchState.isEastApexProtocol,
      isTestingHeartRate: false,
      heartRateBpm: 78,
      batteryPercent: _smartwatchState.batteryPercent,
      services: _smartwatchState.services,
      statusMessage: 'Detak jantung terbaca: 78 BPM (mode preview).',
    );
    notifyListeners();
  }

  Future<ScanStartResult> triggerWatchScan() async {
    if (_isScanningWatches) return ScanStartResult.alreadyScanning;

    final status = await _permissionService.checkStatus();
    _permissionStatus = status;
    _hasCheckedPermissions = true;
    if (!status.hasCoreTrackingPermissions) {
      final updated = await requestPermissions();
      if (!updated.hasCoreTrackingPermissions) {
        return ScanStartResult.permissionDenied;
      }
    }

    if (isHardwareMode) {
      final btEnabled = await _bleCscService.isBluetoothEnabled();
      if (!btEnabled) {
        return ScanStartResult.bluetoothDisabled;
      }
      if (_isScanning) {
        await _bleCscService.stopScan();
        _isScanning = false;
      }
    }

    _isScanningWatches = true;
    notifyListeners();

    if (isHardwareMode) {
      try {
        await _bleHeartRateService.startScan(
          showAllDevices: _showAllBleDevices,
          timeout: const Duration(seconds: 8),
        );
      } catch (_) {
        // Biarkan UI keluar dari status scanning bila adapter Bluetooth mati.
      }
      Future<void>.delayed(const Duration(seconds: 8), () {
        _isScanningWatches = false;
        notifyListeners();
      });
      return ScanStartResult.started;
    }

    // Preview mode (web): tampilkan simulasi Haylou Solar Neo LS21.
    Future<void>.delayed(const Duration(milliseconds: 800), () {
      _watchDevices = const [
        SensorDevice(
          id: 'haylou-ls21-demo',
          name: 'Haylou Solar Neo (LS21)',
          type: SensorType.smartwatch,
          isConnected: false,
          rssi: -52,
          batteryPercent: 84,
        ),
      ];
      _isScanningWatches = false;
      notifyListeners();
    });
    return ScanStartResult.started;
  }

  void toggleWatchConnection(String id) {
    if (isHardwareMode) {
      final isAlreadyConnected = _bleHeartRateService.connectedDeviceId == id;
      if (isAlreadyConnected) {
        unawaited(_bleHeartRateService.disconnect());
      } else {
        SensorDevice? match;
        for (final d in _watchDevices) {
          if (d.id == id) {
            match = d;
            break;
          }
        }
        unawaited(
          _bleHeartRateService.connect(id, fallbackName: match?.name),
        );
      }
      return;
    }

    // Preview mode (web)
    final isCurrentlyConnected = _smartwatchState.connectedDeviceId == id;
    if (isCurrentlyConnected) {
      _smartwatchState = const SmartwatchState(
        statusMessage: 'Koneksi smartwatch terputus (mode preview).',
      );
      _latestHeartRateBpm = 0;
    } else {
      _smartwatchState = const SmartwatchState(
        connectedDeviceId: 'haylou-ls21-demo',
        connectedDeviceName: 'Haylou Solar Neo (LS21)',
        hasHeartRateService: false,
        heartRateBpm: 0,
        batteryPercent: 84,
        services: [
          GattServiceInfo(
            uuid: '1800',
            label: 'Generic Access',
            characteristics: [
              GattCharacteristicInfo(uuid: '2A00', properties: ['READ']),
            ],
          ),
          GattServiceInfo(
            uuid: '180F',
            label: 'Battery Service',
            characteristics: [
              GattCharacteristicInfo(
                uuid: '2A19',
                properties: ['READ', 'NOTIFY'],
              ),
            ],
          ),
        ],
        statusMessage:
            'Mode preview Web aktif. Jalankan di HP Android untuk memindai UUID asli Haylou Solar Neo LS21.',
      );
    }
    _watchDevices = _watchDevices
        .map(
          (d) => d.copyWith(
            isConnected: d.id == _smartwatchState.connectedDeviceId,
          ),
        )
        .toList();
    notifyListeners();
  }

  void updateWheelCircumference(int mm) {
    _wheelCircumferenceMm = mm;
    _bleCscService.updateWheelCircumference(mm);
    notifyListeners();
  }

  void _tickHardware() {
    final nextElapsed = _telemetry.elapsed + const Duration(seconds: 1);
    final currentSpeed = _activeSpeedKmh();
    final currentCadence = hasConnectedSensor ? _latestBleCadenceRpm : 0;

    _sampleCount++;
    _speedSum += currentSpeed;
    _cadenceSum += currentCadence;

    final maxSpeed = max(_telemetry.maxSpeedKmh, currentSpeed);
    final nextSpeedHistory = [..._telemetry.speedHistory, currentSpeed];
    if (nextSpeedHistory.length > 24) {
      nextSpeedHistory.removeAt(0);
    }

    final nextCadenceHistory = [
      ..._telemetry.cadenceHistory,
      currentCadence.toDouble(),
    ];
    if (nextCadenceHistory.length > 24) {
      nextCadenceHistory.removeAt(0);
    }

    _telemetry = _copyTelemetry(
      status: RideStatus.recording,
      elapsed: nextElapsed,
      speedKmh: currentSpeed,
      avgSpeedKmh: _speedSum / _sampleCount,
      maxSpeedKmh: maxSpeed,
      cadenceRpm: currentCadence,
      avgCadenceRpm: (_cadenceSum / _sampleCount).round(),
      speedHistory: nextSpeedHistory,
      cadenceHistory: nextCadenceHistory,
    );
    unawaited(
      _foregroundService.updateNotification(
        speedKmh: currentSpeed,
        distanceKm: _telemetry.distanceKm,
        elapsed: nextElapsed,
      ),
    );
    notifyListeners();
  }

  void _tickDemo() {
    final nextElapsed = _telemetry.elapsed + const Duration(seconds: 1);
    final wave = sin(nextElapsed.inSeconds / 6.0);
    final simulatedSpeed = (26.5 + wave * 5.2 + (_random.nextDouble() - 0.5) * 1.4)
        .clamp(8.0, 46.0);
    final simulatedCadence = (84 + (wave * 11).round() + _random.nextInt(5) - 2)
        .clamp(45, 118);

    _sampleCount++;
    _speedSum += simulatedSpeed;
    _cadenceSum += simulatedCadence;

    final distanceDeltaKm = simulatedSpeed / 3600.0;
    final maxSpeed = max(_telemetry.maxSpeedKmh, simulatedSpeed);
    final elevationDelta = (nextElapsed.inSeconds % 9 == 0) ? 1 : 0;

    final nextSpeedHistory = [..._telemetry.speedHistory, simulatedSpeed];
    if (nextSpeedHistory.length > 24) {
      nextSpeedHistory.removeAt(0);
    }

    final nextCadenceHistory = [
      ..._telemetry.cadenceHistory,
      simulatedCadence.toDouble(),
    ];
    if (nextCadenceHistory.length > 24) {
      nextCadenceHistory.removeAt(0);
    }

    final nextPosition = _advanceDemoPosition();
    final segmentStart = _demoLoopWaypoints[_routeSegmentIndex];
    final segmentEnd = _demoLoopWaypoints[_routeSegmentIndex + 1];
    final nextHeading =
        (_distance.bearing(segmentStart, segmentEnd) + 360.0) % 360.0;
    final nextRoutePoints = [..._telemetry.routePoints, nextPosition];
    if (nextRoutePoints.length > 250) {
      nextRoutePoints.removeAt(0);
    }

    // Simulated rolling gradient (-4% downhill to +10% climb)
    final simulatedGrade = (sin(nextElapsed.inSeconds / 9.0) * 6.5 + 2.0)
        .clamp(-6.0, 14.0);

    _telemetry = RideTelemetry(
      status: RideStatus.recording,
      elapsed: nextElapsed,
      speedKmh: simulatedSpeed,
      avgSpeedKmh: _speedSum / _sampleCount,
      maxSpeedKmh: maxSpeed,
      cadenceRpm: simulatedCadence,
      avgCadenceRpm: (_cadenceSum / _sampleCount).round(),
      distanceKm: _telemetry.distanceKm + distanceDeltaKm,
      elevationGainM: _telemetry.elevationGainM + elevationDelta,
      gradePercent: simulatedGrade,
      speedHistory: nextSpeedHistory,
      cadenceHistory: nextCadenceHistory,
      routePoints: nextRoutePoints,
      currentPosition: nextPosition,
      headingDeg: nextHeading,
    );
    unawaited(
      _foregroundService.updateNotification(
        speedKmh: simulatedSpeed,
        distanceKm: _telemetry.distanceKm,
        elapsed: nextElapsed,
      ),
    );
    notifyListeners();
  }

  LatLng _advanceDemoPosition() {
    _routeSegmentT += 0.25;
    if (_routeSegmentT >= 1.0) {
      _routeSegmentT = 0.0;
      _routeSegmentIndex =
          (_routeSegmentIndex + 1) % (_demoLoopWaypoints.length - 1);
    }
    final start = _demoLoopWaypoints[_routeSegmentIndex];
    final end = _demoLoopWaypoints[_routeSegmentIndex + 1];
    final lat = start.latitude + (end.latitude - start.latitude) * _routeSegmentT;
    final lng =
        start.longitude + (end.longitude - start.longitude) * _routeSegmentT;
    return LatLng(lat, lng);
  }

  RideTelemetry _copyTelemetry({
    RideStatus? status,
    Duration? elapsed,
    double? speedKmh,
    double? avgSpeedKmh,
    double? maxSpeedKmh,
    int? cadenceRpm,
    int? avgCadenceRpm,
    double? distanceKm,
    int? elevationGainM,
    double? gradePercent,
    int? heartRateBpm,
    int? avgHeartRateBpm,
    int? maxHeartRateBpm,
    List<double>? speedHistory,
    List<double>? cadenceHistory,
    List<LatLng>? routePoints,
    LatLng? currentPosition,
    double? headingDeg,
  }) {
    return RideTelemetry(
      status: status ?? _telemetry.status,
      elapsed: elapsed ?? _telemetry.elapsed,
      speedKmh: speedKmh ?? _telemetry.speedKmh,
      avgSpeedKmh: avgSpeedKmh ?? _telemetry.avgSpeedKmh,
      maxSpeedKmh: maxSpeedKmh ?? _telemetry.maxSpeedKmh,
      cadenceRpm: cadenceRpm ?? _telemetry.cadenceRpm,
      avgCadenceRpm: avgCadenceRpm ?? _telemetry.avgCadenceRpm,
      distanceKm: distanceKm ?? _telemetry.distanceKm,
      elevationGainM: elevationGainM ?? _telemetry.elevationGainM,
      gradePercent: gradePercent ?? _telemetry.gradePercent,
      heartRateBpm: heartRateBpm ?? _telemetry.heartRateBpm,
      avgHeartRateBpm: avgHeartRateBpm ?? _telemetry.avgHeartRateBpm,
      maxHeartRateBpm: maxHeartRateBpm ?? _telemetry.maxHeartRateBpm,
      speedHistory: speedHistory ?? _telemetry.speedHistory,
      cadenceHistory: cadenceHistory ?? _telemetry.cadenceHistory,
      routePoints: routePoints ?? _telemetry.routePoints,
      currentPosition: currentPosition ?? _telemetry.currentPosition,
      headingDeg: headingDeg ?? _telemetry.headingDeg,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_bleScanSub?.cancel());
    unawaited(_bleMetricsSub?.cancel());
    unawaited(_bleConnectedSub?.cancel());
    unawaited(_watchScanSub?.cancel());
    unawaited(_watchStateSub?.cancel());
    unawaited(_gpsTrackSub?.cancel());
    unawaited(_bleCscService.dispose());
    unawaited(_bleHeartRateService.dispose());
    unawaited(_gpsTrackingService.dispose());
    unawaited(_sessionRepository.close());
    unawaited(_foregroundService.stopTracking());
    super.dispose();
  }
}
