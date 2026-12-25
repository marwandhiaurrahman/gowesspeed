import 'package:flutter/foundation.dart';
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

  Future<void> _handleScanPressed() async {
    final result = await widget.viewModel.triggerScan();
    if (!mounted) return;

    if (result == ScanStartResult.bluetoothDisabled) {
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
            'Aktifkan Bluetooth pada smartphone Anda untuk memindai dan menghubungkan sensor sepeda.',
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
          await widget.viewModel.triggerScan();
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
                if (viewModel.sensors.isEmpty) ...[
                  _EmptySensorsCard(
                    isScanning: viewModel.isScanning,
                    onScan: _handleScanPressed,
                  ),
                  const SizedBox(height: 12),
                ] else
                  for (final sensor in viewModel.sensors) ...[
                    _SensorCard(
                      sensor: sensor,
                      onToggle: () =>
                          viewModel.toggleSensorConnection(sensor.id),
                    ),
                    const SizedBox(height: 12),
                  ],
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.tire_repair_rounded,
                              color: AppTheme.primaryOrange,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Ukuran Keliling Roda',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Digunakan untuk menghitung kecepatan akurat dari putaran magnet/sensor roda.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final preset in SensorsView._wheelPresets)
                              ChoiceChip(
                                label: Text('${preset.$1} • ${preset.$2} mm'),
                                selected:
                                    viewModel.wheelCircumferenceMm == preset.$2,
                                onSelected: (_) => viewModel
                                    .updateWheelCircumference(preset.$2),
                                selectedColor: AppTheme.primaryOrange
                                    .withValues(alpha: 0.25),
                                side: BorderSide(
                                  color:
                                      viewModel.wheelCircumferenceMm ==
                                          preset.$2
                                      ? AppTheme.primaryOrange
                                      : AppTheme.border,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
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

class _EmptySensorsCard extends StatelessWidget {
  const _EmptySensorsCard({required this.isScanning, required this.onScan});

  final bool isScanning;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.cadenceCyan.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isScanning
                    ? Icons.bluetooth_searching_rounded
                    : Icons.bluetooth_disabled_rounded,
                color: AppTheme.cadenceCyan,
                size: 28,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              isScanning
                  ? 'Mencari Sensor CSC (0x1816)...'
                  : 'Belum Ada Sensor Ditemukan',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Pastikan Bluetooth aktif dan sensor sepeda sudah bangun (putar roda atau pedal sebentar), lalu tekan Scan.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: isScanning ? null : onScan,
              icon: isScanning
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.bluetooth_searching_rounded, size: 18),
              label: Text(isScanning ? 'Memindai...' : 'Mulai Scan'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SensorCard extends StatelessWidget {
  const _SensorCard({required this.sensor, required this.onToggle});

  final SensorDevice sensor;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final accent = sensor.isConnected
        ? AppTheme.cadenceCyan
        : AppTheme.textSecondary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                sensor.isConnected
                    ? Icons.bluetooth_connected_rounded
                    : Icons.bluetooth_rounded,
                color: accent,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sensor.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sensor.typeLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.battery_std_rounded,
                        size: 14,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${sensor.batteryPercent}%',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Icon(
                        Icons.signal_cellular_alt_rounded,
                        size: 14,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${sensor.rssi} dBm',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            sensor.isConnected
                ? OutlinedButton(
                    onPressed: onToggle,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppTheme.cadenceCyan),
                      foregroundColor: AppTheme.cadenceCyan,
                    ),
                    child: const Text('Putus'),
                  )
                : FilledButton.tonal(
                    onPressed: onToggle,
                    child: const Text('Hubungkan'),
                  ),
          ],
        ),
      ),
    );
  }
}
