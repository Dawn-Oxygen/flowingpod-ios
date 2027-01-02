import 'dart:async';

import 'package:flowingpod/core/models/listen_together.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/features/login/netease_login_page.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/state/listen_together_controller.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 一起听：创建 / 加入房间、查看成员、分享邀请、同步歌单与播放状态。
///
/// 官方客户端通过网易云信聊天室实时推送指令，本页采用官方 HTTP 接口的
/// 轮询（每 5 秒拉取播放列表与最新指令 + 发送心跳）实现同步。
class ListenTogetherPage extends ConsumerStatefulWidget {
  const ListenTogetherPage({super.key});

  @override
  ConsumerState<ListenTogetherPage> createState() => _ListenTogetherPageState();
}

class _ListenTogetherPageState extends ConsumerState<ListenTogetherPage> {
  final TextEditingController _joinController = TextEditingController();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(listenTogetherProvider.notifier).loadStatus(),
    );
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      final controller = ref.read(listenTogetherProvider.notifier);
      if (ref.read(listenTogetherProvider).inRoom) {
        controller.syncPlayback();
        controller.sendHeartbeat();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _joinController.dispose();
    super.dispose();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _create() async {
    final ok = await ref.read(listenTogetherProvider.notifier).createRoom();
    if (ok) _toast('已创建一起听房间');
  }

  Future<void> _join() async {
    final ok = await ref
        .read(listenTogetherProvider.notifier)
        .join(_joinController.text);
    if (ok) {
      _joinController.clear();
      _toast('已加入一起听房间');
    }
  }

  Future<void> _leave() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('结束一起听'),
        content: const Text('确定要结束 / 退出当前一起听房间吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('结束'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(listenTogetherProvider.notifier).leave();
    if (mounted && !ref.read(listenTogetherProvider).inRoom) {
      _toast('已结束一起听');
    }
  }

  Future<void> _shareInvitation(ListenTogetherRoom room, int myUserId) async {
    final invitation = ListenTogetherInvitation(
      roomId: room.roomId,
      inviterId: room.creatorId.isNotEmpty ? room.creatorId : '$myUserId',
    );
    unawaited(
      Clipboard.setData(
        ClipboardData(text: invitation.shareUrl),
      ).catchError((_) {}),
    );
    if (!mounted) return;
    _toast('已复制邀请链接，发给好友即可加入');
  }

  Future<void> _syncQueue() async {
    final ok = await ref
        .read(listenTogetherProvider.notifier)
        .reportCurrentQueue();
    if (ok) _toast('已同步当前队列到房间');
  }

  Future<void> _syncState() async {
    final ok = await ref
        .read(listenTogetherProvider.notifier)
        .reportCurrentState();
    if (ok) _toast('已同步播放状态');
  }

  Future<void> _playTrack(List<MediaTrack> tracks, int index) async {
    await ref
        .read(playerStateProvider.notifier)
        .playTracks(tracks, startIndex: index);
    if (!mounted) return;
    await openPlayerIfEnabled(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = ref.watch(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
    );
    final state = ref.watch(listenTogetherProvider);
    return PlayerScaffold(
      title: const Text('一起听'),
      actions: [
        if (loggedIn && state.inRoom)
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () =>
                ref.read(listenTogetherProvider.notifier).loadStatus(),
          ),
      ],
      body: !loggedIn
          ? _LoggedOutPrompt()
          : state.loading && !state.inRoom
          ? const Center(child: CircularProgressIndicator())
          : state.inRoom
          ? _buildRoom(context, state)
          : _buildLobby(context, state),
    );
  }

  Widget _buildLobby(BuildContext context, ListenTogetherState state) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(Icons.groups_rounded, size: 44, color: scheme.primary),
                const SizedBox(height: 12),
                Text('和好友一起听歌', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  '创建房间后把邀请链接发给好友；房间内每 5 秒轮询同步歌单与播放状态。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: state.busy ? null : _create,
                    icon: state.busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_rounded),
                    label: const Text('创建一起听房间'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (state.error != null) ...[
          const SizedBox(height: 12),
          _ErrorBanner(message: state.error!),
        ],
        const SizedBox(height: 20),
        Text('或加入好友的房间', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        TextField(
          controller: _joinController,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _join(),
          decoration: const InputDecoration(
            hintText: '粘贴邀请链接或 roomId:inviterId',
            prefixIcon: Icon(Icons.link_rounded),
            isDense: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: state.busy ? null : _join,
            child: const Text('加入'),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '提示：官方客户端通过网易云信实时推送播放指令，本项目采用官方 HTTP 接口轮询与手动同步。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildRoom(BuildContext context, ListenTogetherState state) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final room = state.room!;
    final myUserId = ref.watch(
      neteaseAuthProvider.select((auth) => auth.user?.userId ?? 0),
    );
    final users = room.users;
    final playlist = state.roomPlaylist;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.groups_rounded, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '房间号 ${room.roomId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (users.isEmpty)
                  Text(
                    '等待好友加入…',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final user in users)
                        _MemberChip(
                          user: user,
                          isCreator: room.isCreator(user.userId),
                        ),
                    ],
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _shareInvitation(room, myUserId),
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('分享邀请'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (state.error != null) ...[
          const SizedBox(height: 12),
          _ErrorBanner(message: state.error!),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: state.busy ? null : _syncQueue,
              icon: const Icon(Icons.queue_music_rounded),
              label: const Text('同步当前队列'),
            ),
            OutlinedButton.icon(
              onPressed: state.busy ? null : _syncState,
              icon: const Icon(Icons.sync_rounded),
              label: const Text('同步播放状态'),
            ),
          ],
        ),
        if (state.lastCommandType.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '最近同步指令：${state.lastCommandType}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                '房间歌单（${playlist.length}）',
                style: theme.textTheme.titleSmall,
              ),
            ),
            TextButton.icon(
              onPressed: _leave,
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              icon: const Icon(Icons.exit_to_app_rounded, size: 18),
              label: const Text('结束一起听'),
            ),
          ],
        ),
        if (playlist.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                '房间还没有歌单，点击「同步当前队列」分享歌单',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (var index = 0; index < playlist.length; index++)
            TrackTile(
              track: playlist[index],
              onTap: () => _playTrack(playlist, index),
            ),
      ],
    );
  }
}

class _LoggedOutPrompt extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('登录网易云账号后使用一起听'),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const NeteaseLoginPage()),
          ),
          child: const Text('去登录'),
        ),
      ],
    ),
  );
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: scheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberChip extends StatelessWidget {
  const _MemberChip({required this.user, required this.isCreator});

  final ListenTogetherUser user;
  final bool isCreator;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CoverImage(url: user.avatarUrl, size: 28, radius: 14),
          const SizedBox(width: 6),
          Text(
            user.nickname,
            style: theme.textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (isCreator) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '房主',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
