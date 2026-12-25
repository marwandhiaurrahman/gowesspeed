import 'dart:typed_data';

/// Data mentah hasil decode karakteristik BLE CSC Measurement (`0x2A5B`).
class CscRawPacket {
  const CscRawPacket({
    required this.hasWheelData,
    required this.hasCrankData,
    this.cumulativeWheelRevolutions,
    this.lastWheelEventTime,
    this.cumulativeCrankRevolutions,
    this.lastCrankEventTime,
  });

  final bool hasWheelData;
  final bool hasCrankData;
  final int? cumulativeWheelRevolutions; // uint32
  final int? lastWheelEventTime; // uint16, resolusi 1/1024 detik
  final int? cumulativeCrankRevolutions; // uint16
  final int? lastCrankEventTime; // uint16, resolusi 1/1024 detik
}

/// Hasil metrik real-time yang dihitung dari dua paket CSC berurutan.
class CscMetrics {
  const CscMetrics({
    required this.speedKmh,
    required this.cadenceRpm,
    required this.wheelDistanceDeltaM,
    required this.hasWheelData,
    required this.hasCrankData,
  });

  static const CscMetrics zero = CscMetrics(
    speedKmh: 0,
    cadenceRpm: 0,
    wheelDistanceDeltaM: 0,
    hasWheelData: false,
    hasCrankData: false,
  );

  final double speedKmh;
  final int cadenceRpm;
  final double wheelDistanceDeltaM;
  final bool hasWheelData;
  final bool hasCrankData;
}

/// Parser & kalkulator kecepatan/cadence untuk profil BLE Cycling Speed and
/// Cadence (Service `0x1816`, Measurement Characteristic `0x2A5B`).
///
/// Menangani:
/// - rollover `uint32` (cumulative wheel revolutions)
/// - rollover `uint16` (cumulative crank revolutions & event time 1/1024 s)
/// - kondisi berhenti (timeout ketika tidak ada event baru selama [stopTimeout])
class CscParser {
  CscParser({
    this._wheelCircumferenceMm = 2105,
    this.stopTimeout = const Duration(seconds: 3),
  });

  static const int _uint16Mod = 0x10000;
  static const int _uint32Mod = 0x100000000;
  static const double _ticksPerSecond = 1024.0;
  static const double _maxRealisticSpeedKmh = 120.0;
  static const int _maxRealisticCadenceRpm = 220;

  final Duration stopTimeout;
  int _wheelCircumferenceMm;

  int? _lastWheelRevs;
  int? _lastWheelEventTime;
  DateTime? _lastWheelUpdateAt;
  double _currentSpeedKmh = 0;

  int? _lastCrankRevs;
  int? _lastCrankEventTime;
  DateTime? _lastCrankUpdateAt;
  int _currentCadenceRpm = 0;

  int get wheelCircumferenceMm => _wheelCircumferenceMm;

  void updateWheelCircumference(int mm) {
    if (mm > 0) {
      _wheelCircumferenceMm = mm;
    }
  }

  void reset() {
    _lastWheelRevs = null;
    _lastWheelEventTime = null;
    _lastWheelUpdateAt = null;
    _currentSpeedKmh = 0;

    _lastCrankRevs = null;
    _lastCrankEventTime = null;
    _lastCrankUpdateAt = null;
    _currentCadenceRpm = 0;
  }

  /// Decode byte array mentah karakteristik `0x2A5B` menjadi [CscRawPacket].
  /// Mengembalikan `null` jika panjang paket tidak valid.
  static CscRawPacket? decodePacket(List<int> rawBytes) {
    if (rawBytes.isEmpty) return null;

    final bytes = Uint8List.fromList(rawBytes);
    final view = ByteData.sublistView(bytes);
    final flags = view.getUint8(0);
    final hasWheel = (flags & 0x01) != 0;
    final hasCrank = (flags & 0x02) != 0;

    int offset = 1;
    int? wheelRevs;
    int? wheelTime;
    int? crankRevs;
    int? crankTime;

    if (hasWheel) {
      if (bytes.length < offset + 6) return null;
      wheelRevs = view.getUint32(offset, Endian.little);
      wheelTime = view.getUint16(offset + 4, Endian.little);
      offset += 6;
    }

    if (hasCrank) {
      if (bytes.length < offset + 4) return null;
      crankRevs = view.getUint16(offset, Endian.little);
      crankTime = view.getUint16(offset + 2, Endian.little);
    }

    return CscRawPacket(
      hasWheelData: hasWheel,
      hasCrankData: hasCrank,
      cumulativeWheelRevolutions: wheelRevs,
      lastWheelEventTime: wheelTime,
      cumulativeCrankRevolutions: crankRevs,
      lastCrankEventTime: crankTime,
    );
  }

