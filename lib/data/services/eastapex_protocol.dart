import 'dart:convert';
import 'dart:typed_data';

/// Codec untuk protokol BLE **EastApex** (terverifikasi dari log HCI
/// **HAYLOU Solar Neo LS21** pada Service `8800`).
///
/// Struktur frame:
/// `[0xEA] [Length (u16 LE)] [Command (u16 LE)] [Protobuf Payload] [0xEF]`
/// di mana `Length = 2 (command) + payload.length`.
class EastApexFrame {
  const EastApexFrame({
    required this.command,
    required this.payload,
  });

  final int command;
  final Uint8List payload;

  String get payloadHex => EastApexProtocol.toHex(payload);
}

class EastApexBatteryInfo {
  const EastApexBatteryInfo({
    required this.levelPercent,
    this.isCharging = false,
  });

  final int levelPercent;
  final bool isCharging;
}

class EastApexLiveVitals {
  const EastApexLiveVitals({
    this.steps,
    this.calories,
    this.distanceM,
    this.heartRateBpm,
    this.stress,
    this.spo2Percent,
    this.batteryPercent,
  });

  final int? steps;
  final int? calories;
  final int? distanceM;
  final int? heartRateBpm;
  final int? stress;
  final int? spo2Percent;
  final int? batteryPercent;
}

class EastApexWatchInfo {
  const EastApexWatchInfo({
    this.modelCode,
    this.deviceName,
    this.firmwareVersion,
  });

  final String? modelCode;
  final String? deviceName;
  final String? firmwareVersion;

  String? toSummary() {
    final parts = [
      if (deviceName != null && deviceName!.isNotEmpty) deviceName!,
      if (firmwareVersion != null && firmwareVersion!.isNotEmpty)
        firmwareVersion!,
    ];
    return parts.isEmpty ? null : parts.join(' • ');
  }
}

class EastApexProtoField {
  const EastApexProtoField({
    required this.fieldNumber,
    required this.wireType,
    this.varintValue,
    this.bytesValue,
  });

  final int fieldNumber;
  final int wireType;
  final int? varintValue;
  final Uint8List? bytesValue;

  String toReadableString() {
    if (wireType == 0 && varintValue != null) {
      return 'f$fieldNumber=$varintValue';
    }
    if (wireType == 2 && bytesValue != null) {
      final printable = _tryDecodeAscii(bytesValue!);
      if (printable != null) {
        return 'f$fieldNumber="$printable"';
      }
      return 'f$fieldNumber=bytes(${EastApexProtocol.toHex(bytesValue!)})';
    }
    return 'f$fieldNumber(w$wireType)';
  }

  static String? _tryDecodeAscii(Uint8List bytes) {
    if (bytes.isEmpty) return null;
    for (final b in bytes) {
      if (b < 0x20 || b > 0x7E) return null;
    }
    return ascii.decode(bytes, allowInvalid: true);
  }
}

class EastApexProtocol {
  const EastApexProtocol._();

  static const int headerByte = 0xEA;
  static const int footerByte = 0xEF;

  /// Response ACK (`8801`)
  static const int cmdRespondAck = 1;

  /// Wrapper GET request (`8801`): payload `08 [targetCmd]`
  static const int cmdGet = 2;

  /// Info perangkat / model / firmware (`8801`)
  static const int cmdWatchInfo = 3;

  /// Status & persentase baterai (`8801`)
  static const int cmdBatteryInfo = 9;

  /// Trigger sinkronisasi data terbaru (`8801`): payload `08 01`
  static const int cmdSyncData = 29; // 0x1D

  /// Pengaturan interval pemantauan detak jantung otomatis (`8801`): `EA 06 00 32 00 08 01 10 [menit] EF`
  static const int cmdHeartRateInterval = 50; // 0x32

  /// Trigger live vitals / real-time data (`8801`): `EA 04 00 34 00 08 01 EF`
  static const int cmdLiveVitalsTrigger = 52; // 0x34

