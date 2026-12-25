import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../../domain/models/ride_models.dart';
import 'csc_parser.dart';

/// Wrapper BLE untuk memindai, terhubung, dan membaca karakteristik
/// Cycling Speed and Cadence (Service `0x1816`, Measurement `0x2A5B`).
class BleCscService {
  BleCscService({int wheelCircumferenceMm = 2105})
      : _parser = CscParser(wheelCircumferenceMm: wheelCircumferenceMm);

  static final Guid cscServiceUuid = Guid('1816');
  static final Guid cscMeasurementUuid = Guid('2A5B');

  final CscParser _parser;

  final StreamController<List<SensorDevice>> _discoveredController =
      StreamController<List<SensorDevice>>.broadcast();
  final StreamController<CscMetrics> _metricsController =
      StreamController<CscMetrics>.broadcast();
  final StreamController<String?> _connectedIdController =
      StreamController<String?>.broadcast();

  Stream<List<SensorDevice>> get discoveredSensors =>
      _discoveredController.stream;
  Stream<CscMetrics> get metricsStream => _metricsController.stream;
  Stream<String?> get connectedDeviceIdStream => _connectedIdController.stream;

  final Map<String, BluetoothDevice> _foundDevices = {};
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<List<int>>? _notifySubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  BluetoothDevice? _connectedDevice;
  Timer? _timeoutTimer;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String? get connectedDeviceId => _connectedDevice?.remoteId.str;

  Future<bool> isBluetoothEnabled() async {
    if (!isSupported) return true;
    try {
      final state = await FlutterBluePlus.adapterState.first;
      return state == BluetoothAdapterState.on;
    } catch (_) {
      return false;
    }
  }

  Future<bool> turnOnBluetooth() async {
    if (!isSupported) return true;
    try {
      await FlutterBluePlus.turnOn();
      final state = await FlutterBluePlus.adapterState
          .firstWhere((s) => s == BluetoothAdapterState.on)
          .timeout(const Duration(seconds: 5));
      return state == BluetoothAdapterState.on;
    } catch (_) {
      return false;
    }
  }

  void updateWheelCircumference(int mm) {
    _parser.updateWheelCircumference(mm);
  }

  static const List<String> _knownSensorKeywords = [
    'cs600',
    'geoid',
    'magene',
    's3',
    'coospo',
    'bk',
    'xoss',
    'cycplus',
    'wahoo',
    'garmin',
    'igpsport',
    'bryton',
    'speed',
    'spd',
    'cadence',
    'cad',
    'csc',
    'bike',
    'gemini',
  ];

  bool _isLikelyCscSensor(ScanResult result) {
    final serviceUuids = result.advertisementData.serviceUuids;
    if (serviceUuids.any((uuid) => uuid == cscServiceUuid)) {
      return true;
    }

    final advName = result.advertisementData.advName.toLowerCase();
    final platformName = result.device.platformName.toLowerCase();
    final combined = '$advName $platformName';
    return _knownSensorKeywords.any(combined.contains);
  }

  Future<void> startScan({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (!isSupported) return;

    await _scanSubscription?.cancel();
    _foundDevices.clear();

    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      final sensors = <SensorDevice>[];
      for (final result in results) {
        if (!_isLikelyCscSensor(result)) continue;

        final id = result.device.remoteId.str;
        _foundDevices[id] = result.device;

        final name = result.advertisementData.advName.isNotEmpty
            ? result.advertisementData.advName
            : (result.device.platformName.isNotEmpty
                  ? result.device.platformName
                  : 'Sensor CSC ($id)');

        sensors.add(
          SensorDevice(
            id: id,
            name: name,
            type: _inferSensorType(name),
            isConnected: connectedDeviceId == id,
            rssi: result.rssi,
            batteryPercent: 100,
          ),
        );
      }
      _discoveredController.add(sensors);
    });

    // Tanpa filter hardware `withServices` agar sensor seperti GEOID CS600
    // yang tidak selalu menyertakan UUID 0x1816 di paket advertising awal
    // tetap terdeteksi (difilter di sisi aplikasi lewat `_isLikelyCscSensor`).
    await FlutterBluePlus.startScan(timeout: timeout);
  }

  Future<void> stopScan() async {
    if (!isSupported) return;
    await FlutterBluePlus.stopScan();
    await _scanSubscription?.cancel();
    _scanSubscription = null;
  }

  Future<bool> connect(String remoteId) async {
    if (!isSupported) return false;

    final device = _foundDevices[remoteId];
    if (device == null) return false;

    // Hentikan scan terlebih dahulu agar koneksi GATT Android tidak timeout/error 133.
    await stopScan();
    await disconnect();
    _parser.reset();

    try {
      await device.connect(
        timeout: const Duration(seconds: 12),
        autoConnect: false,
      );
      _connectedDevice = device;
      _connectedIdController.add(remoteId);

      _connectionSubscription = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _handleDisconnected();
        }
      });

      final services = await device.discoverServices();
      BluetoothCharacteristic? measurementChar;
      for (final service in services) {
        if (service.uuid == cscServiceUuid) {
          for (final characteristic in service.characteristics) {
            if (characteristic.uuid == cscMeasurementUuid) {
              measurementChar = characteristic;
              break;
            }
          }
        }
      }

      if (measurementChar == null) {
        debugPrint('BleCscService: CSC 0x2A5B tidak ditemukan pada $remoteId');
        await disconnect();
        return false;
      }

      await measurementChar.setNotifyValue(true);
      _notifySubscription = measurementChar.onValueReceived.listen((bytes) {
        final metrics = _parser.parse(bytes);
        if (metrics != null) {
          _metricsController.add(metrics);
        }
      });

      _startStopTimeoutTimer();
      return true;
    } catch (e) {
      debugPrint('BleCscService: gagal terhubung ke $remoteId -> $e');
      await disconnect();
      return false;
    }
  }

  Future<void> disconnect() async {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;

    await _notifySubscription?.cancel();
    _notifySubscription = null;

    await _connectionSubscription?.cancel();
    _connectionSubscription = null;

    final device = _connectedDevice;
    _connectedDevice = null;
    if (device != null && isSupported) {
      try {
        await device.disconnect();
      } catch (_) {
        // Abaikan error saat perangkat sudah terputus.
      }
    }

    _parser.reset();
    _connectedIdController.add(null);
  }

  void _handleDisconnected() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    _notifySubscription?.cancel();
    _notifySubscription = null;
    _connectedDevice = null;
    _parser.reset();
    _connectedIdController.add(null);
    _metricsController.add(CscMetrics.zero);
  }

  void _startStopTimeoutTimer() {
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_parser.applyStopTimeout()) {
        _metricsController.add(
          CscMetrics(
            speedKmh: _parser.currentSpeedKmh,
            cadenceRpm: _parser.currentCadenceRpm,
            wheelDistanceDeltaM: 0,
            hasWheelData: false,
            hasCrankData: false,
          ),
        );
      }
    });
  }

  SensorType _inferSensorType(String name) {
    final lower = name.toLowerCase();
    final hasSpeed = lower.contains('speed') || lower.contains('spd');
    final hasCadence = lower.contains('cadence') || lower.contains('cad');
    if (hasSpeed && !hasCadence) return SensorType.speed;
    if (hasCadence && !hasSpeed) return SensorType.cadence;
    return SensorType.speedAndCadence;
  }

  Future<void> dispose() async {
    await stopScan();
    await disconnect();
    await _discoveredController.close();
    await _metricsController.close();
    await _connectedIdController.close();
  }
}