  /// Memproses satu paket byte `0x2A5B` dan mengembalikan [CscMetrics] terbaru.
  CscMetrics? parse(List<int> rawBytes, {DateTime? timestamp}) {
    final packet = decodePacket(rawBytes);
    if (packet == null) return null;

    final now = timestamp ?? DateTime.now();
    double distanceDeltaM = 0;

    if (packet.hasWheelData &&
        packet.cumulativeWheelRevolutions != null &&
        packet.lastWheelEventTime != null) {
      final revs = packet.cumulativeWheelRevolutions!;
      final eventTime = packet.lastWheelEventTime!;

      if (_lastWheelRevs != null && _lastWheelEventTime != null) {
        final deltaRevs = (revs - _lastWheelRevs!) % _uint32Mod;
        final deltaTicks = (eventTime - _lastWheelEventTime!) % _uint16Mod;

        if (deltaRevs > 0 && deltaTicks > 0) {
          final deltaSeconds = deltaTicks / _ticksPerSecond;
          distanceDeltaM = deltaRevs * (_wheelCircumferenceMm / 1000.0);
          final speedKmh = (distanceDeltaM / deltaSeconds) * 3.6;
          if (speedKmh >= 0 && speedKmh <= _maxRealisticSpeedKmh) {
            _currentSpeedKmh = speedKmh;
          }
          _lastWheelUpdateAt = now;
        } else if (_isTimedOut(_lastWheelUpdateAt, now)) {
          _currentSpeedKmh = 0;
        }
      } else {
        _lastWheelUpdateAt = now;
      }

      _lastWheelRevs = revs;
      _lastWheelEventTime = eventTime;
    }

    if (packet.hasCrankData &&
        packet.cumulativeCrankRevolutions != null &&
        packet.lastCrankEventTime != null) {
      final revs = packet.cumulativeCrankRevolutions!;
      final eventTime = packet.lastCrankEventTime!;

      if (_lastCrankRevs != null && _lastCrankEventTime != null) {
        final deltaRevs = (revs - _lastCrankRevs!) % _uint16Mod;
        final deltaTicks = (eventTime - _lastCrankEventTime!) % _uint16Mod;

        if (deltaRevs > 0 && deltaTicks > 0) {
          final deltaSeconds = deltaTicks / _ticksPerSecond;
          final rpm = ((deltaRevs / deltaSeconds) * 60.0).round();
          if (rpm >= 0 && rpm <= _maxRealisticCadenceRpm) {
            _currentCadenceRpm = rpm;
          }
          _lastCrankUpdateAt = now;
        } else if (_isTimedOut(_lastCrankUpdateAt, now)) {
          _currentCadenceRpm = 0;
        }
      } else {
        _lastCrankUpdateAt = now;
      }

      _lastCrankRevs = revs;
      _lastCrankEventTime = eventTime;
    }

    return CscMetrics(
      speedKmh: _currentSpeedKmh,
      cadenceRpm: _currentCadenceRpm,
      wheelDistanceDeltaM: distanceDeltaM,
      hasWheelData: packet.hasWheelData,
      hasCrankData: packet.hasCrankData,
    );
  }

  /// Mengecek apakah sensor berhenti mengirim event baru melebihi [stopTimeout].
  /// Mengembalikan `true` jika speed atau cadence diturunkan ke 0.
  bool applyStopTimeout({DateTime? now}) {
    final current = now ?? DateTime.now();
    bool changed = false;

    if (_currentSpeedKmh > 0 && _isTimedOut(_lastWheelUpdateAt, current)) {
      _currentSpeedKmh = 0;
      changed = true;
    }

    if (_currentCadenceRpm > 0 && _isTimedOut(_lastCrankUpdateAt, current)) {
      _currentCadenceRpm = 0;
      changed = true;
    }

    return changed;
  }

  double get currentSpeedKmh => _currentSpeedKmh;
  int get currentCadenceRpm => _currentCadenceRpm;

  bool _isTimedOut(DateTime? lastUpdate, DateTime now) {
    if (lastUpdate == null) return false;
    return now.difference(lastUpdate) >= stopTimeout;
  }
}
