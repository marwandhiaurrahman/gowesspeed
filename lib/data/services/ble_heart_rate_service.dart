import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../../domain/models/ride_models.dart';
import 'eastapex_protocol.dart';
import 'heart_rate_parser.dart';

/// Layanan BLE untuk smartwatch (termasuk Haylou Solar Neo LS21) dan
/// monitor detak jantung standar (`0x180D` / `0x2A37`).
///
/// Mendukung:
/// 1. Standar Bluetooth SIG Heart Rate (`0x180D` / `0x2A37`) & Battery (`0x180F` / `0x2A19`)
/// 2. Protokol **EastApex** (Service `8800`, Char `8801` / `8802` / `8803`) yang dipakai
///    oleh **HAYLOU Solar Neo (LS21)** untuk membaca info jam, baterai, dan menangkap
///    event live stream.
///
/// Berjalan paralel dengan [BleCscService] sehingga sensor sepeda CSC dan
/// smartwatch bisa terhubung bersamaan.
class BleHeartRateService {
  static final Guid heartRateServiceUuid = Guid('180D');
  static final Guid heartRateMeasurementUuid = Guid('2A37');
  static final Guid batteryServiceUuid = Guid('180F');
  static final Guid batteryLevelUuid = Guid('2A19');
  static final Guid deviceInfoServiceUuid = Guid('180A');

  // Protokol EastApex (HAYLOU Solar Neo LS21)
  static final Guid eastApexServiceUuid = Guid('8800');
  static final Guid eastApexCmdCharUuid = Guid('8801');
  static final Guid eastApexEventCharUuid = Guid('8802');
  static final Guid eastApexHistoryCharUuid = Guid('8803');
  static final Guid vendorService9900Uuid = Guid('9900');

  static const List<String> _knownWatchKeywords = [
    'haylou',
    'solar neo',
    'solar',
    'ls21',
    'ls20',
    'ls16',
    'ls13',
    'watch',
    'band',
    'mi band',
    'smart',
    'hr',
    'hrm',
    'heart',
    'pulse',
    'polar',
    'garmin',
    'coospo',
    'magene',
    'wahoo',
    'amazfit',
    'xiaomi',
    'redmi',
    'huawei',
  ];

  final StreamController<List<SensorDevice>> _discoveredController =
      StreamController<List<SensorDevice>>.broadcast();
  final StreamController<SmartwatchState> _stateController =
      StreamController<SmartwatchState>.broadcast();

  Stream<List<SensorDevice>> get discoveredWatches =>
      _discoveredController.stream;
  Stream<SmartwatchState> get stateStream => _stateController.stream;

  final Map<String, BluetoothDevice> _foundDevices = {};
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<List<int>>? _hrNotifySubscription;
  final List<StreamSubscription<List<int>>> _eaNotifySubscriptions = [];
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _eaCmdChar;
  BluetoothCharacteristic? _eaHistoryChar;
  final Map<String, List<int>> _eaBuffers = {};
  final List<String> _protocolLogs = [];
  Timer? _hrTestTimer;
  Timer? _autoSyncTimer;
  SmartwatchState _state = const SmartwatchState();

  SmartwatchState get state => _state;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String? get connectedDeviceId => _connectedDevice?.remoteId.str;

  bool _isLikelyWatchOrHr(ScanResult result) {
    final serviceUuids = result.advertisementData.serviceUuids;
    if (serviceUuids.any((uuid) => uuid == heartRateServiceUuid)) {
      return true;
    }
    final advName = result.advertisementData.advName.toLowerCase();
    final platformName = result.device.platformName.toLowerCase();
    final combined = '$advName $platformName';
    return _knownWatchKeywords.any(combined.contains);
  }

