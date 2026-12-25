import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/permission_service.dart';
import '../../../../domain/models/ride_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../ride/view_models/ride_view_model.dart';

class SensorsView extends StatefulWidget {
  const SensorsView({super.key, required this.viewModel});

  final RideViewModel viewModel;

  static const List<(String, int)> _wheelPresets = [
    ('700x23c (Road)', 2096),
    ('700x25c (Road)', 2105),
    ('700x28c (Road)', 2136),
    ('27.5" x 2.1 (MTB)', 2148),
    ('29" x 2.1 (MTB)', 2288),
  ];

  @override
  State<SensorsView> createState() => _SensorsViewState();
}

class _SensorsViewState extends State<SensorsView> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.viewModel.refreshPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.viewModel.refreshPermissions();
    }
  }

  Future<void> _handleWatchScanPressed() async {
    final result = await widget.viewModel.triggerWatchScan();
    if (!mounted) return;
    if (result == ScanStartResult.bluetoothDisabled) {
      await _promptEnableBluetooth(onEnabled: widget.viewModel.triggerWatchScan);
    }
  }

  Future<void> _promptEnableBluetooth({
    required Future<ScanStartResult> Function() onEnabled,
  }) async {
    final shouldTurnOn = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(
              Icons.bluetooth_disabled_rounded,
              color: AppTheme.warningAmber,
            ),
            SizedBox(width: 10),
            Expanded(child: Text('Bluetooth Belum Aktif')),
          ],
        ),
        content: const Text(
          'Aktifkan Bluetooth pada smartphone Anda untuk memindai dan menghubungkan perangkat BLE.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryOrange,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.bluetooth_rounded, size: 18),
            label: const Text('Aktifkan'),
          ),
        ],
      ),
    );

    if (shouldTurnOn == true && mounted) {
      final turnedOn = await widget.viewModel.turnOnBluetooth();
      if (!mounted) return;
      if (turnedOn) {
        await onEnabled();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Bluetooth belum aktif. Silakan aktifkan melalui pengaturan smartphone.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _handleScanPressed() async {
    final result = await widget.viewModel.triggerScan();
    if (!mounted) return;

    if (result == ScanStartResult.bluetoothDisabled) {
      await _promptEnableBluetooth(onEnabled: widget.viewModel.triggerScan);
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = widget.viewModel;
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sensor Sepeda (BLE)',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Profil CSC 0x1816 • Characteristic 0x2A5B',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: viewModel.isScanning
                          ? null
                          : _handleScanPressed,
                      icon: viewModel.isScanning
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.bluetooth_searching_rounded),
                      label: Text(viewModel.isScanning ? 'Mencari...' : 'Scan'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _PermissionStatusCard(
                  status: viewModel.permissionStatus,
                  isRequesting: viewModel.isRequestingPermissions,
                  hasChecked: viewModel.hasCheckedPermissions,
                  onRequest: () => viewModel.requestPermissions(),
                  onOpenSettings: () => viewModel.openPermissionSettings(),
                  onRefresh: () => viewModel.refreshPermissions(),
                ),
                const SizedBox(height: 16),
                _BikeSensorCard(
                  viewModel: viewModel,
                  wheelPresets: SensorsView._wheelPresets,
                  onScan: _handleScanPressed,
                ),
                const SizedBox(height: 16),
                _SmartwatchSection(
                  viewModel: viewModel,
                  onScan: _handleWatchScanPressed,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BikeSensorCard extends StatelessWidget {
  const _BikeSensorCard({
    required this.viewModel,
    required this.wheelPresets,
    required this.onScan,
  });

  final RideViewModel viewModel;
  final List<(String, int)> wheelPresets;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final connected = viewModel.primaryConnectedSensor;
    final hasConnected = connected != null;
    final telemetry = viewModel.telemetry;
    final mode = viewModel.cscSensorMode;
    final effectiveMode = viewModel.effectiveCscMode;
    final showWheelSize = mode != CscSensorMode.cadence;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: hasConnected
              ? AppTheme.cadenceCyan.withValues(alpha: 0.55)
              : AppTheme.border,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.speed_rounded,
                    color: AppTheme.primaryOrange,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Speed & Cadence',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasConnected
                            ? '${connected.name} • Terhubung'
                            : 'Sensor Sepeda BLE (CSC 0x1816)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: hasConnected
                              ? AppTheme.cadenceCyan
                              : AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (hasConnected)
                  OutlinedButton(
                    onPressed: () =>
                        viewModel.toggleSensorConnection(connected.id),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppTheme.cadenceCyan),
                      foregroundColor: AppTheme.cadenceCyan,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: const Text('Putus'),
                  )
                else
                  FilledButton.tonalIcon(
                    onPressed: viewModel.isScanning ? null : onScan,
                    icon: viewModel.isScanning
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(
                            Icons.bluetooth_searching_rounded,
                            size: 16,
                          ),
                    label: Text(viewModel.isScanning ? 'Mencari...' : 'Scan'),
                  ),
              ],
            ),

            // Sensor mode selector (Otomatis / Cadence / Speed)
            const SizedBox(height: 14),
            Row(
              children: [
                const Text(
                  'Mode Sensor',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const Spacer(),
                if (mode == CscSensorMode.auto &&
                    effectiveMode != CscSensorMode.auto)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color:
                          (effectiveMode == CscSensorMode.cadence
                                  ? AppTheme.cadenceCyan
                                  : AppTheme.primaryOrange)
                              .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Terdeteksi: ${effectiveMode.label}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: effectiveMode == CscSensorMode.cadence
                            ? AppTheme.cadenceCyan
                            : AppTheme.primaryOrange,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<CscSensorMode>(
                segments: const [
                  ButtonSegment(
                    value: CscSensorMode.auto,
                    label: Text('Otomatis'),
                    icon: Icon(Icons.auto_awesome_rounded, size: 15),
                  ),
                  ButtonSegment(
                    value: CscSensorMode.cadence,
                    label: Text('Cadence'),
                    icon: Icon(Icons.rotate_right_rounded, size: 15),
                  ),
                  ButtonSegment(
                    value: CscSensorMode.speed,
                    label: Text('Speed'),
                    icon: Icon(Icons.speed_rounded, size: 15),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    viewModel.setCscSensorMode(selection.first);
                  }
                },
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  backgroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) {
                      return AppTheme.primaryOrange.withValues(alpha: 0.22);
                    }
                    return AppTheme.surfaceElevated;
                  }),
                  foregroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) {
                      return Colors.white;
                    }
                    return AppTheme.textSecondary;
                  }),
                  side: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) {
                      return const BorderSide(color: AppTheme.primaryOrange);
                    }
                    return const BorderSide(color: AppTheme.border);
                  }),
                ),
              ),
            ),

            // Live Speed & Cadence tiles when connected
            if (hasConnected) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _WatchMetricTile(
                      icon: Icons.rotate_right_rounded,
                      iconColor: AppTheme.cadenceCyan,
                      label: 'Cadence',
                      value: '${telemetry.cadenceRpm}',
                      unit: 'RPM',
                      highlight: telemetry.cadenceRpm > 0,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _WatchMetricTile(
                      icon: Icons.speed_rounded,
                      iconColor: AppTheme.primaryOrange,
                      label: 'Kecepatan',
                      value: telemetry.speedKmh.toStringAsFixed(1),
                      unit: 'km/j',
                      highlight: telemetry.speedKmh > 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Putar pedal atau roda sebentar untuk melihat angka RPM/km/j secara langsung.',
                style: TextStyle(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],

            // Discovered sensors list or empty state
            const SizedBox(height: 12),
            if (viewModel.sensors.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Text(
                  viewModel.isScanning
                      ? 'Mencari sensor CSC (0x1816)...'
                      : 'Putar roda atau pedal sebentar agar sensor bangun, lalu tekan Scan.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
              )
            else
              for (final sensor in viewModel.sensors) ...[
                if (!sensor.isConnected)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bluetooth_rounded,
                          color: AppTheme.textSecondary,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sensor.name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${sensor.typeLabel} • ${sensor.rssi} dBm',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () =>
                              viewModel.toggleSensorConnection(sensor.id),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text(
                            'Hubungkan',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],

            // Wheel circumference section merged inside the same card
            if (showWheelSize) ...[
              const Divider(color: AppTheme.border, height: 24),
              const Row(
                children: [
                  Icon(
                    Icons.tire_repair_rounded,
                    color: AppTheme.primaryOrange,
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Ukuran Keliling Roda',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Hanya diperlukan jika sensor dipasang di hub roda (mode Speed).',
                style: TextStyle(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in wheelPresets)
                    ChoiceChip(
                      label: Text('${preset.$1} • ${preset.$2} mm'),
                      selected: viewModel.wheelCircumferenceMm == preset.$2,
                      onSelected: (_) =>
                          viewModel.updateWheelCircumference(preset.$2),
                      selectedColor: AppTheme.primaryOrange.withValues(
                        alpha: 0.22,
                      ),
                      backgroundColor: AppTheme.surfaceElevated,
                      checkmarkColor: AppTheme.primaryOrange,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: viewModel.wheelCircumferenceMm == preset.$2
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: viewModel.wheelCircumferenceMm == preset.$2
                            ? Colors.white
                            : AppTheme.textSecondary,
                      ),
                      side: BorderSide(
                        color: viewModel.wheelCircumferenceMm == preset.$2
                            ? AppTheme.primaryOrange
                            : AppTheme.border,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ] else ...[
              const Divider(color: AppTheme.border, height: 24),
              const Text(
                'Mode Cadence aktif: RPM dibaca dari sensor crank, sedangkan kecepatan & jarak diambil otomatis dari GPS.',
                style: TextStyle(
                  fontSize: 11,
                  color: AppTheme.cadenceCyan,
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '1 sensor dual-mode aktif sebagai Speed ATAU Cadence. Untuk keduanya sekaligus, pakai 2 unit sensor.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () => _showMountingGuideSheet(context),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.cadenceCyan,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                  icon: const Icon(Icons.menu_book_rounded, size: 15),
                  label: const Text(
                    'Cara Pasang',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showMountingGuideSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(
                      Icons.construction_rounded,
                      color: AppTheme.primaryOrange,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Panduan Pasang Sensor',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: AppTheme.border),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Image.asset(
                      'assets/images/sensor_mounting_guide.jpg',
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const _GuideStepCard(
                  icon: Icons.speed_rounded,
                  accent: AppTheme.primaryOrange,
                  title: 'Mode SPEED • Hub Roda',
                  bullets: [
                    'Pasang sensor di bagian tengah hub roda (depan atau belakang) dengan karet elastis.',
                    'Pastikan posisi rapat dan tidak menyentuh jari-jari atau rotor rem cakram.',
                    'Pilih Ukuran Keliling Roda yang sesuai di aplikasi GowesSpeed.',
                  ],
                ),
                const SizedBox(height: 10),
                const _GuideStepCard(
                  icon: Icons.rotate_right_rounded,
                  accent: AppTheme.cadenceCyan,
                  title: 'Mode CADENCE • Crank Arm Sisi Dalam',
                  bullets: [
                    'Pasang sensor di sisi dalam lengan pedal kiri (sisi tanpa rantai).',
                    'Putar pedal 1 kali penuh untuk memastikan sensor tidak menyenggol rangka (chainstay).',
                    'Di mode ini, kecepatan dan jarak otomatis diambil dari GPS.',
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lightbulb_outline_rounded,
                        color: AppTheme.warningAmber,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Tips ganti mode: lepas lalu pasang kembali baterai CR2032 sampai warna LED berubah (umumnya hijau = Speed, merah = Cadence, cek manual merek sensor Anda).',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GuideStepCard extends StatelessWidget {
  const _GuideStepCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.bullets,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final List<String> bullets;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 18),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final text in bullets)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• ',
                    style: TextStyle(
                      fontSize: 12,
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      text,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PermissionStatusCard extends StatelessWidget {
  const _PermissionStatusCard({
    required this.status,
    required this.isRequesting,
    required this.hasChecked,
    required this.onRequest,
    required this.onOpenSettings,
    required this.onRefresh,
  });

  final AppPermissionStatus status;
  final bool isRequesting;
  final bool hasChecked;
  final VoidCallback onRequest;
  final VoidCallback onOpenSettings;
  final VoidCallback onRefresh;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Widget build(BuildContext context) {
    if (!_isAndroid) {
      return Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppTheme.border),
        ),
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: AppTheme.cadenceCyan,
                size: 20,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status Izin Android',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Mode preview Web aktif. Izin BLE, GPS, dan Foreground Service akan diminta otomatis di perangkat Android.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final allGranted = hasChecked && status.allGranted;
    final accent = allGranted ? AppTheme.cadenceCyan : AppTheme.primaryOrange;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: accent.withValues(alpha: allGranted ? 0.35 : 0.65),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  allGranted
                      ? Icons.verified_user_rounded
                      : Icons.security_rounded,
                  color: accent,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    allGranted
                        ? 'Semua Izin Pelacakan Aktif'
                        : 'Izin Android Diperlukan',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Periksa ulang izin',
                  onPressed: isRequesting ? null : onRefresh,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  color: AppTheme.textSecondary,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _PermissionPill(
                  label: 'Scan BLE',
                  granted: hasChecked && status.bluetoothScanGranted,
                ),
                _PermissionPill(
                  label: 'Koneksi BLE',
                  granted: hasChecked && status.bluetoothConnectGranted,
                ),
                _PermissionPill(
                  label: 'Lokasi GPS',
                  granted: hasChecked && status.locationGranted,
                ),
                _PermissionPill(
                  label: 'Notifikasi Service',
                  granted: hasChecked && status.notificationGranted,
                ),
              ],
            ),
            if (!allGranted) ...[
              const SizedBox(height: 12),
              Text(
                status.permanentlyDenied
                    ? 'Beberapa izin ditolak permanen. Buka Pengaturan aplikasi untuk mengaktifkannya secara manual.'
                    : 'Aktifkan izin di atas agar scan sensor BLE, pelacakan rute GPS, dan tracking latar belakang berjalan lancar.',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: isRequesting
                        ? null
                        : (status.permanentlyDenied
                              ? onOpenSettings
                              : onRequest),
                    icon: isRequesting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            status.permanentlyDenied
                                ? Icons.settings_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 16,
                          ),
                    label: Text(
                      status.permanentlyDenied ? 'Buka Pengaturan' : 'Izinkan',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  if (!status.permanentlyDenied) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: isRequesting ? null : onOpenSettings,
                      child: const Text('Pengaturan'),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PermissionPill extends StatelessWidget {
  const _PermissionPill({required this.label, required this.granted});

  final String label;
  final bool granted;

  @override
  Widget build(BuildContext context) {
    final color = granted ? AppTheme.cadenceCyan : AppTheme.primaryOrange;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            granted ? Icons.check_rounded : Icons.close_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _SmartwatchSection extends StatefulWidget {
  const _SmartwatchSection({
    required this.viewModel,
    required this.onScan,
  });

  final RideViewModel viewModel;
  final VoidCallback onScan;

  @override
  State<_SmartwatchSection> createState() => _SmartwatchSectionState();
}

class _SmartwatchSectionState extends State<_SmartwatchSection> {
  bool _showGattDetails = false;

  Future<void> _copyGattLog(String log) async {
    await Clipboard.setData(ClipboardData(text: log));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Log GATT disalin ke clipboard.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final state = vm.smartwatchState;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: state.isConnected
              ? Colors.pinkAccent.withValues(alpha: 0.55)
              : AppTheme.border,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.pinkAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.watch_rounded,
                    color: Colors.pinkAccent,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Smartwatch',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        state.isConnected
                            ? (state.watchInfoText ??
                                  state.connectedDeviceName ??
                                  'Haylou Solar Neo')
                            : 'Haylou Solar Neo LS21 • Detak Jantung',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (state.isConnected)
                  OutlinedButton(
                    onPressed: () =>
                        vm.toggleWatchConnection(state.connectedDeviceId!),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.pinkAccent),
                      foregroundColor: Colors.pinkAccent,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: const Text('Putus'),
                  )
                else
                  FilledButton.tonalIcon(
                    onPressed: vm.isScanningWatches ? null : widget.onScan,
                    icon: vm.isScanningWatches
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(
                            Icons.bluetooth_searching_rounded,
                            size: 16,
                          ),
                    label: Text(vm.isScanningWatches ? 'Mencari...' : 'Scan'),
                  ),
              ],
            ),

            // Connected Dashboard
            if (state.isConnected) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _WatchMetricTile(
                      icon: Icons.favorite_rounded,
                      iconColor: Colors.pinkAccent,
                      label: 'Detak Jantung',
                      value: state.heartRateBpm > 0
                          ? '${state.heartRateBpm}'
                          : '--',
                      unit: state.heartRateBpm > 0
                          ? 'BPM'
                          : (state.isTestingHeartRate
                                ? 'Memeriksa...'
                                : 'Siap diuji'),
                      highlight: state.isTestingHeartRate,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _WatchMetricTile(
                      icon: state.isCharging
                          ? Icons.battery_charging_full_rounded
                          : Icons.battery_std_rounded,
                      iconColor: AppTheme.cadenceCyan,
                      label: 'Baterai Jam',
                      value: state.batteryPercent != null
                          ? '${state.batteryPercent}'
                          : '--',
                      unit: state.batteryPercent != null ? '%' : 'Belum dibaca',
                    ),
                  ),
                ],
              ),
              if (state.spo2Percent != null || state.steps != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (state.spo2Percent != null)
                      Expanded(
                        child: _WatchMetricTile(
                          icon: Icons.water_drop_rounded,
                          iconColor: AppTheme.successGreen,
                          label: 'SpO2',
                          value: '${state.spo2Percent}',
                          unit: '%',
                        ),
                      ),
                    if (state.spo2Percent != null && state.steps != null)
                      const SizedBox(width: 10),
                    if (state.steps != null)
                      Expanded(
                        child: _WatchMetricTile(
                          icon: Icons.directions_walk_rounded,
                          iconColor: AppTheme.warningAmber,
                          label: 'Langkah',
                          value: '${state.steps}',
                          unit: 'langkah',
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      onPressed: state.isTestingHeartRate
                          ? null
                          : () => vm.testHeartRate(),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.pinkAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: state.isTestingHeartRate
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.favorite_rounded, size: 18),
                      label: Text(
                        state.isTestingHeartRate
                            ? 'Mengambil HR...'
                            : 'Ambil HR Terbaru',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (state.isEastApexProtocol) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed: () => vm.queryEastApexInfo(),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppTheme.cadenceCyan),
                          foregroundColor: AppTheme.cadenceCyan,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.sync_rounded, size: 16),
                        label: const Text(
                          'Cek Info',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (state.isEastApexProtocol) ...[
                const SizedBox(height: 8),
                const Text(
                  'Saat gowes direkam, GowesSpeed otomatis menyinkronkan BPM, SpO2, dan baterai tiap 15 detik. Untuk pengukuran instan, mulai HR langsung dari layar jam.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
              if (state.statusMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: state.isTestingHeartRate
                          ? Colors.pinkAccent.withValues(alpha: 0.45)
                          : AppTheme.border,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        state.isTestingHeartRate
                            ? Icons.monitor_heart_rounded
                            : (state.heartRateBpm > 0
                                  ? Icons.check_circle_rounded
                                  : Icons.info_outline_rounded),
                        size: 16,
                        color: state.isTestingHeartRate ||
                                state.heartRateBpm > 0
                            ? Colors.pinkAccent
                            : AppTheme.warningAmber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.statusMessage!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (state.services.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _showGattDetails = !_showGattDetails;
                        });
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: Icon(
                        _showGattDetails
                            ? Icons.expand_less_rounded
                            : Icons.tune_rounded,
                        size: 16,
                      ),
                      label: Text(
                        _showGattDetails
                            ? 'Sembunyikan Detail Teknis'
                            : 'Detail Teknis (${state.services.length} service)',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _copyGattLog(state.formatGattLog()),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.cadenceCyan,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text(
                        'Salin Log',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                if (_showGattDetails) ...[
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final service in state.services) ...[
                          Text(
                            '${service.uuid}${service.label != null ? ' • ${service.label}' : ''}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.cadenceCyan,
                              fontFamily: 'monospace',
                            ),
                          ),
                          for (final ch in service.characteristics)
                            Padding(
                              padding: const EdgeInsets.only(left: 10, top: 2),
                              child: Text(
                                '↳ ${ch.uuid} [${ch.propertiesLabel}]',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppTheme.textSecondary,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          const SizedBox(height: 6),
                        ],
                        if (state.protocolLogs.isNotEmpty) ...[
                          const Divider(color: AppTheme.border, height: 16),
                          const Text(
                            'LOG PAKET EASTAPEX (8801 / 8802 / 8803)',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.pinkAccent,
                              fontFamily: 'monospace',
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (final line in state.protocolLogs)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                line,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppTheme.textPrimary,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ] else ...[
              // Disconnected / Scanning view
              const SizedBox(height: 12),
              if (state.isEastApexProtocol) ...[
                const SizedBox(height: 8),
                const Text(
                  'Saat gowes direkam, GowesSpeed otomatis menyinkronkan BPM, SpO2, dan baterai tiap 15 detik. Untuk pengukuran instan, mulai HR langsung dari layar jam.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
              if (state.statusMessage != null) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    state.statusMessage!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ],
              if (vm.watchDevices.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: const Text(
                    'Dekatkan Haylou Solar Neo LS21 ke smartphone lalu tekan Scan untuk menghubungkan.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                )
              else
                for (final watch in vm.watchDevices) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.watch_outlined,
                          color: AppTheme.textSecondary,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                watch.name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${watch.typeLabel} • ${watch.rssi} dBm',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: state.isConnecting
                              ? null
                              : () => vm.toggleWatchConnection(watch.id),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('Hubungkan'),
                        ),
                      ],
                    ),
                  ),
                ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    label: const Text(
                      'Tampilkan semua BLE',
                      style: TextStyle(fontSize: 12),
                    ),
                    selected: vm.showAllBleDevices,
                    onSelected: vm.setShowAllBleDevices,
                    selectedColor: Colors.pinkAccent.withValues(alpha: 0.2),
                    side: BorderSide(
                      color: vm.showAllBleDevices
                          ? Colors.pinkAccent
                          : AppTheme.border,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  const Text(
                    'jika jam tidak muncul',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WatchMetricTile extends StatelessWidget {
  const _WatchMetricTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.unit,
    this.highlight = false,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String unit;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: highlight
            ? iconColor.withValues(alpha: 0.12)
            : AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlight
              ? iconColor.withValues(alpha: 0.55)
              : AppTheme.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  unit,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

