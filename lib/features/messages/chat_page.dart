import 'dart:async';

import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_message.dart';
import 'package:flowingpod/core/utils/emoji_text.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/core/utils/image_url.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/private_message_controller.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 一对一私信聊天页：文字气泡 + 歌曲卡片分享 + 分页历史 + 15 秒轮询新消息。
class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({
    super.key,
    required this.peerUserId,
    required this.peerName,
    this.peerAvatar = '',
  });

  final int peerUserId;
  final String peerName;
  final String peerAvatar;

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final TextEditingController _composer = TextEditingController();
  final ScrollController _scroll = ScrollController();

  static const Duration _pollInterval = Duration(seconds: 15);

  Timer? _pollTimer;
  bool _sending = false;
  bool _sendingSong = false;
  bool _loadingOlder = false;
  bool _canLoadOlder = true;
  bool _initialScrolled = false;

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(_pollInterval, (_) {
      if (mounted) {
        ref
            .read(privateChatProvider(widget.peerUserId).notifier)
            .pollLatest();
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final text = _composer.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(privateChatProvider(widget.peerUserId).notifier)
          .sendText(text);
      if (!mounted) return;
      _composer.clear();
      _jumpToBottom();
    } on ApiException catch (error) {
      _toast(error.message);
    } catch (_) {
      _toast('发送失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendCurrentSong() async {
    if (_sendingSong) return;
    final current = ref.read(playerStateProvider).currentTrack;
    if (current == null || current.songId <= 0) {
      _toast('当前没有可分享的在线歌曲');
      return;
    }
    setState(() => _sendingSong = true);
    try {
      await ref
          .read(privateChatProvider(widget.peerUserId).notifier)
          .sendSong(current);
      if (!mounted) return;
      _toast('已分享歌曲「${current.title}」');
      _jumpToBottom();
    } on ApiException catch (error) {
      _toast(error.message);
    } catch (error) {
      _toast('$error'.replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _sendingSong = false);
    }
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder || !_canLoadOlder) return;
    setState(() => _loadingOlder = true);
    try {
      final added = await ref
          .read(privateChatProvider(widget.peerUserId).notifier)
          .loadOlder();
      if (!mounted) return;
      setState(() => _canLoadOlder = added > 0);
    } catch (_) {
      if (mounted) _toast('历史消息加载失败');
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final myUserId = ref.watch(
      neteaseAuthProvider.select((state) => state.user?.userId ?? 0),
    );
    final messagesAsync = ref.watch(privateChatProvider(widget.peerUserId));
    // On first load, scroll to the newest message (bottom of the ascending list)
    // so the conversation opens on the latest message instead of the top.
    messagesAsync.whenData((messages) {
      if (messages.isNotEmpty && !_initialScrolled) {
        _initialScrolled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToBottom());
      }
    });
    return PlayerScaffold(
      title: Text(widget.peerName, maxLines: 1, overflow: TextOverflow.ellipsis),
      body: Column(
        children: [
          Expanded(child: _messageArea(messagesAsync, myUserId)),
          _composerBar(),
        ],
      ),
    );
  }

  Widget _messageArea(
    AsyncValue<List<NeteasePrivateMessage>> messagesAsync,
    int myUserId,
  ) {
    return messagesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('$error', textAlign: TextAlign.center),
            ),
            TextButton(
              onPressed: () => ref
                  .read(privateChatProvider(widget.peerUserId).notifier)
                  .refresh(),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
      data: (messages) => RefreshIndicator(
        onRefresh: () => ref
            .read(privateChatProvider(widget.peerUserId).notifier)
            .refresh(),
        child: ListView.builder(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          itemCount: messages.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              if (messages.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('打个招呼吧～')),
                );
              }
              if (!_canLoadOlder) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '没有更早的消息了',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                );
              }
              return Center(
                child: TextButton(
                  onPressed: _loadingOlder ? null : _loadOlder,
                  child: _loadingOlder
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('加载更早的消息'),
                ),
              );
            }
            final message = messages[index - 1];
            return _MessageBubble(
              key: ValueKey(message.id),
              message: message,
              mine: message.isMine(myUserId),
              peerAvatar: widget.peerAvatar,
              onPlaySong: message.song == null
                  ? null
                  : () => _playSong(message.song!),
            );
          },
        ),
      ),
    );
  }

  Future<void> _playSong(NeteaseMessageSong card) async {
    if (card.songId <= 0) return;
    final track = MediaTrack(
      songId: card.songId,
      title: card.name,
      artist: card.artist,
      cover: card.cover,
    );
    await ref.read(playerStateProvider.notifier).playTracks([track]);
  }

  Widget _composerBar() {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 8, 8),
        child: Row(
          children: [
            IconButton(
              tooltip: '分享当前播放歌曲',
              onPressed: _sendingSong ? null : _sendCurrentSong,
              icon: _sendingSong
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.music_note_rounded, color: scheme.primary),
            ),
            Expanded(
              child: TextField(
                controller: _composer,
                minLines: 1,
                maxLines: 4,
                maxLength: 500,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '发送私信…',
                  isDense: true,
                  filled: true,
                  fillColor: scheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: '发送私信',
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.send_rounded, color: scheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.peerAvatar,
    this.onPlaySong,
  });

  final NeteasePrivateMessage message;
  final bool mine;
  final String peerAvatar;
  final VoidCallback? onPlaySong;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bubble = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.72,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: mine ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message.song != null) _songCard(context, message.song!),
          if (message.text.isNotEmpty) ...[
            if (message.song != null) const SizedBox(height: 6),
            EmojiText(
              message.text,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          if (message.song == null && message.text.isEmpty)
            Text(
              '[暂不支持的消息类型]',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (message.time > 0) ...[
            const SizedBox(height: 4),
            Text(
              Formatters.relativeTime(
                DateTime.fromMillisecondsSinceEpoch(message.time),
              ),
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ],
      ),
    );

    final avatar = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: mine
          ? CircleAvatar(
              radius: 14,
              backgroundColor: scheme.primary,
              child: Icon(Icons.person, size: 16, color: scheme.onPrimary),
            )
          : (peerAvatar.isEmpty
                ? const CircleAvatar(
                    radius: 14,
                    child: Icon(Icons.person_outline, size: 16),
                  )
                : CircleAvatar(
                    radius: 14,
                    backgroundImage: NetworkImage(
                      peerAvatar,
                      headers: ImageUrl.headers,
                    ),
                  )),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: mine
            ? [Flexible(child: bubble), avatar]
            : [avatar, Flexible(child: bubble)],
      ),
    );
  }

  Widget _songCard(BuildContext context, NeteaseMessageSong song) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onPlaySong,
      borderRadius: BorderRadius.circular(8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CoverImage(url: song.cover, size: 44, radius: 6),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  song.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
                if (song.artist.isNotEmpty)
                  Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
              ],
            ),
          ),
          Icon(
            Icons.play_circle_outline_rounded,
            size: 20,
            color: scheme.primary,
          ),
        ],
      ),
    );
  }
}
