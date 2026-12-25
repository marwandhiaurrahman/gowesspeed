import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/group_ride_models.dart';
import '../../../core/theme/app_theme.dart';
import '../view_models/group_ride_view_model.dart';

class GroupRideView extends StatefulWidget {
  const GroupRideView({super.key, required this.viewModel});

  final GroupRideViewModel viewModel;

  @override
  State<GroupRideView> createState() => _GroupRideViewState();
}

class _GroupRideViewState extends State<GroupRideView> {
  final TextEditingController _serverUrlController = TextEditingController(
    text:
        'https://rational-dory-neatly.ngrok-free.app/gowesspeed/server/livekit_token.php',
  );
  final TextEditingController _roomController = TextEditingController(
    text: 'gowes-minggu',
  );
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();
  bool _useTokenServer = true;
  bool _obscureToken = true;
  bool _isJoining = false;

  @override
  void dispose() {
    _serverUrlController.dispose();
    _roomController.dispose();
    _nameController.dispose();
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _handleJoin() async {
    FocusScope.of(context).unfocus();
    setState(() => _isJoining = true);
    try {
      if (_useTokenServer) {
        await widget.viewModel.joinWithTokenServer(
          serverUrl: _serverUrlController.text,
          roomName: _roomController.text,
          displayName: _nameController.text,
        );
      } else {
        await widget.viewModel.joinRoom(
          url: _urlController.text,
          token: _tokenController.text,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isJoining = false);
      }
    }
  }

  Future<void> _handleLeave() async {
    await widget.viewModel.leaveRoom();
  }

  Color _statusColor(GroupConnectionStatus status) => switch (status) {
    GroupConnectionStatus.connected => AppTheme.successGreen,
    GroupConnectionStatus.connecting ||
    GroupConnectionStatus.reconnecting => AppTheme.warningAmber,
    GroupConnectionStatus.error => const Color(0xFFEF4444),
    GroupConnectionStatus.disconnected => AppTheme.textSecondary,
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final state = widget.viewModel.state;
        final isConnected = state.isConnected;
        final statusColor = _statusColor(state.status);

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Gowes Bareng',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: _StatusChip(
                  label: state.status.label,
                  color: statusColor,
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    if (state.errorMessage != null) ...[
                      _ErrorBanner(message: state.errorMessage!),
                      const SizedBox(height: 14),
                    ],
                    if (!isConnected) ...[
                      _JoinRoomCard(
                        useTokenServer: _useTokenServer,
                        serverUrlController: _serverUrlController,
                        roomController: _roomController,
                        nameController: _nameController,
                        urlController: _urlController,
                        tokenController: _tokenController,
                        obscureToken: _obscureToken,
                        isJoining:
                            _isJoining ||
                            state.status == GroupConnectionStatus.connecting,
                        micMode: state.micMode,
                        onToggleJoinMode: (useServer) {
                          setState(() => _useTokenServer = useServer);
                        },
                        onToggleObscure: () {
                          setState(() => _obscureToken = !_obscureToken);
                        },
                        onMicModeChanged: widget.viewModel.setMicMode,
                        onJoin: _handleJoin,
                      ),
                      const SizedBox(height: 16),
                      const _LiveKitTipsCard(),
                    ] else ...[
                      _ActiveRoomCard(
                        roomName: state.roomName ?? 'Room Gowes',
                        participantCount: state.participants.length,
                        isDuckingAudio: state.isDuckingAudio,
                        onLeave: _handleLeave,
                      ),
                      const SizedBox(height: 16),
                      _VoiceControlCard(
                        micMode: state.micMode,
                        isMicEnabled: state.isMicEnabled,
                        onMicModeChanged: widget.viewModel.setMicMode,
                        onPttChanged: widget.viewModel.setPushToTalkPressed,
                      ),
                      const SizedBox(height: 16),
                      _MusicSyncCard(
                        enabled: widget.viewModel.isMusicSyncEnabled,
                        isBroadcasting: state.isBroadcastingMusic,
                        isUploading: state.isUploadingMusic,
                        sharedMusicTitle: state.sharedMusicTitle,
                        remoteBroadcaster: state.remoteMusicBroadcaster,
                        onChanged: widget.viewModel.setMusicSyncEnabled,
                        onToggleBroadcast:
                            widget.viewModel.toggleMusicBroadcast,
                        onShareMp3: widget.viewModel.pickAndShareMusicFile,
                        onClearSharedMusic: widget.viewModel.clearSharedMusic,
                      ),
                      const SizedBox(height: 16),
                      _ParticipantsCard(participants: state.participants),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFEF4444).withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: Color(0xFFEF4444),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFFCA5A5),
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _JoinRoomCard extends StatelessWidget {
  const _JoinRoomCard({
    required this.useTokenServer,
    required this.serverUrlController,
    required this.roomController,
    required this.nameController,
    required this.urlController,
    required this.tokenController,
    required this.obscureToken,
    required this.isJoining,
    required this.micMode,
    required this.onToggleJoinMode,
    required this.onToggleObscure,
    required this.onMicModeChanged,
    required this.onJoin,
  });

  final bool useTokenServer;
  final TextEditingController serverUrlController;
  final TextEditingController roomController;
  final TextEditingController nameController;
  final TextEditingController urlController;
  final TextEditingController tokenController;
  final bool obscureToken;
  final bool isJoining;
  final GroupMicMode micMode;
  final ValueChanged<bool> onToggleJoinMode;
  final VoidCallback onToggleObscure;
  final ValueChanged<GroupMicMode> onMicModeChanged;
  final VoidCallback onJoin;

  InputDecoration _inputDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: AppTheme.textSecondary),
      prefixIcon: Icon(prefixIcon),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppTheme.surfaceElevated,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.primaryOrange),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryOrange.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.groups_rounded,
                    color: AppTheme.primaryOrange,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gabung Room Voice & Peta',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Ngobrol & pantau lokasi teman via LiveKit',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: true,
                    label: Text('Otomatis (Server)'),
                    icon: Icon(Icons.bolt_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: false,
                    label: Text('Manual (Token)'),
                    icon: Icon(Icons.key_rounded, size: 18),
                  ),
                ],
                selected: {useTokenServer},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    onToggleJoinMode(selection.first);
                  }
                },
              ),
            ),
            const SizedBox(height: 18),
            if (useTokenServer) ...[
              const Text(
                'Nama Room',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: roomController,
                autocorrect: false,
                decoration: _inputDecoration(
                  hintText: 'gowes-minggu',
                  prefixIcon: Icons.tag_rounded,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Nama Panggilan',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                decoration: _inputDecoration(
                  hintText: 'Contoh: Andi',
                  prefixIcon: Icons.person_outline_rounded,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'URL Token Server (PHP)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: serverUrlController,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: _inputDecoration(
                  hintText: 'http://192.168.1.10/gowesspeed/server/livekit_token.php',
                  prefixIcon: Icons.dns_rounded,
                ),
              ),
            ] else ...[
              const Text(
                'WebSocket URL LiveKit',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: urlController,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: _inputDecoration(
                  hintText: 'wss://gowes-bareng-xxxx.livekit.cloud',
                  prefixIcon: Icons.link_rounded,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Access Token Room',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: tokenController,
                obscureText: obscureToken,
                maxLines: obscureToken ? 1 : 3,
                autocorrect: false,
                decoration: _inputDecoration(
                  hintText: 'Tempel JWT token dari LiveKit Cloud',
                  prefixIcon: Icons.key_rounded,
                  suffixIcon: IconButton(
                    tooltip: obscureToken ? 'Tampilkan token' : 'Sembunyikan',
                    onPressed: onToggleObscure,
                    icon: Icon(
                      obscureToken
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Mode Mikrofon Awal',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<GroupMicMode>(
                segments: const [
                  ButtonSegment(
                    value: GroupMicMode.muted,
                    label: Text('Mute'),
                    icon: Icon(Icons.mic_off_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: GroupMicMode.pushToTalk,
                    label: Text('PTT'),
                    icon: Icon(Icons.touch_app_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: GroupMicMode.openMic,
                    label: Text('Open'),
                    icon: Icon(Icons.mic_rounded, size: 18),
                  ),
                ],
                selected: {micMode},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    onMicModeChanged(selection.first);
                  }
                },
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: isJoining ? null : onJoin,
                icon: isJoining
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.login_rounded),
                label: Text(isJoining ? 'Menghubungkan...' : 'Gabung Room'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveKitTipsCard extends StatelessWidget {
  const _LiveKitTipsCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: AppTheme.cadenceCyan,
                  size: 18,
                ),
                SizedBox(width: 8),
                Text(
                  'Tips Uji Coba Cepat',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
            SizedBox(height: 10),
            Text(
              '• Jangan masukkan API Secret di aplikasi Android.\n'
              '• Buat token per peserta (nama room sama, identity berbeda) '
              'dari server token atau dashboard LiveKit Cloud.\n'
              '• Pakai mode PTT (Push-to-Talk) agar kualitas musik TWS '
              'tetap jernih dan suara angin tidak masuk terus.',
              style: TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveRoomCard extends StatelessWidget {
  const _ActiveRoomCard({
    required this.roomName,
    required this.participantCount,
    required this.isDuckingAudio,
    required this.onLeave,
  });

  final String roomName;
  final int participantCount;
  final bool isDuckingAudio;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppTheme.successGreen.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.record_voice_over_rounded,
                    color: AppTheme.successGreen,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        roomName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$participantCount peserta aktif',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: onLeave,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEF4444),
                    side: BorderSide(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.5),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Keluar'),
                ),
              ],
            ),
            if (isDuckingAudio) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.cadenceCyan.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.cadenceCyan.withValues(alpha: 0.35),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.volume_down_rounded,
                      color: AppTheme.cadenceCyan,
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Teman sedang bicara — mode ducking aktif',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.cadenceCyan,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _VoiceControlCard extends StatelessWidget {
  const _VoiceControlCard({
    required this.micMode,
    required this.isMicEnabled,
    required this.onMicModeChanged,
    required this.onPttChanged,
  });

  final GroupMicMode micMode;
  final bool isMicEnabled;
  final ValueChanged<GroupMicMode> onMicModeChanged;
  final ValueChanged<bool> onPttChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<GroupMicMode>(
                segments: const [
                  ButtonSegment(
                    value: GroupMicMode.muted,
                    label: Text('Mute'),
                    icon: Icon(Icons.mic_off_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: GroupMicMode.pushToTalk,
                    label: Text('PTT'),
                    icon: Icon(Icons.touch_app_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: GroupMicMode.openMic,
                    label: Text('Open'),
                    icon: Icon(Icons.mic_rounded, size: 18),
                  ),
                ],
                selected: {micMode},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    onMicModeChanged(selection.first);
                  }
                },
              ),
            ),
            const SizedBox(height: 24),
            if (micMode == GroupMicMode.pushToTalk) ...[
              GestureDetector(
                onTapDown: (_) => onPttChanged(true),
                onTapUp: (_) => onPttChanged(false),
                onTapCancel: () => onPttChanged(false),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 148,
                  height: 148,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isMicEnabled
                        ? AppTheme.primaryOrange
                        : AppTheme.surfaceElevated,
                    border: Border.all(
                      color: isMicEnabled
                          ? Colors.white
                          : AppTheme.primaryOrange.withValues(alpha: 0.65),
                      width: isMicEnabled ? 4 : 2.5,
                    ),
                    boxShadow: [
                      if (isMicEnabled)
                        BoxShadow(
                          color: AppTheme.primaryOrange.withValues(alpha: 0.55),
                          blurRadius: 28,
                          spreadRadius: 4,
                        ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isMicEnabled
                            ? Icons.mic_rounded
                            : Icons.mic_none_rounded,
                        size: 46,
                        color: Colors.white,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isMicEnabled ? 'BICARA...' : 'TAHAN BICARA',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Tahan tombol selama berbicara, lepas saat selesai.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
              ),
            ] else if (micMode == GroupMicMode.openMic) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.successGreen.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.successGreen.withValues(alpha: 0.4),
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.mic_rounded, color: AppTheme.successGreen),
                    SizedBox(width: 8),
                    Text(
                      'Mikrofon aktif terus (Open Mic)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.successGreen,
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.mic_off_rounded, color: AppTheme.textSecondary),
                    SizedBox(width: 8),
                    Text(
                      'Mikrofon dibisukan — kamu tetap bisa mendengar',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MusicSyncCard extends StatelessWidget {
  const _MusicSyncCard({
    required this.enabled,
    required this.isBroadcasting,
    required this.isUploading,
    required this.sharedMusicTitle,
    required this.remoteBroadcaster,
    required this.onChanged,
    required this.onToggleBroadcast,
    required this.onShareMp3,
    required this.onClearSharedMusic,
  });

  final bool enabled;
  final bool isBroadcasting;
  final bool isUploading;
  final String? sharedMusicTitle;
  final String? remoteBroadcaster;
  final ValueChanged<bool> onChanged;
  final VoidCallback onToggleBroadcast;
  final VoidCallback onShareMp3;
  final VoidCallback onClearSharedMusic;

  @override
  Widget build(BuildContext context) {
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (isAndroid
                            ? AppTheme.cadenceCyan
                            : AppTheme.primaryOrange)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isBroadcasting
                        ? Icons.podcasts_rounded
                        : isAndroid
                        ? Icons.sync_rounded
                        : Icons.music_note_rounded,
                    color: isBroadcasting
                        ? AppTheme.successGreen
                        : isAndroid
                        ? AppTheme.cadenceCyan
                        : AppTheme.primaryOrange,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAndroid
                            ? 'Musik Bersama (Sinkronisasi)'
                            : 'Siarkan Musik (LiveKit Track)',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isAndroid
                            ? 'Putar lagu dengan judul sama bersama grup. '
                                  'Play, pause, dan posisi akan disinkronkan otomatis.'
                            : 'Bagikan audio lagu yang sedang diputar di HP ini '
                                  'langsung ke room tanpa upload file.',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.textSecondary,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (remoteBroadcaster != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.successGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.successGreen.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.graphic_eq_rounded,
                      color: AppTheme.successGreen,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$remoteBroadcaster sedang menyiarkan musik ke room',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.successGreen,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (sharedMusicTitle != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.cadenceCyan.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.cadenceCyan.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.library_music_rounded,
                      color: AppTheme.cadenceCyan,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Lagu room: $sharedMusicTitle',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.cadenceCyan,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: onClearSharedMusic,
                      tooltip: 'Hapus lagu sementara dari room',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isUploading ? null : onShareMp3,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                ),
                icon: isUploading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.upload_file_rounded, size: 20),
                label: Text(
                  isUploading
                      ? 'Mengunggah ke Server Room...'
                      : 'Pilih & Bagikan MP3 ke Grup',
                ),
              ),
            ),
            if (!isAndroid) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onToggleBroadcast,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isBroadcasting
                        ? const Color(0xFFEF4444)
                        : AppTheme.textPrimary,
                  ),
                  icon: Icon(
                    isBroadcasting
                        ? Icons.stop_circle_outlined
                        : Icons.podcasts_rounded,
                    size: 18,
                  ),
                  label: Text(
                    isBroadcasting
                        ? 'Hentikan Siaran Tab Audio'
                        : 'Siarkan Audio Tab (Web)',
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppTheme.border),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  enabled ? Icons.sync_rounded : Icons.sync_disabled_rounded,
                  color: enabled ? AppTheme.cadenceCyan : AppTheme.textSecondary,
                  size: 18,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Sinkronisasi play/pause/seek (lagu berjudul sama)',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
                Switch(
                  value: enabled,
                  activeThumbColor: AppTheme.cadenceCyan,
                  onChanged: onChanged,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ParticipantsCard extends StatelessWidget {
  const _ParticipantsCard({required this.participants});

  final List<GroupParticipant> participants;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Anggota Grup (${participants.length})',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            if (participants.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Belum ada anggota lain yang masuk ke room ini.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                  ),
                ),
              )
            else
              for (var i = 0; i < participants.length; i++) ...[
                _ParticipantTile(participant: participants[i]),
                if (i + 1 < participants.length)
                  const Divider(height: 16, color: AppTheme.border),
              ],
          ],
        ),
      ),
    );
  }
}

