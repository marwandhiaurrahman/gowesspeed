import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/ride_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../ride/view_models/ride_view_model.dart';

class SensorsView extends StatelessWidget {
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
  Widget build(BuildContext context) {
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
                          : viewModel.triggerScan,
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
                for (final sensor in viewModel.sensors) ...[
                  _SensorCard(
                    sensor: sensor,
                    onToggle: () => viewModel.toggleSensorConnection(sensor.id),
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
                            for (final preset in _wheelPresets)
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
