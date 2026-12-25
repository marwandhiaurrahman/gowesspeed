import 'package:latlong2/latlong.dart';

enum RideStatus { idle, recording, paused }

enum SensorType { speed, cadence, speedAndCadence, heartRate, smartwatch }

enum CscSensorMode {
  auto,
  cadence,
  speed;

  String get label => switch (this) {
    CscSensorMode.auto => 'Otomatis',
    CscSensorMode.cadence => 'Cadence',
    CscSensorMode.speed => 'Speed',
  };
}

class GattCharacteristicInfo {
  const GattCharacteristicInfo({
    required this.uuid,
    required this.properties,
  });

  final String uuid;
  final List<String> properties;

  String get propertiesLabel =>
      properties.isEmpty ? '-' : properties.join(', ');
}

class GattServiceInfo {
  const GattServiceInfo({
    required this.uuid,
    required this.characteristics,
    this.label,
  });

  final String uuid;
  final String? label;
  final List<GattCharacteristicInfo> characteristics;
}

class SmartwatchState {
  const SmartwatchState({
    this.connectedDeviceId,
    this.connectedDeviceName,
    this.isConnecting = false,
    this.hasHeartRateService = false,
    this.isEastApexProtocol = false,
    this.isTestingHeartRate = false,
    this.watchInfoText,
    this.isCharging = false,
    this.heartRateBpm = 0,
    this.spo2Percent,
    this.steps,
    this.stress,
    this.batteryPercent,
    this.services = const [],
    this.protocolLogs = const [],
    this.statusMessage,
  });

  final String? connectedDeviceId;
  final String? connectedDeviceName;
  final bool isConnecting;
  final bool hasHeartRateService;
  final bool isEastApexProtocol;
  final bool isTestingHeartRate;
  final String? watchInfoText;
  final bool isCharging;
  final int heartRateBpm;
  final int? spo2Percent;
  final int? steps;
  final int? stress;
  final int? batteryPercent;
  final List<GattServiceInfo> services;
  final List<String> protocolLogs;
  final String? statusMessage;

  bool get isConnected => connectedDeviceId != null;

  String formatGattLog() {
    final buffer = StringBuffer();
    buffer.writeln(
      'Perangkat: ${connectedDeviceName ?? '-'} (${connectedDeviceId ?? '-'})',
    );
    buffer.writeln(
      'Heart Rate 0x180D: ${hasHeartRateService ? 'Tersedia' : 'Tidak ditemukan'}',
    );
    if (isEastApexProtocol) {
      buffer.writeln('Protokol Terdeteksi: EastApex (Service 8800)');
    }
    if (watchInfoText != null && watchInfoText!.isNotEmpty) {
      buffer.writeln('Info Jam: $watchInfoText');
    }
    if (batteryPercent != null) {
      buffer.writeln(
        'Baterai: $batteryPercent%${isCharging ? ' (Mengisi)' : ''}',
      );
    }
    buffer.writeln('Jumlah Service: ${services.length}');
    for (final service in services) {
      final labelPart = service.label != null ? ' (${service.label})' : '';
      buffer.writeln('\nSERVICE ${service.uuid}$labelPart');
      for (final ch in service.characteristics) {
        buffer.writeln('  CHAR ${ch.uuid} [${ch.propertiesLabel}]');
      }
    }
    if (protocolLogs.isNotEmpty) {
      buffer.writeln('\n--- LOG PAKET EASTAPEX ---');
      for (final line in protocolLogs) {
        buffer.writeln(line);
      }
    }
    return buffer.toString().trim();
  }
}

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
    SensorType.heartRate => 'Heart Rate Monitor (0x180D)',
    SensorType.smartwatch => 'Smartwatch BLE',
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
    this.heartRateBpm = 0,
    this.avgHeartRateBpm = 0,
    this.maxHeartRateBpm = 0,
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
  final int heartRateBpm;
  final int avgHeartRateBpm;
  final int maxHeartRateBpm;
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
