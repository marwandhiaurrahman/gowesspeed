import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../../domain/models/ride_models.dart';

class RideViewModel extends ChangeNotifier {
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
  int _routeSegmentIndex = 0;
  double _routeSegmentT = 0.0;

  RideTelemetry _telemetry = RideTelemetry(
    speedHistory: const [0, 12, 18, 22, 25, 24, 27, 29, 28, 26],
    cadenceHistory: const [0, 62, 74, 80, 84, 82, 88, 90, 87, 85],
    routePoints: _demoLoopWaypoints.sublist(0, 5),
    currentPosition: _demoLoopWaypoints[4],
  );
  RideTelemetry get telemetry => _telemetry;

  int _wheelCircumferenceMm = 2105; // Standard 700x25c
  int get wheelCircumferenceMm => _wheelCircumferenceMm;

  bool _isScanning = false;
  bool get isScanning => _isScanning;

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

  void startRide() {
    if (_telemetry.status == RideStatus.recording) return;

    if (_telemetry.status == RideStatus.idle) {
      _speedSum = 0;
      _cadenceSum = 0;
      _sampleCount = 0;
      _routeSegmentIndex = 0;
      _routeSegmentT = 0.0;
      final startPoint = _demoLoopWaypoints.first;
      _telemetry = RideTelemetry(
        status: RideStatus.recording,
        speedHistory: const [0],
        cadenceHistory: const [0],
        routePoints: [startPoint],
        currentPosition: startPoint,
      );
    } else {
      _telemetry = _copyTelemetry(status: RideStatus.recording);
    }

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tickDemo());
    notifyListeners();
  }

  void pauseRide() {
    if (_telemetry.status != RideStatus.recording) return;
    _timer?.cancel();
    _telemetry = _copyTelemetry(
      status: RideStatus.paused,
      speedKmh: 0,
      cadenceRpm: 0,
    );
    notifyListeners();
  }

  void stopAndSaveRide() {
    _timer?.cancel();
    if (_telemetry.elapsed.inSeconds > 0 && _telemetry.distanceKm > 0) {
      final newSession = RideSession(
        id: 'ride-${DateTime.now().millisecondsSinceEpoch}',
        title: 'Sesi Gowes Baru',
        dateLabel: 'Baru saja',
        distanceKm: _telemetry.distanceKm,
        duration: _telemetry.elapsed,
        avgSpeedKmh: _telemetry.avgSpeedKmh,
        avgCadenceRpm: _telemetry.avgCadenceRpm,
        elevationGainM: _telemetry.elevationGainM,
      );
      _sessions = [newSession, ..._sessions];
    }

    _speedSum = 0;
    _cadenceSum = 0;
    _sampleCount = 0;
    _routeSegmentIndex = 0;
    _routeSegmentT = 0.0;
    _telemetry = RideTelemetry(
      status: RideStatus.idle,
      speedHistory: const [0, 12, 18, 22, 25, 24, 27, 29, 28, 26],
      cadenceHistory: const [0, 62, 74, 80, 84, 82, 88, 90, 87, 85],
      routePoints: _demoLoopWaypoints.sublist(0, 5),
      currentPosition: _demoLoopWaypoints[4],
    );
    notifyListeners();
  }

  void toggleSensorConnection(String id) {
    _sensors = _sensors
        .map(
          (sensor) => sensor.id == id
              ? sensor.copyWith(isConnected: !sensor.isConnected)
              : sensor,
        )
        .toList();
    notifyListeners();
  }

  void triggerScan() {
    if (_isScanning) return;
    _isScanning = true;
    notifyListeners();
    Future<void>.delayed(const Duration(seconds: 2), () {
      _isScanning = false;
      notifyListeners();
    });
  }

  void updateWheelCircumference(int mm) {
    _wheelCircumferenceMm = mm;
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
    double? speedKmh,
    int? cadenceRpm,
  }) {
    return RideTelemetry(
      status: status ?? _telemetry.status,
      elapsed: _telemetry.elapsed,
      speedKmh: speedKmh ?? _telemetry.speedKmh,
      avgSpeedKmh: _telemetry.avgSpeedKmh,
      maxSpeedKmh: _telemetry.maxSpeedKmh,
      cadenceRpm: cadenceRpm ?? _telemetry.cadenceRpm,
      avgCadenceRpm: _telemetry.avgCadenceRpm,
      distanceKm: _telemetry.distanceKm,
      elevationGainM: _telemetry.elevationGainM,
      gradePercent: _telemetry.gradePercent,
      speedHistory: _telemetry.speedHistory,
      cadenceHistory: _telemetry.cadenceHistory,
      routePoints: _telemetry.routePoints,
      currentPosition: _telemetry.currentPosition,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
