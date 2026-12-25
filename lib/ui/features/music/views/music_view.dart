import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/music_models.dart';
import '../../../core/theme/app_theme.dart';
import '../view_models/music_view_model.dart';

class MusicView extends StatelessWidget {
  const MusicView({
    super.key,
    required this.viewModel,
  });

  final MusicViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Musik Gowes',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: [
              if (viewModel.selectedFolderPath != null)
                IconButton(
                  tooltip: 'Muat ulang folder',
                  onPressed:
                      viewModel.isScanning ? null : viewModel.rescanCurrentFolder,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              IconButton(
                tooltip: 'Pilih folder lagu',
                onPressed:
                    viewModel.isScanning ? null : viewModel.pickAndLoadFolder,
                icon: const Icon(Icons.folder_open_rounded),
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  _FolderCard(viewModel: viewModel),
                  if (viewModel.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    _ErrorBanner(
                      message: viewModel.errorMessage!,
                      showRepickButton: viewModel.permissionDenied,
                      onRepick: viewModel.pickAndLoadFolder,
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (!viewModel.isSupportedPlatform)
                    const _EmptyStateCard(
                      icon: Icons.smartphone_rounded,
                      title: 'Gunakan di Smartphone Android',
                      subtitle:
                          'Pemindaian folder lagu lokal tidak tersedia pada Web preview. Jalankan GowesSpeed di HP Android untuk memilih folder musik.',
                    )
                  else if (viewModel.isScanning)
                    const _ScanningCard()
                  else if (viewModel.selectedFolderPath == null)
                    _EmptyStateCard(
                      icon: Icons.library_music_rounded,
                      title: 'Belum Ada Folder Lagu Dipilih',
                      subtitle:
                          'Pilih 1 folder berisi lagu (MP3, M4A, WAV, FLAC, dll.) di penyimpanan smartphone untuk langsung diputar saat gowes.',
                      actionLabel: 'Pilih Folder Lagu',
                      onAction: viewModel.pickAndLoadFolder,
                    )
                  else if (!viewModel.hasTracks)
                    _EmptyStateCard(
                      icon: Icons.music_off_rounded,
                      title: 'Folder Tidak Berisi File Audio',
                      subtitle:
                          'Pastikan ada file .mp3, .m4a, .aac, .wav, .ogg, atau .flac langsung di dalam folder "${viewModel.folderName}".',
                      actionLabel: 'Pilih Folder Lain',
                      onAction: viewModel.pickAndLoadFolder,
                    )
                  else ...[
                    _NowPlayingCard(viewModel: viewModel),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        const Text(
                          'Daftar Lagu',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.border),
                          ),
                          child: Text(
                            '${viewModel.tracks.length} lagu',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (int i = 0; i < viewModel.tracks.length; i++) ...[
                      _TrackTile(
                        track: viewModel.tracks[i],
                        index: i,
                        isActive: viewModel.currentIndex == i,
                        isPlaying:
                            viewModel.currentIndex == i && viewModel.isPlaying,
                        onTap: () => viewModel.playTrackAt(i),
                      ),
                      if (i != viewModel.tracks.length - 1)
                        const SizedBox(height: 8),
                    ],
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FolderCard extends StatelessWidget {
  const _FolderCard({required this.viewModel});

  final MusicViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final folderPath = viewModel.selectedFolderPath;
    final folderName = viewModel.folderName;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.primaryOrange.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.folder_rounded,
                color: AppTheme.primaryOrange,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    folderName ?? 'Pilih 1 Folder Lagu',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    viewModel.folderSubtitle ?? 'Format: MP3, M4A, AAC, WAV, OGG, FLAC',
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
            FilledButton.tonal(
              onPressed:
                  viewModel.isScanning ? null : viewModel.pickAndLoadFolder,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(folderPath == null ? 'Pilih' : 'Ganti'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NowPlayingCard extends StatelessWidget {
  const _NowPlayingCard({required this.viewModel});

  final MusicViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final track = viewModel.currentTrack;
    final totalMs = viewModel.duration.inMilliseconds;
    final posMs = viewModel.position.inMilliseconds.clamp(
      0,
      totalMs > 0 ? totalMs : 0,
    );

    final repeatIcon = switch (viewModel.repeatMode) {
      MusicRepeatMode.off => Icons.repeat_rounded,
      MusicRepeatMode.all => Icons.repeat_rounded,
      MusicRepeatMode.one => Icons.repeat_one_rounded,
    };
    final repeatActive = viewModel.repeatMode != MusicRepeatMode.off;

    return Card(
      color: AppTheme.surfaceElevated,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppTheme.primaryOrange.withValues(alpha: 0.9),
                        AppTheme.cadenceCyan.withValues(alpha: 0.7),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    viewModel.isPlaying
                        ? Icons.graphic_eq_rounded
                        : Icons.music_note_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track?.title ?? 'Pilih lagu',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        track == null
                            ? 'Siap diputar'
                            : '${track.extension} • ${track.formattedSize}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                activeTrackColor: AppTheme.primaryOrange,
                inactiveTrackColor: AppTheme.border,
                thumbColor: AppTheme.primaryOrange,
              ),
              child: Slider(
                value: totalMs > 0 ? posMs / totalMs : 0,
                onChanged: totalMs > 0
                    ? (value) {
                        final targetMs = (value * totalMs).round();
                        viewModel.seek(Duration(milliseconds: targetMs));
                      }
                    : null,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatDuration(viewModel.position),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    _formatDuration(viewModel.duration),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: 'Acak lagu',
                  onPressed: viewModel.toggleShuffle,
                  icon: Icon(
                    Icons.shuffle_rounded,
                    color: viewModel.isShuffleEnabled
                        ? AppTheme.cadenceCyan
                        : AppTheme.textSecondary,
                  ),
                ),
                IconButton(
                  tooltip: 'Lagu sebelumnya',
                  onPressed: viewModel.playPrevious,
                  iconSize: 32,
                  icon: const Icon(
                    Icons.skip_previous_rounded,
                    color: AppTheme.textPrimary,
                  ),
                ),
                InkWell(
                  onTap: viewModel.togglePlayPause,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 62,
                    height: 62,
                    decoration: const BoxDecoration(
                      color: AppTheme.primaryOrange,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: viewModel.isLoadingTrack
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              viewModel.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 36,
                            ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Lagu berikutnya',
                  onPressed: viewModel.playNext,
                  iconSize: 32,
                  icon: const Icon(
                    Icons.skip_next_rounded,
                    color: AppTheme.textPrimary,
                  ),
                ),
                IconButton(
                  tooltip: 'Mode ulang',
                  onPressed: viewModel.cycleRepeatMode,
                  icon: Icon(
                    repeatIcon,
                    color: repeatActive
                        ? AppTheme.cadenceCyan
                        : AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({
    required this.track,
    required this.index,
    required this.isActive,
    required this.isPlaying,
    required this.onTap,
  });

  final AudioTrack track;
  final int index;
  final bool isActive;
  final bool isPlaying;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isActive
          ? AppTheme.primaryOrange.withValues(alpha: 0.14)
          : AppTheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isActive ? AppTheme.primaryOrange : AppTheme.border,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: isActive
                    ? Icon(
                        isPlaying
                            ? Icons.equalizer_rounded
                            : Icons.play_arrow_rounded,
                        color: AppTheme.primaryOrange,
                        size: 22,
                      )
                    : Text(
                        '${index + 1}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            isActive ? FontWeight.w800 : FontWeight.w600,
                        color: isActive
                            ? AppTheme.primaryOrange
                            : AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${track.extension} • ${track.formattedSize}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isPlaying ? Icons.pause_circle_rounded : Icons.play_circle_outline_rounded,
                color: isActive ? AppTheme.primaryOrange : AppTheme.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.message,
    required this.showRepickButton,
    required this.onRepick,
  });

  final String message;
  final bool showRepickButton;
  final VoidCallback onRepick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.warningAmber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.warningAmber.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: AppTheme.warningAmber,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (showRepickButton) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onRepick,
              icon: const Icon(Icons.folder_open_rounded, size: 18),
              label: const Text('Pilih Ulang Folder'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ScanningCard extends StatelessWidget {
  const _ScanningCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Column(
          children: [
            CircularProgressIndicator(color: AppTheme.primaryOrange),
            SizedBox(height: 14),
            Text(
              'Memindai lagu di dalam folder...',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Icon(icon, size: 48, color: AppTheme.primaryOrange),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.folder_open_rounded),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds;
  final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