  String _labelForService(Guid uuid) {
    final upper = uuid.str.toUpperCase();
    if (uuid == heartRateServiceUuid) return 'Heart Rate Service';
    if (uuid == batteryServiceUuid) return 'Battery Service';
    if (uuid == deviceInfoServiceUuid) return 'Device Information';
    if (uuid == eastApexServiceUuid) return 'EastApex Protocol (Solar Neo)';
    if (uuid == vendorService9900Uuid) return 'Vendor OTA / Aux';
    if (upper.endsWith('1800') || upper == '1800') return 'Generic Access';
    if (upper.endsWith('1801') || upper == '1801') return 'Generic Attribute';
    if (upper.endsWith('1816') || upper == '1816') {
      return 'Cycling Speed & Cadence';
    }
    return 'Proprietary / Vendor';
  }

  Future<void> startScan({
    bool showAllDevices = false,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (!isSupported) return;

    await _scanSubscription?.cancel();
    _foundDevices.clear();

    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      final devices = <SensorDevice>[];
      final seenIds = <String>{};
      for (final result in results) {
        final id = result.device.remoteId.str;
        if (!seenIds.add(id)) continue;

        final isMatch = _isLikelyWatchOrHr(result);
        if (!showAllDevices && !isMatch) continue;

        _foundDevices[id] = result.device;

        final rawName = result.advertisementData.advName.isNotEmpty
            ? result.advertisementData.advName
            : result.device.platformName;
        final name = rawName.isNotEmpty ? rawName : 'Perangkat BLE ($id)';

        final hasHrUuid = result.advertisementData.serviceUuids.any(
          (uuid) => uuid == heartRateServiceUuid,
        );

        devices.add(
          SensorDevice(
            id: id,
            name: name,
            type: hasHrUuid ? SensorType.heartRate : SensorType.smartwatch,
            isConnected: connectedDeviceId == id,
            rssi: result.rssi,
            batteryPercent: connectedDeviceId == id
                ? (_state.batteryPercent ?? 100)
                : 100,
          ),
        );
      }

      devices.sort((a, b) {
        if (a.isConnected != b.isConnected) {
          return a.isConnected ? -1 : 1;
        }
        final aNamed = !a.name.startsWith('Perangkat BLE (');
        final bNamed = !b.name.startsWith('Perangkat BLE (');
        if (aNamed != bNamed) {
          return aNamed ? -1 : 1;
        }
        return b.rssi.compareTo(a.rssi);
      });

      _discoveredController.add(devices);
    });

