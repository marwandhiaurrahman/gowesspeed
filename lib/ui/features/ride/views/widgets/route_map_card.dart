import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

class LiveRideMap extends StatelessWidget {
  const LiveRideMap({
    super.key,
    required this.mapController,
    required this.routePoints,
    required this.currentPosition,
    required this.isDarkMap,
    this.showCurrentMarker = true,
    this.onUserDrag,
  });

  final MapController mapController;
  final List<LatLng> routePoints;
  final LatLng currentPosition;
  final bool isDarkMap;
  final bool showCurrentMarker;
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
            if (showCurrentMarker)
              Marker(
                point: currentPosition,
                width: 34,
                height: 34,
                child: Container(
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
              ),
          ],
        ),
      ],
    );
  }
}
