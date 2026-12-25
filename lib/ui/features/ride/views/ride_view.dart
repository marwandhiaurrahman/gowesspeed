import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/ride_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../music/view_models/music_view_model.dart';
import '../view_models/ride_view_model.dart';
import 'widgets/route_map_card.dart';

class RideView extends StatefulWidget {
  const RideView({
    super.key,
    required this.viewModel,
    required this.onOpenSensors,
    this.musicViewModel,
    this.onOpenMusic,
  });

  final RideViewModel viewModel;
  final VoidCallback onOpenSensors;
  final MusicViewModel? musicViewModel;
  final VoidCallback? onOpenMusic;

  @override
  State<RideView> createState() => _RideViewState();
}

class _RideViewState extends State<RideView> {
  static const LatLng _defaultCenter = LatLng(-6.2186, 106.8025);
  final MapController _mapController = MapController();

  bool _followRider = true;
  bool _isDarkMap = true;
  bool _isExpanded = false;
  LatLng? _lastMovedPosition;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onViewModelChanged);
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onViewModelChanged);
    super.dispose();
  }

  void _onViewModelChanged() {
    final t = widget.viewModel.telemetry;
    final pos = t.currentPosition;
    if (_followRider &&
        (t.status == RideStatus.recording || t.status == RideStatus.idle) &&
        pos != null &&
        pos != _lastMovedPosition) {
      _lastMovedPosition = pos;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _mapController.move(pos, _mapController.camera.zoom);
      });
    }
  }

  void _recenter() {
    final target = widget.viewModel.telemetry.currentPosition;
    setState(() {
      _followRider = true;
    });
    if (target != null) {
      _mapController.move(target, 15.5);
    }
    if (widget.viewModel.isHardwareMode) {
      unawaited(
        widget.viewModel.locateCurrentPosition(
          requestPermissionIfNeeded: true,
        ),
      );
    }
  }

  void _toggleMapStyle() {
    setState(() {
      _isDarkMap = !_isDarkMap;
    });
  }

  void _toggleExpanded() {
    setState(() {
      _isExpanded = !_isExpanded;
    });
  }

  @override
  Widget build(BuildContext context) {
    final listenable = widget.musicViewModel != null
        ? Listenable.merge([widget.viewModel, widget.musicViewModel!])
        : widget.viewModel;

    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final t = widget.viewModel.telemetry;
        final sensor = widget.viewModel.primaryConnectedSensor;
        final currentPos = t.currentPosition ?? _defaultCenter;
        final musicVm = widget.musicViewModel;

        return Stack(
          children: [
            // Full-screen interactive map background
            Positioned.fill(
              child: LiveRideMap(
                mapController: _mapController,
                routePoints: t.routePoints,
                currentPosition: currentPos,
                isDarkMap: _isDarkMap,
                headingDeg: t.headingDeg,
                showCurrentMarker:
                    t.currentPosition != null || !widget.viewModel.isHardwareMode,
                onUserDrag: () {
                  if (_followRider) {
                    setState(() {
                      _followRider = false;
                    });
                  }
                },
              ),
            ),

            // Top overlay controls (status + sensor button)
            Positioned(
              top: 12,
              left: 14,
              right: 14,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _FloatingStatusPill(
                          icon: Icons.gps_fixed_rounded,
                          label: t.status == RideStatus.recording
                              ? 'GPS Aktif'
                              : (!widget.viewModel.isHardwareMode ||
                                      t.currentPosition != null)
                              ? 'GPS Siap'
                              : 'Mencari GPS...',
                          color: (t.status == RideStatus.recording ||
                                  !widget.viewModel.isHardwareMode ||
                                  t.currentPosition != null)
                              ? AppTheme.successGreen
                              : AppTheme.warningAmber,
                        ),
                        InkWell(
                          onTap: widget.onOpenSensors,
                          borderRadius: BorderRadius.circular(24),
                          child: _FloatingStatusPill(
                            icon: sensor != null
                                ? Icons.bluetooth_connected_rounded
                                : Icons.bluetooth_disabled_rounded,
                            label: sensor != null ? 'Sensor OK' : 'No Sensor',
                            color: sensor != null
                                ? AppTheme.cadenceCyan
                                : AppTheme.warningAmber,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (widget.onOpenMusic != null) ...[
                    _FloatingCircleButton(
                      tooltip: 'Musik Gowes',
                      icon: Icons.music_note_rounded,
                      iconColor: widget.musicViewModel?.isPlaying == true
                          ? AppTheme.primaryOrange
                          : Colors.white,
                      onTap: widget.onOpenMusic!,
                    ),
                    const SizedBox(width: 8),
                  ],
                  _FloatingCircleButton(
                    tooltip: 'Pengaturan Sensor',
                    icon: Icons.settings_rounded,
                    onTap: widget.onOpenSensors,
                  ),
                ],
              ),
            ),

            // Bottom area: map action buttons + floating metrics card + control bar
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            '© OpenStreetMap',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _FloatingCircleButton(
                              tooltip: _isDarkMap
                                  ? 'Mode Peta Terang'
                                  : 'Mode Peta Gelap',
                              icon: Icons.layers_rounded,
                              onTap: _toggleMapStyle,
                            ),
                            const SizedBox(height: 10),
                            _FloatingCircleButton(
                              tooltip: 'Fokus ke posisi',
                              icon: _followRider
                                  ? Icons.my_location_rounded
                                  : Icons.location_searching_rounded,
                              iconColor: _followRider
                                  ? AppTheme.cadenceCyan
                                  : Colors.white,
                              onTap: _recenter,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (musicVm != null && musicVm.currentTrack != null) ...[
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: _RideMiniMusicBar(
                            viewModel: musicVm,
                            onOpenMusic: widget.onOpenMusic,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: _FloatingMetricsPanel(
                          telemetry: t,
                          isExpanded: _isExpanded,
                          onToggleExpand: _toggleExpanded,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _BottomActionDrawer(
                    status: t.status,
                    onStart: widget.viewModel.startRide,
                    onPause: widget.viewModel.pauseRide,
                    onStop: widget.viewModel.stopAndSaveRide,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FloatingStatusPill extends StatelessWidget {
  const _FloatingStatusPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xD90E1015),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingCircleButton extends StatelessWidget {
  const _FloatingCircleButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.iconColor = Colors.white,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xE0111318),
      shape: const CircleBorder(
        side: BorderSide(color: Color(0x33FFFFFF)),
      ),
      elevation: 4,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: iconColor, size: 22),
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      ),
    );
  }
}

class _FloatingMetricsPanel extends StatelessWidget {
  const _FloatingMetricsPanel({
    required this.telemetry,
    required this.isExpanded,
    required this.onToggleExpand,
  });

  final RideTelemetry telemetry;
  final bool isExpanded;
  final VoidCallback onToggleExpand;

  static String _formatGrade(double grade) {
    final sign = grade > 0.05 ? '+' : '';
    return '$sign${grade.toStringAsFixed(1)}%';
  }

  static Color _gradeColor(double grade) {
    if (grade >= 7.0) return AppTheme.primaryOrange;
    if (grade >= 3.0) return AppTheme.warningAmber;
    if (grade <= -2.0) return AppTheme.successGreen;
    return Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: const Color(0xEB0B0D11),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SizedBox(width: 28),
              const Expanded(
                child: Text(
                  'Bersepeda',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              SizedBox(
                width: 28,
                height: 28,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: isExpanded ? 'Ciutkan grafik' : 'Tampilkan grafik',
                  onPressed: onToggleExpand,
                  icon: Icon(
                    isExpanded
                        ? Icons.close_fullscreen_rounded
                        : Icons.open_in_full_rounded,
                    size: 18,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Primary row: Durasi | Kecepatan (Hero) | Jarak
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: _MetricReadout(
                  value: telemetry.formattedDuration,
                  label: 'Waktu',
                  valueSize: 20,
                ),
              ),
              Expanded(
                flex: 2,
                child: _MetricReadout(
                  value: telemetry.speedKmh.toStringAsFixed(1),
                  label: 'Kecepatan (km/j)',
                  valueSize: 44,
                  valueColor: Colors.white,
                ),
              ),
              Expanded(
                child: _MetricReadout(
                  value: telemetry.distanceKm.toStringAsFixed(2),
                  label: 'Jarak (km)',
                  valueSize: 20,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
          const SizedBox(height: 10),
          // Secondary row: Cadence | Rata-rata | Elevasi | Kemiringan
          Row(
            children: [
              Expanded(
                child: _MetricReadout(
                  value: '${telemetry.cadenceRpm}',
                  label: 'Cadence',
                  valueSize: 18,
                  valueColor: AppTheme.cadenceCyan,
                ),
              ),
              Expanded(
                child: _MetricReadout(
                  value: telemetry.avgSpeedKmh.toStringAsFixed(1),
                  label: 'Avg km/j',
                  valueSize: 18,
                ),
              ),
              Expanded(
                child: _MetricReadout(
                  value: '+${telemetry.elevationGainM}m',
                  label: 'Elevasi',
                  valueSize: 18,
                ),
              ),
              Expanded(
                child: _MetricReadout(
                  value: _formatGrade(telemetry.gradePercent),
                  label: 'Kemiringan',
                  valueSize: 18,
                  valueColor: _gradeColor(telemetry.gradePercent),
                ),
              ),
              if (telemetry.heartRateBpm > 0)
                Expanded(
                  child: _MetricReadout(
                    value: '${telemetry.heartRateBpm}',
                    label: 'HR (BPM)',
                    valueSize: 18,
                    valueColor: Colors.pinkAccent,
                  ),
                ),
            ],
          ),
          if (isExpanded) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
            const SizedBox(height: 10),
            SizedBox(
              height: 92,
              child: _MiniTrendChart(
                speedHistory: telemetry.speedHistory,
                cadenceHistory: telemetry.cadenceHistory,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricReadout extends StatelessWidget {
  const _MetricReadout({
    required this.value,
    required this.label,
    required this.valueSize,
    this.valueColor = Colors.white,
  });

  final String value;
  final String label;
  final double valueSize;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              fontSize: valueSize,
              fontWeight: FontWeight.w800,
              color: valueColor,
              height: 1.05,
              letterSpacing: valueSize > 30 ? -1.2 : -0.3,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _MiniTrendChart extends StatelessWidget {
  const _MiniTrendChart({
    required this.speedHistory,
    required this.cadenceHistory,
  });

  final List<double> speedHistory;
  final List<double> cadenceHistory;

  @override
  Widget build(BuildContext context) {
    final speedSpots = [
      for (var i = 0; i < speedHistory.length; i++)
        FlSpot(i.toDouble(), speedHistory[i]),
    ];
    final cadenceSpots = [
      for (var i = 0; i < cadenceHistory.length; i++)
        FlSpot(i.toDouble(), cadenceHistory[i] / 2.5),
    ];

    return LineChart(
      LineChartData(
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(show: false),
        borderData: FlBorderData(show: false),
        minY: 0,
        maxY: 50,
        lineBarsData: [
          LineChartBarData(
            spots: speedSpots.isEmpty ? const [FlSpot(0, 0)] : speedSpots,
            isCurved: true,
            color: AppTheme.primaryOrange,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: AppTheme.primaryOrange.withValues(alpha: 0.16),
            ),
          ),
          LineChartBarData(
            spots: cadenceSpots.isEmpty ? const [FlSpot(0, 0)] : cadenceSpots,
            isCurved: true,
            color: AppTheme.cadenceCyan,
            barWidth: 2,
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }
}

class _BottomActionDrawer extends StatelessWidget {
  const _BottomActionDrawer({
    required this.status,
    required this.onStart,
    required this.onPause,
    required this.onStop,
  });

  final RideStatus status;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: const BoxDecoration(
        color: Color(0xFF0B0D11),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: Color(0x22FFFFFF))),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              if (status == RideStatus.idle)
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: onStart,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 24),
                    label: const Text(
                      'Mulai',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                )
              else if (status == RideStatus.recording)
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: onPause,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.pause_rounded, size: 24),
                    label: const Text(
                      'Jeda',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: onStart,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 24),
                          label: const Text(
                            'Lanjut',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: OutlinedButton.icon(
                          onPressed: onStop,
                          style: OutlinedButton.styleFrom(
                            shape: const StadiumBorder(),
                            side: const BorderSide(
                              color: AppTheme.primaryOrange,
                              width: 1.5,
                            ),
                            foregroundColor: AppTheme.primaryOrange,
                          ),
                          icon: const Icon(Icons.stop_rounded, size: 22),
                          label: const Text(
                            'Simpan',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RideMiniMusicBar extends StatelessWidget {
  const _RideMiniMusicBar({
    required this.viewModel,
    this.onOpenMusic,
  });

  final MusicViewModel viewModel;
  final VoidCallback? onOpenMusic;

  @override
  Widget build(BuildContext context) {
    final track = viewModel.currentTrack;
    if (track == null) return const SizedBox.shrink();

    return Material(
      color: AppTheme.surface.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onOpenMusic,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: viewModel.isPlaying
                  ? AppTheme.primaryOrange.withValues(alpha: 0.65)
                  : AppTheme.border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                viewModel.isPlaying
                    ? Icons.graphic_eq_rounded
                    : Icons.music_note_rounded,
                color: AppTheme.primaryOrange,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Lagu sebelumnya',
                onPressed: viewModel.playPrevious,
                icon: const Icon(
                  Icons.skip_previous_rounded,
                  color: AppTheme.textPrimary,
                  size: 22,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: viewModel.isPlaying ? 'Jeda' : 'Putar',
                onPressed: viewModel.togglePlayPause,
                icon: Icon(
                  viewModel.isPlaying
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  color: AppTheme.primaryOrange,
                  size: 28,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Lagu berikutnya',
                onPressed: viewModel.playNext,
                icon: const Icon(
                  Icons.skip_next_rounded,
                  color: AppTheme.textPrimary,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