class _ParticipantTile extends StatelessWidget {
  const _ParticipantTile({required this.participant});

  final GroupParticipant participant;

  @override
  Widget build(BuildContext context) {
    final initial = participant.displayName.trim().isNotEmpty
        ? participant.displayName.trim()[0].toUpperCase()
        : '?';
    final isSpeaking = participant.isSpeaking;
    final accentColor = participant.isLocal
        ? AppTheme.primaryOrange
        : AppTheme.cadenceCyan;

    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accentColor.withValues(alpha: 0.18),
            border: Border.all(
              color: isSpeaking ? AppTheme.successGreen : accentColor,
              width: isSpeaking ? 2.5 : 1.5,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: isSpeaking ? AppTheme.successGreen : accentColor,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      participant.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  if (participant.isLocal) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Anda',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryOrange,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Text(
                participant.lastLocation != null
                    ? '${participant.speedKmh.toStringAsFixed(1)} km/j · ${participant.cadenceRpm} RPM'
                    : (isSpeaking ? 'Sedang berbicara...' : 'Lokasi belum dikirim'),
                style: TextStyle(
                  fontSize: 12,
                  color: isSpeaking
                      ? AppTheme.successGreen
                      : AppTheme.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        Icon(
          participant.isMicEnabled ? Icons.mic_rounded : Icons.mic_off_rounded,
          color: participant.isMicEnabled
              ? (isSpeaking ? AppTheme.successGreen : AppTheme.textPrimary)
              : AppTheme.textSecondary,
          size: 20,
        ),
      ],
    );
  }
}