  /// Live vitals event (`8802`): steps, calories, distance, HR, stress, SpO2, battery
  static const int cmdLiveVitals = 2007; // 0x07D7

  /// History ACK (`8803`): payload `08 [varint historyCmd] 10 03`
  static const int cmdHistoryAck = 3000; // 0x0BB8

  /// History Heart Rate (`8803`)
  static const int cmdHistoryHeartRate = 3003; // 0x0BBB

  static List<int> _encodeVarint(int value) {
    final out = <int>[];
    var v = value;
    while (v >= 0x80) {
      out.add((v & 0x7F) | 0x80);
      v >>= 7;
    }
    out.add(v & 0x7F);
    return out;
  }

  /// Membuat frame EastApex siap kirim.
  static List<int> encodeFrame(int command, [List<int> payload = const []]) {
    final len = 2 + payload.length;
    return [
      headerByte,
      len & 0xFF,
      (len >> 8) & 0xFF,
      command & 0xFF,
      (command >> 8) & 0xFF,
      ...payload,
      footerByte,
    ];
  }

  /// GET request sesuai format asli Haylou Fun: `EA 04 00 02 00 08 [cmd] EF`.
  static List<int> getCommandRequest(int targetCmd) {
    return encodeFrame(cmdGet, [0x08, ..._encodeVarint(targetCmd)]);
  }

  /// `EA 04 00 02 00 08 03 EF`
  static List<int> watchInfoRequest() => getCommandRequest(cmdWatchInfo);

  /// `EA 04 00 02 00 08 09 EF`
  static List<int> batteryRequest() => getCommandRequest(cmdBatteryInfo);

  /// `EA 04 00 1D 00 08 01 EF` — memicu jam mengirim data live (`8802`) & riwayat (`8803`).
  static List<int> syncDataRequest() => encodeFrame(cmdSyncData, [0x08, 0x01]);

  /// `EA 04 00 1D 00 30 06 EF` — permintaan sinkronisasi metrik kesehatan / HR terbaru.
  static List<int> syncHealthRequest() =>
      encodeFrame(cmdSyncData, [0x30, 0x06]);

  /// `EA 04 00 34 00 08 01 EF` — mengaktifkan push data live `cmd=2007` (HR, SpO2, Langkah, Baterai).
  static List<int> liveVitalsTriggerRequest() =>
      encodeFrame(cmdLiveVitalsTrigger, [0x08, 0x01]);

  /// `EA 02 00 34 00 EF` — menghentikan push data live saat gowes selesai (hemat baterai).
  static List<int> stopLiveVitalsRequest() =>
      encodeFrame(cmdLiveVitalsTrigger);

  /// `EA 06 00 32 00 08 01 10 [menit] EF` — mengaktifkan pemantauan HR otomatis di jam.
  static List<int> setHeartRateIntervalRequest({
    bool enabled = true,
    int intervalMinutes = 5,
  }) =>
      encodeFrame(cmdHeartRateInterval, [
        0x08,
        enabled ? 0x01 : 0x00,
        0x10,
        ..._encodeVarint(intervalMinutes.clamp(1, 120)),
      ]);

  /// `EA 07 00 B8 0B 08 [historyCmd varint] 10 03 EF` — ACK paket riwayat di `8803`.
  static List<int> historyAckRequest(int historyCmd) {
    return encodeFrame(
      cmdHistoryAck,
      [0x08, ..._encodeVarint(historyCmd), 0x10, 0x03],
    );
  }

