import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/services/local_music_service.dart';
import '../../../../data/services/ride_foreground_service.dart';
import '../../group_ride/view_models/group_ride_view_model.dart';
import '../../group_ride/views/group_ride_view.dart';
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

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  final RideForegroundService _foregroundService = RideForegroundService();
  late final RideViewModel _viewModel = RideViewModel(
    foregroundService: _foregroundService,
  );
  late final MusicViewModel _musicViewModel = MusicViewModel(
    foregroundService: _foregroundService,
  );
  late final GroupRideViewModel _groupRideViewModel = GroupRideViewModel(
    foregroundService: _foregroundService,
  );
  Timer? _groupLocationTimer;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _groupRideViewModel.addListener(_syncAudioDucking);
    _groupRideViewModel.onMusicSyncReceived = (command, _) {
      // Hindari memutar musik lokal bersamaan dengan siaran LiveKit Track.
      if (_groupRideViewModel.state.isBroadcastingMusic ||
          _groupRideViewModel.state.remoteMusicBroadcaster != null) {
        return;
      }
      unawaited(
        _musicViewModel.applyRemoteSync(
          trackId: command.trackId,
          isPlaying: command.isPlaying,
          positionMs: command.positionMs,
          sentAtMs: command.sentAtMs,
          streamUrl: command.streamUrl,
        ),
      );
    };
    _groupRideViewModel.onSharedMusicUploaded = (title, streamUrl) {
      unawaited(
        _musicViewModel.playSharedStream(
          title: title,
          streamUrl: streamUrl,
        ),
      );
    };
    _groupRideViewModel.onSharedMusicCleared = () {
      unawaited(_musicViewModel.stopSharedStream());
    };
    _groupRideViewModel.onQueryLocalPlaybackState = (title) {
      final current = _musicViewModel.currentTrack;
      if (current == null || current.title != title) return null;
      return (
        isPlaying: _musicViewModel.isPlaying,
        position: _musicViewModel.position,
      );
    };
    _musicViewModel.onLocalPlaybackChanged = (
      trackId,
      isPlaying,
      position, {
      String? streamUrl,
    }) {
      if (streamUrl != null && streamUrl.isNotEmpty) {
        unawaited(
          _groupRideViewModel.broadcastMusicSync(
            trackId: trackId,
            isPlaying: isPlaying,
            position: position,
            streamUrl: streamUrl,
          ),
        );
        return;
      }

      final current = _musicViewModel.currentTrack;
      if (current != null && !current.path.startsWith('http')) {
        unawaited(
          _groupRideViewModel.autoShareLocalTrack(
            track: current,
            isPlaying: isPlaying,
            position: position,
            musicService: const LocalMusicService(),
          ),
        );
        return;
      }

      unawaited(
        _groupRideViewModel.broadcastMusicSync(
          trackId: trackId,
          isPlaying: isPlaying,
          position: position,
        ),
      );
    };
    _groupLocationTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _broadcastGroupLocationIfNeeded(),
    );
  }

  void _syncAudioDucking() {
    final groupState = _groupRideViewModel.state;
    // Jangan kecilkan volume player lokal milik penyiar musik karena suara
    // yang di-capture ke semua pendengar akan ikut mengecil.
    final shouldDuck =
        groupState.isConnected &&
        groupState.isDuckingAudio &&
        !groupState.isBroadcastingMusic;
    unawaited(_musicViewModel.setDucked(shouldDuck));
  }

  void _broadcastGroupLocationIfNeeded() {
    if (!_groupRideViewModel.state.isConnected) return;
    final t = _viewModel.telemetry;
    final pos = t.currentPosition;
    if (pos == null) return;

    unawaited(
      _groupRideViewModel.broadcastLocation(
        position: pos,
        speedKmh: t.speedKmh,
        cadenceRpm: t.cadenceRpm,
        headingDeg: t.headingDeg,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(_foregroundService.setAppInBackground(true));
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_foregroundService.setAppInBackground(false));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _groupLocationTimer?.cancel();
    _groupRideViewModel.removeListener(_syncAudioDucking);
    _groupRideViewModel.onMusicSyncReceived = null;
    _musicViewModel.onLocalPlaybackChanged = null;
    _viewModel.dispose();
    _musicViewModel.dispose();
    _groupRideViewModel.dispose();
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
        groupRideViewModel: _groupRideViewModel,
        onOpenSensors: () => _openTab(1),
        onOpenMusic: () => _openTab(2),
        onOpenGroup: () => _openTab(3),
      ),
      SensorsView(viewModel: _viewModel),
      MusicView(viewModel: _musicViewModel),
      GroupRideView(viewModel: _groupRideViewModel),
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
        icon: Icon(Icons.groups_outlined),
        selectedIcon: Icon(Icons.groups),
        label: 'Grup',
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
                    leading: Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 20),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset(
                          'assets/images/app_logo.png',
                          width: 36,
                          height: 36,
                          fit: BoxFit.cover,
                        ),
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
                        icon: Icon(Icons.groups_outlined),
                        selectedIcon: Icon(Icons.groups),
                        label: Text('Grup'),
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
