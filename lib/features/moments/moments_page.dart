import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/netease_event.dart';
import 'package:flowingpod/core/utils/emoji_text.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/core/utils/image_url.dart';
import 'package:flowingpod/features/discovery/comments_page.dart';
import 'package:flowingpod/features/login/netease_login_page.dart';
import 'package:flowingpod/features/moments/event_composer_page.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/features/profile/user_social_pages.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 好友动态（关注流）与某个用户的动态列表。
///
/// 未指定 [userId] 时展示关注的人的动态流，需要登录；指定后展示该用户
/// 发布的动态。支持点赞、评论、转发、删除自己的动态以及分享歌曲到动态。
class MomentsPage extends ConsumerStatefulWidget {
  const MomentsPage({super.key, this.userId, this.title = '好友动态'});

  final int? userId;
  final String title;

  @override
  ConsumerState<MomentsPage> createState() => _MomentsPageState();
}

class _MomentsPageState extends ConsumerState<MomentsPage> {
  static const int _pageSize = 20;

  final ScrollController _controller = ScrollController();
  final List<NeteaseEvent> _events = [];
  bool _loading = false;
  bool _hasMore = true;
  bool _started = false;
  String? _error;

  bool get _isFeed => widget.userId == null;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    if (!_isFeed || ref.read(neteaseAuthProvider).isLoggedIn) {
      _started = true;
      _loadMore();
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    if (_controller.position.pixels >=
        _controller.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(neteaseRepositoryProvider);
      final lastTime = _events.isEmpty ? -1 : _events.last.time;
      final page = _isFeed
          ? await repo.fetchFollowEvents(
              lastTime: lastTime,
              pageSize: _pageSize,
            )
          : await repo.fetchUserEvents(
              widget.userId!,
              lastTime: lastTime,
              limit: _pageSize,
            );
      if (!mounted) return;
      setState(() {
        final existing = {for (final event in _events) event.id};
        _events.addAll([
          for (final event in page)
            if (!existing.contains(event.id)) event,
        ]);
        _hasMore = page.length >= _pageSize;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '动态加载失败');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _events.clear();
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _toggleLike(int eventId) async {
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast('请先登录网易云账号');
      return;
    }
    final index = _events.indexWhere((event) => event.id == eventId);
    if (index < 0) return;
    final previous = _events[index];
    final nextLiked = !previous.liked;
    final nextCount = (previous.likedCount + (nextLiked ? 1 : -1))
        .clamp(0, 1 << 30)
        .toInt();
    setState(() {
      _events[index] = previous.copyWith(
        liked: nextLiked,
        likedCount: nextCount,
      );
    });
    try {
      await ref
          .read(neteaseRepositoryProvider)
          .likeResource(
            threadId: previous.effectiveThreadId,
            like: nextLiked,
            cid: previous.id,
          );
    } on ApiException catch (error) {
      _restore(previous);
      _toast(error.message);
    } catch (_) {
      _restore(previous);
      _toast('操作失败，请稍后重试');
    }
  }

  void _restore(NeteaseEvent previous) {
    if (!mounted) return;
    final index = _events.indexWhere((event) => event.id == previous.id);
    if (index < 0) return;
    setState(() => _events[index] = previous);
  }

  Future<void> _publishEvent() async {
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast('请先登录网易云账号');
      return;
    }
    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const EventComposerPage()),
    );
    if (published == true && mounted) {
      _toast('已发布动态');
      await _refresh();
    }
  }

  Future<void> _openComments(NeteaseEvent event) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CommentsPage(
          title: '动态',
          type: CommentResourceType.event,
          resourceId: event.id,
          threadId: event.effectiveThreadId,
        ),
      ),
    );
  }

  Future<void> _forward(NeteaseEvent event) async {
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast('请先登录网易云账号');
      return;
    }
    final content = await showMomentComposerDialog(
      context,
      title: '转发动态',
      hint: '说点什么…',
      confirmLabel: '转发',
    );
    if (content == null || !mounted) return;
    try {
      await ref
          .read(neteaseRepositoryProvider)
          .forwardEvent(
            eventId: event.id,
            eventUserId: event.userId,
            content: content,
          );
      if (!mounted) return;
      _toast('已转发');
      await _refresh();
    } on ApiException catch (error) {
      _toast(error.message);
    } catch (_) {
      _toast('转发失败，请稍后重试');
    }
  }

  Future<void> _delete(NeteaseEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除动态'),
        content: const Text('确定删除这条动态吗？此操作不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!(confirmed ?? false) || !mounted) return;
    try {
      await ref.read(neteaseRepositoryProvider).deleteEvent(event.id);
      if (!mounted) return;
      setState(() => _events.removeWhere((item) => item.id == event.id));
      _toast('已删除动态');
    } on ApiException catch (error) {
      _toast(error.message);
    } catch (_) {
      _toast('删除失败，请稍后重试');
    }
  }

  void _openUser(NeteaseEvent event) {
    if (event.userId <= 0) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserProfilePage(
          userId: event.userId,
          nickname: event.nickname,
        ),
      ),
    );
  }

  Future<void> _play(MediaTrack track) async {
    await ref.read(playerStateProvider.notifier).playTrack(track);
    if (!mounted) return;
    await openPlayerIfEnabled(context, ref);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = ref.watch(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
    );
    final myUserId = ref.watch(
      neteaseAuthProvider.select((state) => state.user?.userId ?? 0),
    );
    ref.listen<bool>(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
      (previous, next) {
        if (next && !_started) {
          _started = true;
          _hasMore = true;
          _loadMore();
        }
      },
    );

    return PlayerScaffold(
      title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        if (_isFeed && loggedIn)
          IconButton(
            tooltip: '发布动态',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _publishEvent,
          ),
        if (!_isFeed || loggedIn)
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _refresh,
          ),
      ],
      body: _isFeed && !loggedIn
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('登录网易云账号后查看好友动态'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const NeteaseLoginPage(),
                      ),
                    ),
                    child: const Text('去登录'),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _refresh,
              child: _events.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(
                            child: _loading
                                ? const CircularProgressIndicator()
                                : Text(
                                    _error ?? '还没有动态',
                                    textAlign: TextAlign.center,
                                  ),
                          ),
                        ),
                        if (_error != null)
                          Center(
                            child: TextButton(
                              onPressed: _refresh,
                              child: const Text('重试'),
                            ),
                          ),
                      ],
                    )
                  : ListView.builder(
                      controller: _controller,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: _events.length + 1,
                      itemBuilder: (context, index) {
                        if (index == _events.length) return _footer(context);
                        final event = _events[index];
                        return _EventCard(
                          key: ValueKey(event.id),
                          event: event,
                          canDelete: myUserId > 0 && event.userId == myUserId,
                          onLike: () => _toggleLike(event.id),
                          onComment: () => _openComments(event),
                          onForward: () => _forward(event),
                          onDelete: () => _delete(event),
                          onOpenUser: () => _openUser(event),
                          onPlay: _play,
                        );
                      },
                    ),
            ),
    );
  }

  Widget _footer(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: TextButton(onPressed: _loadMore, child: Text(_error!)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: Text(
          _hasMore ? '' : '没有更多了',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}

/// 发布动态 / 转发 / 分享到动态时输入文案的对话框，取消返回 `null`。
Future<String?> showMomentComposerDialog(
  BuildContext context, {
  required String title,
  String hint = '',
  String confirmLabel = '发布',
}) => showDialog<String>(
  context: context,
  builder: (_) => _MomentComposerDialog(
    title: title,
    hint: hint,
    confirmLabel: confirmLabel,
  ),
);

// Stateful 持有 controller：若在 showDialog 返回后立刻 dispose，退场动画
// 仍在构建 TextField 会触发「TextEditingController was used after being disposed」。
class _MomentComposerDialog extends StatefulWidget {
  const _MomentComposerDialog({
    required this.title,
    required this.hint,
    required this.confirmLabel,
  });

  final String title;
  final String hint;
  final String confirmLabel;

  @override
  State<_MomentComposerDialog> createState() => _MomentComposerDialogState();
}

class _MomentComposerDialogState extends State<_MomentComposerDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLines: 3,
      maxLength: 140,
      decoration: InputDecoration(hintText: widget.hint),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    super.key,
    required this.event,
    required this.canDelete,
    required this.onLike,
    required this.onComment,
    required this.onForward,
    required this.onDelete,
    required this.onOpenUser,
    required this.onPlay,
  });

  final NeteaseEvent event;
  final bool canDelete;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onForward;
  final VoidCallback onDelete;
  final VoidCallback onOpenUser;
  final void Function(MediaTrack track) onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final time = event.time > 0
        ? Formatters.relativeTime(
            DateTime.fromMillisecondsSinceEpoch(event.time),
          )
        : '';
    final song = event.song;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: onOpenUser,
                    child: event.avatarUrl.isEmpty
                        ? CircleAvatar(
                            radius: 20,
                            backgroundColor: scheme.surfaceContainerHighest,
                            child: Icon(
                              Icons.person_outline_rounded,
                              color: scheme.onSurfaceVariant,
                            ),
                          )
                        : CircleAvatar(
                            radius: 20,
                            backgroundImage: NetworkImage(
                              event.avatarUrl,
                              headers: ImageUrl.headers,
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: onOpenUser,
                      behavior: HitTestBehavior.opaque,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.nickname,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          if (time.isNotEmpty)
                            Text(
                              time,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (event.text.isNotEmpty) ...[
                const SizedBox(height: 10),
                EmojiText(event.text, style: theme.textTheme.bodyMedium),
              ],
              if (song != null) ...[
                const SizedBox(height: 10),
                _EventSongCard(track: song, onPlay: () => onPlay(song)),
              ],
              if (event.pictures.isNotEmpty) ...[
                const SizedBox(height: 10),
                _EventPictures(urls: event.pictures),
              ],
              if (event.forward != null) ...[
                const SizedBox(height: 10),
                _ForwardedEvent(event: event.forward!, onPlay: onPlay),
              ],
              const SizedBox(height: 4),
              Row(
                children: [
                  _ActionButton(
                    icon: event.liked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    label: event.likedCount > 0 ? '${event.likedCount}' : '赞',
                    color: event.liked ? scheme.primary : null,
                    onTap: onLike,
                  ),
                  _ActionButton(
                    icon: Icons.forum_outlined,
                    label: event.commentCount > 0 ? '${event.commentCount}' : '评论',
                    onTap: onComment,
                  ),
                  _ActionButton(
                    icon: Icons.share_outlined,
                    label: '转发',
                    onTap: onForward,
                  ),
                  if (canDelete)
                    _ActionButton(
                      icon: Icons.delete_outline_rounded,
                      label: '删除',
                      onTap: onDelete,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ForwardedEvent extends StatelessWidget {
  const _ForwardedEvent({required this.event, required this.onPlay});

  final NeteaseEvent event;
  final void Function(MediaTrack track) onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final song = event.song;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '@${event.nickname}',
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (event.text.isNotEmpty) ...[
            const SizedBox(height: 4),
            EmojiText(event.text, style: theme.textTheme.bodySmall),
          ],
          if (song != null) ...[
            const SizedBox(height: 8),
            _EventSongCard(track: song, onPlay: () => onPlay(song)),
          ],
          if (event.pictures.isNotEmpty) ...[
            const SizedBox(height: 8),
            _EventPictures(urls: event.pictures),
          ],
        ],
      ),
    );
  }
}

class _EventSongCard extends StatelessWidget {
  const _EventSongCard({required this.track, required this.onPlay});

  final MediaTrack track;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPlay,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              CoverImage(url: track.cover, size: 48, radius: 6),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.play_arrow_rounded, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventPictures extends StatelessWidget {
  const _EventPictures({required this.urls});

  final List<String> urls;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final url in urls.take(9))
          GestureDetector(
            onTap: () => _showImage(context, url),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                url,
                headers: ImageUrl.headers,
                width: 88,
                height: 88,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 88,
                  height: 88,
                  color: scheme.surfaceContainerHighest,
                  child: const Icon(Icons.broken_image_outlined),
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _showImage(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              child: Image.network(
                url,
                headers: ImageUrl.headers,
                fit: BoxFit.contain,
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton.filled(
                tooltip: '关闭图片',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = color ?? scheme.onSurfaceVariant;
    return Expanded(
      child: TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 16, color: foreground),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: foreground),
        ),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}