  /// Ekstrak satu atau lebih frame lengkap dari stream buffer bytes.
  /// Mengembalikan `(frames, remainingBuffer)`.
  static (List<EastApexFrame>, List<int>) decodeBuffer(List<int> buffer) {
    final frames = <EastApexFrame>[];
    var index = 0;

    while (index < buffer.length) {
      if (buffer[index] != headerByte) {
        index++;
        continue;
      }

      if (index + 6 > buffer.length) {
        break;
      }

      final length = buffer[index + 1] | (buffer[index + 2] << 8);
      if (length < 2 || length > 4096) {
        index++;
        continue;
      }

      final totalFrameSize = 1 + 2 + length + 1;
      if (index + totalFrameSize > buffer.length) {
        break;
      }

      final footer = buffer[index + totalFrameSize - 1];
      if (footer != footerByte) {
        index++;
        continue;
      }

      final command = buffer[index + 3] | (buffer[index + 4] << 8);
      final payloadStart = index + 5;
      final payloadEnd = index + totalFrameSize - 1;
      final payload = Uint8List.fromList(
        buffer.sublist(payloadStart, payloadEnd),
      );
      frames.add(EastApexFrame(command: command, payload: payload));
      index += totalFrameSize;
    }

    final remaining = index < buffer.length
        ? buffer.sublist(index)
        : <int>[];
    return (frames, remaining);
  }

  /// Decoder Protobuf wire-format sederhana untuk payload EastApex.
  static List<EastApexProtoField> decodeProtoFields(List<int> data) {
    final fields = <EastApexProtoField>[];
    var offset = 0;

    while (offset < data.length) {
      final tagRes = _readVarint(data, offset);
      if (tagRes == null) break;
      final (tag, nextOffset) = tagRes;
      offset = nextOffset;

      final fieldNumber = tag >> 3;
      final wireType = tag & 0x07;
      if (fieldNumber <= 0) break;

      if (wireType == 0) {
        final valRes = _readVarint(data, offset);
        if (valRes == null) break;
        final (value, afterVal) = valRes;
        offset = afterVal;
        fields.add(
          EastApexProtoField(
            fieldNumber: fieldNumber,
            wireType: wireType,
            varintValue: value,
          ),
        );
      } else if (wireType == 2) {
        final lenRes = _readVarint(data, offset);
        if (lenRes == null) break;
        final (len, afterLen) = lenRes;
        if (len < 0 || afterLen + len > data.length) break;
        final bytes = Uint8List.fromList(data.sublist(afterLen, afterLen + len));
        offset = afterLen + len;
        fields.add(
          EastApexProtoField(
            fieldNumber: fieldNumber,
            wireType: wireType,
            bytesValue: bytes,
          ),
        );
      } else if (wireType == 1) {
        if (offset + 8 > data.length) break;
        offset += 8;
        fields.add(
          EastApexProtoField(fieldNumber: fieldNumber, wireType: wireType),
        );
      } else if (wireType == 5) {
        if (offset + 4 > data.length) break;
        offset += 4;
        fields.add(
          EastApexProtoField(fieldNumber: fieldNumber, wireType: wireType),
        );
      } else {
        break;
      }
    }

    return fields;
  }

  /// Parse response `cmd=9` (`EA 04 00 09 00 10 36 EF` → `f2=54` = 54%).
  static EastApexBatteryInfo? parseBatteryPayload(List<int> payload) {
    final fields = decodeProtoFields(payload);
    int? level;
    var isCharging = false;

    for (final f in fields) {
      if (f.wireType == 0 && f.varintValue != null) {
        if (f.fieldNumber == 1) {
          isCharging = f.varintValue == 1;
        } else if (f.fieldNumber == 2 &&
            f.varintValue! >= 0 &&
            f.varintValue! <= 100) {
          level = f.varintValue;
        }
      }
    }

    if (level == null) return null;
    return EastApexBatteryInfo(levelPercent: level, isCharging: isCharging);
  }