    await FlutterBluePlus.startScan(timeout: timeout);
  }

  Future<void> stopScan() async {
    if (!isSupported) return;
    await FlutterBluePlus.stopScan();
    await _scanSubscription?.cancel();
    _scanSubscription = null;
  }

  Future<bool> connect(String remoteId, {String? fallbackName}) async {
    if (!isSupported) return false;

    final device = _foundDevices[remoteId];
    if (device == null) return false;

    await stopScan();
    await disconnect();

    final displayName = device.platformName.isNotEmpty
        ? device.platformName
        : (fallbackName ?? remoteId);

    _emitState(
      SmartwatchState(
        connectedDeviceName: displayName,
        isConnecting: true,
        statusMessage: 'Menghubungkan ke $displayName...',
      ),
    );

    try {
      await device.connect(
        timeout: const Duration(seconds: 15),
        autoConnect: false,
      );
      _connectedDevice = device;

      _connectionSubscription = device.connectionState.listen((connState) {
        if (connState == BluetoothConnectionState.disconnected) {
          _handleDisconnected();
        }
      });

      final services = await device.discoverServices();
      final serviceInfos = <GattServiceInfo>[];
      BluetoothCharacteristic? hrChar;
      BluetoothCharacteristic? batteryChar;
      BluetoothCharacteristic? eaCmdChar;
      BluetoothCharacteristic? eaEventChar;
      BluetoothCharacteristic? eaHistoryChar;

      for (final service in services) {
        final charInfos = <GattCharacteristicInfo>[];
        for (final ch in service.characteristics) {
          final props = <String>[
            if (ch.properties.read) 'READ',
            if (ch.properties.write) 'WRITE',
            if (ch.properties.writeWithoutResponse) 'WRITE_NR',
            if (ch.properties.notify) 'NOTIFY',
            if (ch.properties.indicate) 'INDICATE',
          ];
          charInfos.add(
            GattCharacteristicInfo(
              uuid: ch.uuid.str.toUpperCase(),
              properties: props,
            ),
          );

          if (service.uuid == heartRateServiceUuid &&
              ch.uuid == heartRateMeasurementUuid) {
            hrChar = ch;
          }
          if (service.uuid == batteryServiceUuid &&
              ch.uuid == batteryLevelUuid) {
            batteryChar = ch;
          }
          if (service.uuid == eastApexServiceUuid) {
            if (ch.uuid == eastApexCmdCharUuid) eaCmdChar = ch;
            if (ch.uuid == eastApexEventCharUuid) eaEventChar = ch;
            if (ch.uuid == eastApexHistoryCharUuid) eaHistoryChar = ch;
          }
        }

        serviceInfos.add(
          GattServiceInfo(
            uuid: service.uuid.str.toUpperCase(),
            label: _labelForService(service.uuid),
            characteristics: charInfos,
          ),
        );
      }

      int? batteryPercent;
      if (batteryChar != null && batteryChar.properties.read) {
        try {
          final value = await batteryChar.read();
          if (value.isNotEmpty) {
            batteryPercent = value.first.clamp(0, 100);
          }
        } catch (_) {
          // Abaikan jika gagal membaca level baterai standar.
        }
      }

      var hasHr = false;
      if (hrChar != null &&
          (hrChar.properties.notify || hrChar.properties.indicate)) {
        try {
          await hrChar.setNotifyValue(true);
          _hrNotifySubscription = hrChar.onValueReceived.listen((bytes) {
            final measurement = HeartRateParser.parse(bytes);
            if (measurement != null) {
              _emitState(
                _copyState(
                  hasHeartRateService: true,
                  heartRateBpm: measurement.bpm,
                  statusMessage:
                      'Terhubung • Detak jantung aktif (0x180D / 0x2A37).',
                ),
              );
            }
          });
          hasHr = true;
        } catch (e) {
          debugPrint('BleHeartRateService: gagal subscribe HR -> $e');
        }
      }

      final isEastApex = eaCmdChar != null;
      _eaCmdChar = eaCmdChar;
      _eaHistoryChar = eaHistoryChar;
      _protocolLogs.clear();
      _eaBuffers.clear();

      if (isEastApex) {
        await _subscribeEastApexChar('8801', eaCmdChar);
        if (eaEventChar != null) {
          await _subscribeEastApexChar('8802', eaEventChar);
        }
        if (eaHistoryChar != null) {
          await _subscribeEastApexChar('8803', eaHistoryChar);
        }
      }

      final statusMsg = hasHr
          ? 'Terhubung • Layanan Heart Rate standar (0x180D) aktif.'
          : (isEastApex
                ? 'Terhubung ke protokol EastApex (Service 8800). Mengirim permintaan Info Jam & Baterai...'
                : 'Terhubung via GATT, tetapi layanan standar Heart Rate (0x180D) tidak ditemukan.');

      _emitState(
        SmartwatchState(
          connectedDeviceId: remoteId,
          connectedDeviceName: displayName,
          hasHeartRateService: hasHr,
          isEastApexProtocol: isEastApex,
          heartRateBpm: 0,
          batteryPercent: batteryPercent,
          services: serviceInfos,
          protocolLogs: List.unmodifiable(_protocolLogs),
          statusMessage: statusMsg,
        ),
      );

      if (isEastApex) {
        unawaited(queryEastApexInfo());
      }
      return true;
    } catch (e) {
      debugPrint('BleHeartRateService: gagal terhubung ke $remoteId -> $e');
      await disconnect(
        statusMessage:
            'Gagal terhubung ke $displayName. Pastikan jam dekat & tidak sedang sibuk.',
      );
      return false;
    }
  }

  Future<void> _subscribeEastApexChar(
    String label,
    BluetoothCharacteristic ch,
  ) async {
    if (!ch.properties.notify && !ch.properties.indicate) return;
    try {
      await ch.setNotifyValue(true);
      final sub = ch.onValueReceived.listen((bytes) {
        _handleEastApexBytes(label, bytes);
      });
      _eaNotifySubscriptions.add(sub);
      _appendLog('NOTIFY $label aktif');
    } catch (e) {
      _appendLog('ERR NOTIFY $label: $e');
    }
  }

  void _handleEastApexBytes(String charLabel, List<int> bytes) {
    final buffer = [...?_eaBuffers[charLabel], ...bytes];
    final (frames, remaining) = EastApexProtocol.decodeBuffer(buffer);
    _eaBuffers[charLabel] = remaining;

    if (frames.isEmpty) {
      _appendLog('RX $charLabel (raw): ${EastApexProtocol.toHex(bytes)}');
      _emitState(_copyState(protocolLogs: List.unmodifiable(_protocolLogs)));
      return;
    }

    var nextBattery = _state.batteryPercent;
    var nextCharging = _state.isCharging;
    var nextWatchInfo = _state.watchInfoText;
    var nextStatus = _state.statusMessage;
    var nextHrBpm = _state.heartRateBpm;
    var nextSpo2 = _state.spo2Percent;
    var nextSteps = _state.steps;
    var nextStress = _state.stress;

    for (final frame in frames) {
      final fields = EastApexProtocol.decodeProtoFields(frame.payload);
      final fieldsSummary = fields.isEmpty
          ? 'hex=${frame.payloadHex}'
          : fields.map((f) => f.toReadableString()).join(', ');
      _appendLog(
        'RX $charLabel cmd=${frame.command} (${frame.payload.length}B): $fieldsSummary',
      );

      if (frame.command == EastApexProtocol.cmdRespondAck) {
        final reqCmd = fields
            .where((f) => f.fieldNumber == 1 && f.wireType == 0)
            .map((f) => f.varintValue)
            .firstOrNull;
        if (reqCmd != null) {
          _appendLog('ACK dari jam untuk cmd=$reqCmd');
        }
      } else if (frame.command == EastApexProtocol.cmdBatteryInfo) {
        final bat = EastApexProtocol.parseBatteryPayload(frame.payload);
        if (bat != null) {
          nextBattery = bat.levelPercent;
          nextCharging = bat.isCharging;
          nextStatus =
              'Baterai jam: ${bat.levelPercent}%${bat.isCharging ? ' (mengisi daya)' : ''}.';
        }
      } else if (frame.command == EastApexProtocol.cmdWatchInfo) {
        final info = EastApexProtocol.parseWatchInfoPayload(frame.payload);
        final summary = info?.toSummary();
        if (summary != null) {
          nextWatchInfo = summary;
          nextStatus = 'Terhubung • $summary';
        }
      } else if (frame.command == EastApexProtocol.cmdLiveVitals) {
        final vitals = EastApexProtocol.parseLiveVitalsPayload(frame.payload);
        if (vitals.heartRateBpm != null) nextHrBpm = vitals.heartRateBpm!;
        if (vitals.spo2Percent != null) nextSpo2 = vitals.spo2Percent;
        if (vitals.batteryPercent != null) nextBattery = vitals.batteryPercent;
        if (vitals.steps != null) nextSteps = vitals.steps;
        if (vitals.stress != null) nextStress = vitals.stress;

        final parts = <String>[
          if (vitals.heartRateBpm != null) 'HR ${vitals.heartRateBpm} BPM',
          if (vitals.spo2Percent != null) 'SpO2 ${vitals.spo2Percent}%',
          if (vitals.batteryPercent != null) 'Baterai ${vitals.batteryPercent}%',
        ];
        if (parts.isNotEmpty) {
          nextStatus = 'Data live diterima: ${parts.join(' • ')}';
        }
      } else if (charLabel == '8803' && frame.command >= 3001) {
        if (frame.command == EastApexProtocol.cmdHistoryHeartRate) {
          final histHr =
              EastApexProtocol.parseLatestHistoryHeartRate(frame.payload);
          if (histHr != null) {
            nextHrBpm = histHr;
            nextStatus = 'Detak jantung terbaca: $histHr BPM';
          }
        }
        // Kirim ACK pada 8803 agar jam melanjutkan/menyelesaikan upload.
        unawaited(_sendHistoryAck(frame.command));
      }
    }

    _emitState(
      _copyState(
        batteryPercent: nextBattery,
        isCharging: nextCharging,
        watchInfoText: nextWatchInfo,
        heartRateBpm: nextHrBpm,
        spo2Percent: nextSpo2,
        steps: nextSteps,
        stress: nextStress,
        protocolLogs: List.unmodifiable(_protocolLogs),
        statusMessage: nextStatus,
      ),
    );
  }

  Future<void> _sendHistoryAck(int historyCmd) async {
    final histChar = _eaHistoryChar;
    if (histChar == null || !isSupported) return;
    final ack = EastApexProtocol.historyAckRequest(historyCmd);
    try {
      await histChar.write(
        ack,
        withoutResponse: histChar.properties.writeWithoutResponse,
      );
      _appendLog('TX 8803 ACK cmd=$historyCmd');
    } catch (e) {
      _appendLog('ERR TX 8803 ACK: $e');
    }
  }

  /// Menjalankan uji pemeriksaan detak jantung selama 12 detik.
  ///
  /// - Jika jam mengekspos `0x180D`, menunggu notifikasi BPM langsung.
  /// - Jika memakai protokol EastApex (`8800`), mengirim `cmd=29` (`SYNC`)
  ///   agar jam mengirim data live (`cmd=2007`) dan riwayat HR terbaru (`cmd=3003`).
  Future<void> testHeartRate({
    Duration duration = const Duration(seconds: 12),
  }) async {
    if (_connectedDevice == null) return;

    _hrTestTimer?.cancel();
    _appendLog('TEST HR dimulai (${duration.inSeconds} detik)...');
    _emitState(
      _copyState(
        isTestingHeartRate: true,
        protocolLogs: List.unmodifiable(_protocolLogs),
        statusMessage: _state.hasHeartRateService
            ? 'Memeriksa detak jantung dari sensor 0x180D...'
            : 'Menyinkronkan Detak Jantung & SpO2 dari jam...',
      ),
    );

    if (_state.isEastApexProtocol) {
      await _sendSyncRequest();
    }

    _hrTestTimer = Timer(duration, () {
      final detectedBpm = _state.heartRateBpm;
      _appendLog(
        detectedBpm > 0
            ? 'TEST HR selesai: $detectedBpm BPM terdeteksi.'
            : 'TEST HR selesai: belum ada BPM baru.',
      );
      _emitState(
        _copyState(
          isTestingHeartRate: false,
          protocolLogs: List.unmodifiable(_protocolLogs),
          statusMessage: detectedBpm > 0
              ? 'Detak jantung aktif: $detectedBpm BPM'
              : 'Belum ada BPM baru. Coba ukur Detak Jantung di layar jam lalu tekan Tes lagi.',
        ),
      );
    });
  }

  Future<void> _sendSyncRequest() async {
    final cmdChar = _eaCmdChar;
    if (cmdChar == null || !isSupported) return;
    final withoutResp = cmdChar.properties.writeWithoutResponse;
    final liveReq = EastApexProtocol.liveVitalsTriggerRequest();
    final syncReq = EastApexProtocol.syncDataRequest();
    final healthReq = EastApexProtocol.syncHealthRequest();
    try {
      _appendLog('TX 8801 LIVE_TRIG: ${EastApexProtocol.toHex(liveReq)}');
      await cmdChar.write(liveReq, withoutResponse: withoutResp);
      await Future<void>.delayed(const Duration(milliseconds: 250));

      _appendLog('TX 8801 SYNC: ${EastApexProtocol.toHex(syncReq)}');
      await cmdChar.write(syncReq, withoutResponse: withoutResp);
      await Future<void>.delayed(const Duration(milliseconds: 250));

      _appendLog('TX 8801 SYNC_HR: ${EastApexProtocol.toHex(healthReq)}');
      await cmdChar.write(healthReq, withoutResponse: withoutResp);
      _emitState(_copyState(protocolLogs: List.unmodifiable(_protocolLogs)));
    } catch (e) {
      _appendLog('ERR TX 8801 LIVE/SYNC: $e');
      _emitState(_copyState(protocolLogs: List.unmodifiable(_protocolLogs)));
    }
  }

  /// Mengirim perintah GET asli Haylou Fun (`EA 04 00 02 00 08 [cmd] EF`):
  /// `WATCH_INFO (3)`, `BATTERY (9)`, `LIVE_TRIG (52)`, lalu `SYNC (29)`.
  Future<void> queryEastApexInfo() async {
    final cmdChar = _eaCmdChar;
    if (cmdChar == null || !isSupported) return;

    final watchReq = EastApexProtocol.watchInfoRequest();
    final batteryReq = EastApexProtocol.batteryRequest();
    final liveReq = EastApexProtocol.liveVitalsTriggerRequest();
    final syncReq = EastApexProtocol.syncDataRequest();
    final withoutResp = cmdChar.properties.writeWithoutResponse;

    try {
      _appendLog('TX 8801 GET WATCH_INFO: ${EastApexProtocol.toHex(watchReq)}');
      await cmdChar.write(watchReq, withoutResponse: withoutResp);
      await Future<void>.delayed(const Duration(milliseconds: 250));

      _appendLog('TX 8801 GET BATTERY: ${EastApexProtocol.toHex(batteryReq)}');
      await cmdChar.write(batteryReq, withoutResponse: withoutResp);
      await Future<void>.delayed(const Duration(milliseconds: 250));

      _appendLog('TX 8801 LIVE_TRIG: ${EastApexProtocol.toHex(liveReq)}');
      await cmdChar.write(liveReq, withoutResponse: withoutResp);
      await Future<void>.delayed(const Duration(milliseconds: 250));

      _appendLog('TX 8801 SYNC: ${EastApexProtocol.toHex(syncReq)}');
      await cmdChar.write(syncReq, withoutResponse: withoutResp);
      _emitState(_copyState(protocolLogs: List.unmodifiable(_protocolLogs)));
    } catch (e) {
      _appendLog('ERR TX 8801: $e');
      _emitState(_copyState(protocolLogs: List.unmodifiable(_protocolLogs)));
    }
  }

  void _appendLog(String line) {
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    _protocolLogs.add('[$ts] $line');
    if (_protocolLogs.length > 40) {
      _protocolLogs.removeAt(0);
    }
  }

  /// Mengaktifkan sinkronisasi HR otomatis saat sesi gowes sedang direkam.
  ///
  /// Mengirim `cmd=50` (auto-monitoring 5 menit), lalu `cmd=52` (`LIVE_TRIG`)
  /// dan `cmd=29` (`SYNC`) setiap [interval] agar BPM terbaru selalu masuk ke layar Rekam.
  void startAutoSync({Duration interval = const Duration(seconds: 15)}) {
    if (!_state.isConnected || !_state.isEastApexProtocol) return;
    stopAutoSync();
    unawaited(_enableAutoHrMonitoring());
    unawaited(_sendSyncRequest());
    _autoSyncTimer = Timer.periodic(interval, (_) {
      if (!_state.isConnected || !_state.isEastApexProtocol) {
        stopAutoSync();
        return;
      }
      unawaited(_sendSyncRequest());
    });
  }

  /// Menghentikan sinkronisasi HR otomatis saat gowes dijeda/dihentikan.
  void stopAutoSync() {
    final hadTimer = _autoSyncTimer != null;
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
    if (hadTimer && _state.isConnected && _state.isEastApexProtocol) {
      unawaited(_stopLiveVitals());
    }
  }

  Future<void> _enableAutoHrMonitoring() async {
    final cmdChar = _eaCmdChar;
    if (cmdChar == null || !isSupported) return;
    final req = EastApexProtocol.setHeartRateIntervalRequest(
      enabled: true,
      intervalMinutes: 5,
    );
    try {
      _appendLog('TX 8801 HR_INTERVAL(5m): ${EastApexProtocol.toHex(req)}');
      await cmdChar.write(
        req,
        withoutResponse: cmdChar.properties.writeWithoutResponse,
      );
    } catch (e) {
      _appendLog('ERR TX 8801 HR_INTERVAL: $e');
    }
  }

  Future<void> _stopLiveVitals() async {
    final cmdChar = _eaCmdChar;
    if (cmdChar == null || !isSupported) return;
    final req = EastApexProtocol.stopLiveVitalsRequest();
    try {
      _appendLog('TX 8801 LIVE_STOP: ${EastApexProtocol.toHex(req)}');
      await cmdChar.write(
        req,
        withoutResponse: cmdChar.properties.writeWithoutResponse,
      );
    } catch (_) {
      // Abaikan jika koneksi sudah ditutup.
    }
  }

  Future<void> disconnect({String? statusMessage}) async {
    _hrTestTimer?.cancel();
    _hrTestTimer = null;
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;

    await _hrNotifySubscription?.cancel();
    _hrNotifySubscription = null;

    for (final sub in _eaNotifySubscriptions) {
      await sub.cancel();
    }
    _eaNotifySubscriptions.clear();
    _eaCmdChar = null;
    _eaHistoryChar = null;
    _eaBuffers.clear();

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

    _emitState(SmartwatchState(statusMessage: statusMessage));
  }

  void _handleDisconnected() {
    _hrTestTimer?.cancel();
    _hrTestTimer = null;
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
    _hrNotifySubscription?.cancel();
    _hrNotifySubscription = null;
    for (final sub in _eaNotifySubscriptions) {
      unawaited(sub.cancel());
    }
    _eaNotifySubscriptions.clear();
    _eaCmdChar = null;
    _eaHistoryChar = null;
    _eaBuffers.clear();
    _connectedDevice = null;
    _emitState(
      const SmartwatchState(statusMessage: 'Koneksi smartwatch terputus.'),
    );
  }

  SmartwatchState _copyState({
    bool? hasHeartRateService,
    bool? isTestingHeartRate,
    int? heartRateBpm,
    int? spo2Percent,
    int? steps,
    int? stress,
    int? batteryPercent,
    bool? isCharging,
    String? watchInfoText,
    List<String>? protocolLogs,
    String? statusMessage,
  }) {
    return SmartwatchState(
      connectedDeviceId: _state.connectedDeviceId,
      connectedDeviceName: _state.connectedDeviceName,
      isConnecting: _state.isConnecting,
      hasHeartRateService: hasHeartRateService ?? _state.hasHeartRateService,
      isEastApexProtocol: _state.isEastApexProtocol,
      isTestingHeartRate: isTestingHeartRate ?? _state.isTestingHeartRate,
      watchInfoText: watchInfoText ?? _state.watchInfoText,
      isCharging: isCharging ?? _state.isCharging,
      heartRateBpm: heartRateBpm ?? _state.heartRateBpm,
      spo2Percent: spo2Percent ?? _state.spo2Percent,
      steps: steps ?? _state.steps,
      stress: stress ?? _state.stress,
      batteryPercent: batteryPercent ?? _state.batteryPercent,
      services: _state.services,
      protocolLogs: protocolLogs ?? _state.protocolLogs,
      statusMessage: statusMessage ?? _state.statusMessage,
    );
  }

  void _emitState(SmartwatchState next) {
    _state = next;
    _stateController.add(next);
  }

  Future<void> dispose() async {
    await stopScan();
    await disconnect();
    await _discoveredController.close();
    await _stateController.close();
  }
}
