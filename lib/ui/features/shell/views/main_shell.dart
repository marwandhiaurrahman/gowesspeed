import 'package:material_ui/material_ui.dart';

import '../../../../data/services/ride_foreground_service.dart';
import '../../history/views/history_view.dart';
import '../../music/view_models/music_view_model.dart';
import '../../music/views/music_view.dart';
import '../../ride/view_models/ride_view_model.dart';
import '../../ride/views/ride_view.dart';
import '../../sensors/views/sensors_view.dart';

const double _kWideScreenBreakpoint = 600.0;

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final RideForegroundService _foregroundService = RideForegroundService();
  late final RideViewModel _viewModel = RideViewModel(
    foregroundService: _foregroundService,
  );
  late final MusicViewModel _musicViewModel = MusicViewModel(
    foregroundService: _foregroundService,
  );
  int _selectedIndex = 0;

  @override
  void dispose() {
    _viewModel.dispose();
    _musicViewModel.dispose();
    super.dispose();
  }

  void _openTab(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      RideView(
        viewModel: _viewModel,
        musicViewModel: _musicViewModel,
        onOpenSensors: () => _openTab(1),
        onOpenMusic: () => _openTab(2),
      ),
      SensorsView(viewModel: _viewModel),
      MusicView(viewModel: _musicViewModel),
      HistoryView(viewModel: _viewModel),
    ];

    const destinations = [
      NavigationDestination(
        icon: Icon(Icons.speed_outlined),
        selectedIcon: Icon(Icons.speed),
        label: 'Rekam',
      ),
      NavigationDestination(
        icon: Icon(Icons.bluetooth_outlined),
        selectedIcon: Icon(Icons.bluetooth_connected),
        label: 'Sensor',
      ),
      NavigationDestination(
        icon: Icon(Icons.library_music_outlined),
        selectedIcon: Icon(Icons.library_music),
        label: 'Musik',
      ),
      NavigationDestination(
        icon: Icon(Icons.history_outlined),
        selectedIcon: Icon(Icons.history),
        label: 'Riwayat',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > _kWideScreenBreakpoint;

        if (isWide) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: _openTab,
                    labelType: NavigationRailLabelType.all,
                    leading: const Padding(
                      padding: EdgeInsets.only(top: 12, bottom: 20),
                      child: Icon(
                        Icons.pedal_bike_rounded,
                        size: 32,
                      ),
                    ),
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.speed_outlined),
                        selectedIcon: Icon(Icons.speed),
                        label: Text('Rekam'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.bluetooth_outlined),
                        selectedIcon: Icon(Icons.bluetooth_connected),
                        label: Text('Sensor'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.library_music_outlined),
                        selectedIcon: Icon(Icons.library_music),
                        label: Text('Musik'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.history_outlined),
                        selectedIcon: Icon(Icons.history),
                        label: Text('Riwayat'),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: IndexedStack(index: _selectedIndex, children: pages)),
                ],
              ),
            ),
          );
        }

        return Scaffold(
          body: SafeArea(
            child: IndexedStack(index: _selectedIndex, children: pages),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: _openTab,
            destinations: destinations,
          ),
        );
      },
    );
  }
}