  /// Parse response `cmd=3` (`WATCH_INFO`).
  static EastApexWatchInfo? parseWatchInfoPayload(List<int> payload) {
    final fields = decodeProtoFields(payload);
    String? modelCode;
    String? deviceName;
    String? firmwareVersion;

    for (final f in fields) {
      if (f.wireType == 2 && f.bytesValue != null) {
        final s = EastApexProtoField._tryDecodeAscii(f.bytesValue!);
        if (s == null || s.trim().isEmpty) continue;
        if (f.fieldNumber == 1) modelCode = s.trim();
        if (f.fieldNumber == 2) deviceName = s.trim();
        if (f.fieldNumber == 3) firmwareVersion = s.trim();
      }
    }

    if (modelCode == null && deviceName == null && firmwareVersion == null) {
      return null;
    }
    return EastApexWatchInfo(
      modelCode: modelCode,
      deviceName: deviceName,
      firmwareVersion: firmwareVersion,
    );
  }

  /// Parse event `cmd=2007` (`0x07D7`) di channel `8802`.
  /// Terverifikasi dari log LS21:
  /// - `f1` = steps
  /// - `f2` = calories
  /// - `f3` = distance
  /// - `f5` = heartRateBpm (e.g. `0x46` = 70, `0x4C` = 76)
  /// - `f6` = stress
  /// - `f7` = spo2Percent (e.g. `0x61` = 97%)
  /// - `f8` = batteryPercent (e.g. `0x36` = 54%)
  static EastApexLiveVitals parseLiveVitalsPayload(List<int> payload) {
    final fields = decodeProtoFields(payload);
    int? steps;
    int? calories;
    int? distanceM;
    int? hr;
    int? stress;
    int? spo2;
    int? battery;

    for (final f in fields) {
      if (f.wireType != 0 || f.varintValue == null) continue;
      final v = f.varintValue!;
      switch (f.fieldNumber) {
        case 1:
          steps = v;
        case 2:
          calories = v;
        case 3:
          distanceM = v;
        case 5:
          if (v >= 30 && v <= 240) hr = v;
        case 6:
          if (v >= 0 && v <= 100) stress = v;
        case 7:
          if (v >= 70 && v <= 100) spo2 = v;
        case 8:
          if (v >= 0 && v <= 100) battery = v;
      }
    }

    return EastApexLiveVitals(
      steps: steps,
      calories: calories,
      distanceM: distanceM,
      heartRateBpm: hr,
      stress: stress,
      spo2Percent: spo2,
      batteryPercent: battery,
    );
  }

  /// Parse paket riwayat detak jantung `cmd=3003` (`0x0BBB`) di channel `8803`.
  /// Mengembalikan BPM terbaru (valid 30..240) jika ada.
  static int? parseLatestHistoryHeartRate(List<int> payload) {
    final fields = decodeProtoFields(payload);
    int? latestTimestamp;
    int? latestBpm;

    for (final f in fields) {
      if (f.fieldNumber == 2 && f.wireType == 2 && f.bytesValue != null) {
        final subFields = decodeProtoFields(f.bytesValue!);
        int? ts;
        int? bpm;
        for (final sf in subFields) {
          if (sf.wireType == 0 && sf.varintValue != null) {
            if (sf.fieldNumber == 1) ts = sf.varintValue;
            if (sf.fieldNumber == 2 &&
                sf.varintValue! >= 30 &&
                sf.varintValue! <= 240) {
              bpm = sf.varintValue;
            }
          }
        }
        if (bpm != null) {
          if (latestTimestamp == null ||
              (ts != null && ts >= latestTimestamp)) {
            latestTimestamp = ts;
            latestBpm = bpm;
          }
        }
      }
    }

    return latestBpm;
  }

  static (int, int)? _readVarint(List<int> data, int offset) {
    var result = 0;
    var shift = 0;
    var i = offset;
    while (i < data.length && shift < 64) {
      final b = data[i++];
      result |= (b & 0x7F) << shift;
      if ((b & 0x80) == 0) {
        return (result, i);
      }
      shift += 7;
    }
    return null;
  }

  static String toHex(List<int> bytes) {
    return bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
  }
}
