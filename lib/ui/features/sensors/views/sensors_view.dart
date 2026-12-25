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
                const SizedBox(height: 16),
                _SmartwatchSection(
                  viewModel: viewModel,
                  onScan: _handleWatchScanPressed,
                ),
                const SizedBox(height: 16),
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
