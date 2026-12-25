import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gowesspeed/data/services/csc_parser.dart';

List<int> _buildCscPacket({
  int? wheelRevs,
  int? wheelTime,
  int? crankRevs,
  int? crankTime,
}) {
  final hasWheel = wheelRevs != null && wheelTime != null;
  final hasCrank = crankRevs != null && crankTime != null;
  final length = 1 + (hasWheel ? 6 : 0) + (hasCrank ? 4 : 0);
  final data = ByteData(length);
  int flags = 0;
  if (hasWheel) flags |= 0x01;
  if (hasCrank) flags |= 0x02;
  data.setUint8(0, flags);

  int offset = 1;
  if (hasWheel) {
    data.setUint32(offset, wheelRevs, Endian.little);
    data.setUint16(offset + 4, wheelTime, Endian.little);
    offset += 6;
  }
  if (hasCrank) {
    data.setUint16(offset, crankRevs, Endian.little);
    data.setUint16(offset + 2, crankTime, Endian.little);
  }
  return data.buffer.asUint8List();
}

void main() {
  group('CscParser', () {
    test('menghitung kecepatan dan cadence dari dua paket berurutan', () {
      final parser = CscParser(wheelCircumferenceMm: 2105);
      final t0 = DateTime(2026, 1, 1, 7, 0, 0);

      // Paket pertama hanya inisialisasi baseline
      final first = parser.parse(
        _buildCscPacket(
          wheelRevs: 100,
          wheelTime: 1024,
          crankRevs: 50,
          crankTime: 2048,
        ),
        timestamp: t0,
      );
      expect(first, isNotNull);
      expect(first!.speedKmh, 0);
      expect(first.cadenceRpm, 0);

      // 4 putaran roda dalam 1 detik (1024 tick) -> 4 * 2.105 m/s * 3.6 = 30.312 km/h
      // 1.5s? Pakai 2 detik (2048 tick) untuk crank: 3 putaran / 2s * 60 = 90 RPM
      final second = parser.parse(
        _buildCscPacket(
          wheelRevs: 104,
          wheelTime: 2048,
          crankRevs: 53,
          crankTime: 4096,
        ),
        timestamp: t0.add(const Duration(seconds: 1)),
      );
      expect(second, isNotNull);
      expect(second!.speedKmh, closeTo(30.312, 0.01));
      expect(second.wheelDistanceDeltaM, closeTo(8.42, 0.001));
      expect(second.cadenceRpm, 90);
    });

    test('menangani rollover uint32 dan uint16 dengan benar', () {
      final parser = CscParser(wheelCircumferenceMm: 2000);
      final t0 = DateTime(2026, 1, 1, 7, 0, 0);

      parser.parse(
        _buildCscPacket(
          wheelRevs: 0xFFFFFFFE,
          wheelTime: 65000,
          crankRevs: 65534,
          crankTime: 65024,
        ),
        timestamp: t0,
      );

      // Wheel: +4 revs (melewati uint32 max), +1024 ticks (1s) -> 4*2*3.6 = 28.8 km/h
      // Crank: +3 revs (melewati uint16 max), +2048 ticks (2s) -> 90 RPM
      final next = parser.parse(
        _buildCscPacket(
          wheelRevs: 2,
          wheelTime: (65000 + 1024) % 65536,
          crankRevs: 1,
          crankTime: (65024 + 2048) % 65536,
        ),
        timestamp: t0.add(const Duration(seconds: 1)),
      );

      expect(next, isNotNull);
      expect(next!.speedKmh, closeTo(28.8, 0.01));
      expect(next.cadenceRpm, 90);
    });

    test('menurunkan kecepatan dan cadence ke 0 setelah stop timeout', () {
      final parser = CscParser(
        wheelCircumferenceMm: 2000,
        stopTimeout: const Duration(seconds: 3),
      );
      final t0 = DateTime(2026, 1, 1, 7, 0, 0);

      parser.parse(
        _buildCscPacket(
          wheelRevs: 10,
          wheelTime: 1000,
          crankRevs: 10,
          crankTime: 1000,
        ),
        timestamp: t0,
      );
      parser.parse(
        _buildCscPacket(
          wheelRevs: 14,
          wheelTime: 2024,
          crankRevs: 12,
          crankTime: 2024,
        ),
        timestamp: t0.add(const Duration(seconds: 1)),
      );

      expect(parser.currentSpeedKmh, greaterThan(0));
      expect(parser.currentCadenceRpm, greaterThan(0));

      final changedEarly = parser.applyStopTimeout(
        now: t0.add(const Duration(seconds: 2)),
      );
      expect(changedEarly, isFalse);

      final changedAfterTimeout = parser.applyStopTimeout(
        now: t0.add(const Duration(seconds: 4)),
      );
      expect(changedAfterTimeout, isTrue);
      expect(parser.currentSpeedKmh, 0);
      expect(parser.currentCadenceRpm, 0);
    });

    test('mengembalikan null untuk paket kosong atau terpotong', () {
      final parser = CscParser();
      expect(parser.parse([]), isNull);
      expect(parser.parse([0x01, 0x00, 0x00]), isNull);
      expect(parser.parse([0x02, 0x01, 0x02]), isNull);
    });
  });
}
