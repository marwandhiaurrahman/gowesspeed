import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'grade_calculator.dart';

/// Satu titik lokasi GPS yang sudah difilter & dilengkapi metrik turunan.
class GpsTrackPoint {
  const GpsTrackPoint({
    required this.position,
    required this.speedKmh,
    required this.altitudeM,
    required this.accuracyM,
    required this.distanceDeltaM,
    required this.gradePercent,
    required this.elevationGainDeltaM,
    required this.timestamp,
    this.headingDeg,
  });

  final LatLng position;
  final double speedKmh;
  final double altitudeM;
  final double accuracyM;
  final double distanceDeltaM;
  final double gradePercent;
  final double elevationGainDeltaM;
  final DateTime timestamp;
  final double? headingDeg;
}

/// Wrapper GPS berbasis `geolocator` untuk pelacakan rute, jarak, kecepatan
/// cadangan, elevasi, dan kemiringan medan (`gradePercent`).
class GpsTrackingService {
  GpsTrackingService({
    GradeCalculator? gradeCalculator,
    this.maxAcceptableAccuracyM = 35.0,
    this.minMovementMeters = 1.5,
  }) : _gradeCalculator = gradeCalculator ?? GradeCalculator();

  final GradeCalculator _gradeCalculator;
  final double maxAcceptableAccuracyM;
  final double minMovementMeters;

  final StreamController<GpsTrackPoint> _trackController =
      StreamController<GpsTrackPoint>.broadcast();
  Stream<GpsTrackPoint> get trackStream => _trackController.stream;

  StreamSubscription<Position>? _positionSubscription;
  Position? _lastAcceptedPosition;
  bool _isTracking = false;

  bool get isTracking => _isTracking;

  Future<bool> isLocationServiceEnabled() async {
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return false;
    }
  }

  Future<LatLng?> getLastKnownPosition() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return null;

      final position = await Geolocator.getLastKnownPosition();
      if (position == null) return null;
      return LatLng(position.latitude, position.longitude);
    } catch (_) {
      return null;
    }
  }

  Future<LatLng?> getCurrentPosition() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return null;

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return LatLng(position.latitude, position.longitude);
    } catch (_) {
      return null;
    }
  }

  Future<void> startTracking() async {
    if (_isTracking) return;

    final enabled = await isLocationServiceEnabled();
    if (!enabled) return;

    _gradeCalculator.reset();
    _lastAcceptedPosition = null;
    _isTracking = true;

    const settings = LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 3,
    );

    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: settings).listen(
          _handlePosition,
          onError: (_) {
            // Biarkan stream tetap hidup agar sinyal GPS bisa pulih otomatis.
          },
        );
  }

  Future<void> stopTracking() async {
    _isTracking = false;
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _lastAcceptedPosition = null;
    _gradeCalculator.reset();
  }

  void _handlePosition(Position position) {
    if (position.accuracy > maxAcceptableAccuracyM) return;

    double distanceDeltaM = 0;
    final previous = _lastAcceptedPosition;
    if (previous != null) {
      distanceDeltaM = Geolocator.distanceBetween(
        previous.latitude,
        previous.longitude,
        position.latitude,
        position.longitude,
      );
      if (distanceDeltaM < minMovementMeters) {
        return;
      }
    }

    _lastAcceptedPosition = position;

    final gradeSample = _gradeCalculator.addSample(
      distanceDeltaM: distanceDeltaM,
      altitudeM: position.altitude,
    );

    final speedKmh = (position.speed * 3.6).clamp(0.0, 120.0);

    double? headingDeg;
    if (position.heading >= 0 &&
        position.heading <= 360 &&
        position.speed >= 0.8) {
      headingDeg = position.heading;
    } else if (previous != null && distanceDeltaM >= 2.5) {
      final bearing = Geolocator.bearingBetween(
        previous.latitude,
        previous.longitude,
        position.latitude,
        position.longitude,
      );
      headingDeg = (bearing + 360.0) % 360.0;
    } else if (position.heading >= 0 && position.heading <= 360) {
      headingDeg = position.heading;
    }

    _trackController.add(
      GpsTrackPoint(
        position: LatLng(position.latitude, position.longitude),
        speedKmh: speedKmh,
        altitudeM: gradeSample.smoothedAltitudeM,
        accuracyM: position.accuracy,
        distanceDeltaM: distanceDeltaM,
        gradePercent: gradeSample.gradePercent,
        elevationGainDeltaM: gradeSample.elevationGainDeltaM,
        timestamp: position.timestamp,
        headingDeg: headingDeg,
      ),
    );
  }

  Future<void> dispose() async {
    await stopTracking();
    await _trackController.close();
  }
}
