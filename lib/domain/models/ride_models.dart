import 'package:latlong2/latlong.dart';

enum RideStatus { idle, recording, paused }

enum SensorType { speed, cadence, speedAndCadence }

class SensorDevice {
  const SensorDevice({
    required this.id,
    required this.name,
    required this.type,
    required this.isConnected,
    required this.rssi,
    required this.batteryPercent,
  });

  final String id;
  final String name;
  final SensorType type;
  final bool isConnected;
  final int rssi;
  final int batteryPercent;

  String get typeLabel => switch (type) {
    SensorType.speed => 'Sensor Kecepatan',
    SensorType.cadence => 'Sensor Cadence',
    SensorType.speedAndCadence => 'Speed & Cadence (CSC)',
  };

  SensorDevice copyWith({bool? isConnected}) {
    return SensorDevice(
      id: id,
      name: name,
      type: type,
      isConnected: isConnected ?? this.isConnected,
      rssi: rssi,
      batteryPercent: batteryPercent,
    );
  }
}

class RideTelemetry {
  const RideTelemetry({
    this.status = RideStatus.idle,
    this.elapsed = Duration.zero,
    this.speedKmh = 0.0,
    this.avgSpeedKmh = 0.0,
    this.maxSpeedKmh = 0.0,
    this.cadenceRpm = 0,
    this.avgCadenceRpm = 0,
    this.distanceKm = 0.0,
    this.elevationGainM = 0,
    this.gradePercent = 0.0,
    this.speedHistory = const [],
    this.cadenceHistory = const [],
    this.routePoints = const [],
    this.currentPosition,
    this.headingDeg,
  });

  final RideStatus status;
  final Duration elapsed;
  final double speedKmh;
  final double avgSpeedKmh;
  final double maxSpeedKmh;
  final int cadenceRpm;
  final int avgCadenceRpm;
  final double distanceKm;
  final int elevationGainM;
  final double gradePercent;
  final List<double> speedHistory;
  final List<double> cadenceHistory;
  final List<LatLng> routePoints;
  final LatLng? currentPosition;
  final double? headingDeg;

  String get formattedDuration {
    final hours = elapsed.inHours.toString().padLeft(2, '0');
    final minutes = (elapsed.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }
}

class RideSession {
  const RideSession({
    required this.id,
    required this.title,
    required this.dateLabel,
    required this.distanceKm,
    required this.duration,
    required this.avgSpeedKmh,
    required this.avgCadenceRpm,
    required this.elevationGainM,
  });

  final String id;
  final String title;
  final String dateLabel;
  final double distanceKm;
  final Duration duration;
  final double avgSpeedKmh;
  final int avgCadenceRpm;
  final int elevationGainM;

  String get formattedDuration {
    final hours = duration.inHours;
    final minutes = duration.inMinutes % 60;
    if (hours > 0) {
      return '${hours}j ${minutes}m';
    }
    return '${minutes}m';
  }
}
