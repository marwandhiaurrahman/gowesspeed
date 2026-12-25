/// Parser untuk karakteristik standar BLE Heart Rate Measurement (`0x2A37`).
///
/// Format sesuai Bluetooth SIG GATT Specification:
/// - Byte 0 (Flags):
///   - Bit 0: `0` = HR uint8 (1 byte), `1` = HR uint16 LE (2 byte)
///   - Bit 1..2: Sensor Contact Status
///   - Bit 3: Energy Expended Status
///   - Bit 4: RR-Interval Status
class HeartRateMeasurement {
  const HeartRateMeasurement({
    required this.bpm,
    this.sensorContactSupported = false,
    this.sensorContactDetected = false,
  });

  final int bpm;
  final bool sensorContactSupported;
  final bool sensorContactDetected;
}

class HeartRateParser {
  const HeartRateParser._();

  static HeartRateMeasurement? parse(List<int> bytes) {
    if (bytes.length < 2) return null;

    final flags = bytes[0];
    final isUint16 = (flags & 0x01) != 0;
    final contactBits = (flags >> 1) & 0x03;
    final contactSupported = contactBits == 0x02 || contactBits == 0x03;
    final contactDetected = contactBits == 0x03;

    int bpm;
    if (isUint16) {
      if (bytes.length < 3) return null;
      bpm = bytes[1] | (bytes[2] << 8);
    } else {
      bpm = bytes[1];
    }

    if (bpm < 0 || bpm > 260) return null;

    return HeartRateMeasurement(
      bpm: bpm,
      sensorContactSupported: contactSupported,
      sensorContactDetected: contactDetected,
    );
  }
}
