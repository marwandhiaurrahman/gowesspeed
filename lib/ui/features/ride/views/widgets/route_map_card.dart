import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../../domain/models/group_ride_models.dart';

class LiveRideMap extends StatelessWidget {
  const LiveRideMap({
    super.key,
    required this.mapController,
    required this.routePoints,
    required this.currentPosition,
    required this.isDarkMap,
    this.headingDeg,
    this.showCurrentMarker = true,
    this.remoteParticipants = const [],
    this.onUserDrag,
  });

  final MapController mapController;
  final List<LatLng> routePoints;
  final LatLng currentPosition;
  final bool isDarkMap;
  final double? headingDeg;
  final bool showCurrentMarker;
  final List<GroupParticipant> remoteParticipants;
  final VoidCallback? onUserDrag;

  /// Dark mode inversion matrix for OpenStreetMap raster tiles.
  static const List<double> _darkMapMatrix = <double>[
    -0.82, 0, 0, 0, 212,
    0, -0.82, 0, 0, 218,
    0, 0, -0.78, 0, 230,
    0, 0, 0, 1, 0,
  ];

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: currentPosition,
        initialZoom: 15.5,
        minZoom: 4.0,
        maxZoom: 19.0,
        onPositionChanged: (_, hasGesture) {
          if (hasGesture && onUserDrag != null) {
            onUserDrag!();
          }
        },
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.gowesspeed.app',
          tileBuilder: (context, tileWidget, tile) {
            if (!isDarkMap) return tileWidget;
            return ColorFiltered(
              colorFilter: const ColorFilter.matrix(_darkMapMatrix),
              child: tileWidget,
            );
          },
        ),
        if (routePoints.length >= 2)
          PolylineLayer(
            polylines: [
              Polyline(
                points: routePoints,
                strokeWidth: 5.5,
                color: AppTheme.primaryOrange,
                borderStrokeWidth: 2,
                borderColor: Colors.black.withValues(alpha: 0.45),
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            if (routePoints.isNotEmpty)
              Marker(
                point: routePoints.first,
                width: 16,
                height: 16,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppTheme.successGreen,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            for (final friend in remoteParticipants)
              if (friend.lastLocation != null)
                Marker(
                  point: friend.lastLocation!,
                  width: 96,
                  height: 54,
                  child: _GroupFriendMarker(participant: friend),
                ),
            if (showCurrentMarker)
              Marker(
                point: currentPosition,
                width: 68,
                height: 68,
                child: _RiderLocationMarker(headingDeg: headingDeg),
              ),
          ],
        ),
      ],
    );
  }
}

class _RiderLocationMarker extends StatelessWidget {
  const _RiderLocationMarker({this.headingDeg});

  final double? headingDeg;

  @override
  Widget build(BuildContext context) {
    final hasHeading = headingDeg != null && headingDeg!.isFinite;

    if (!hasHeading) {
      return Center(
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: const Color(0xFF3B82F6).withValues(alpha: 0.28),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Transform.rotate(
      angle: headingDeg! * math.pi / 180.0,
      child: CustomPaint(
        size: const Size(68, 68),
        painter: _HeadingMarkerPainter(),
      ),
    );
  }
}

/// Menggambar penanda posisi dengan kerucut arah depan, panah navigasi putih
/// bertepi biru menghadap ke atas (Utara / 0°), dan ekor kecil di belakang
/// agar pengguna langsung mengenali arah depan dan belakang.
class _HeadingMarkerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // 1. Kerucut sorot arah depan (translucent blue beam)
    final coneRect = Rect.fromCircle(center: center, radius: size.width * 0.48);
    final conePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF3B82F6).withValues(alpha: 0.42),
          const Color(0xFF3B82F6).withValues(alpha: 0.0),
        ],
      ).createShader(coneRect)
      ..style = PaintingStyle.fill;

    canvas.drawArc(
      coneRect,
      -math.pi / 2 - (math.pi / 6), // -120° (kiri depan)
      math.pi / 3, // lebar 60°
      true,
      conePaint,
    );

    // 2. Halo lingkaran lembut di tengah
    final haloPaint = Paint()
      ..color = const Color(0xFF3B82F6).withValues(alpha: 0.24)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 15, haloPaint);

    // 3. Panah navigasi (ujung tajam = depan, lekukan dalam = belakang)
    final arrowPath = Path()
      ..moveTo(center.dx, center.dy - 14) // Ujung depan (atas)
      ..lineTo(center.dx + 10.5, center.dy + 10) // Sayap kanan belakang
      ..lineTo(center.dx, center.dy + 5.5) // Lekukan belakang
      ..lineTo(center.dx - 10.5, center.dy + 10) // Sayap kiri belakang
      ..close();

    // Bayangan tipis
    canvas.drawShadow(arrowPath, Colors.black.withValues(alpha: 0.55), 4, false);

    // Isi biru navigasi
    final fillPaint = Paint()
      ..color = const Color(0xFF2563EB)
      ..style = PaintingStyle.fill;
    canvas.drawPath(arrowPath, fillPaint);

    // Garis tepi putih agar kontras di peta gelap maupun terang
    final strokePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.6
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(arrowPath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GroupFriendMarker extends StatelessWidget {
  const _GroupFriendMarker({required this.participant});

  final GroupParticipant participant;

  @override
  Widget build(BuildContext context) {
    final ringColor = participant.isSpeaking
        ? AppTheme.successGreen
        : AppTheme.cadenceCyan;
    final initial = participant.displayName.trim().isNotEmpty
        ? participant.displayName.trim()[0].toUpperCase()
        : '?';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xE00B0D11),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: ringColor.withValues(alpha: 0.8)),
          ),
          child: Text(
            '${participant.displayName} · ${participant.speedKmh.toStringAsFixed(0)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: ringColor,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: ringColor.withValues(alpha: 0.5),
                blurRadius: participant.isSpeaking ? 10 : 4,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: Color(0xFF06161C),
            ),
          ),
        ),
      ],
    );
  }
}
