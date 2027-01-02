import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/core/utils/image_url.dart';
import 'package:flowingpod/features/messages/chat_page.dart';
import 'package:flowingpod/features/profile/user_social_pages.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 通用评论列表页：支持网易云歌曲与歌单，分页浏览、排序、点赞、删除、楼中楼。
class CommentsPage extends ConsumerStatefulWidget {
  const CommentsPage({
    super.key,
    required this.title,
    required this.type,
    required this.resourceId,
    this.threadId,
  });

  final String title;
  final CommentResourceType type;
  final int resourceId;

  /// Overrides the default `<type.threadPrefix><resourceId>` thread id, e.g.
  /// events whose thread also contains the author's user id.
  final String? threadId;

  @override
  ConsumerState<CommentsPage> createState() => _CommentsPageState();
}

class _CommentsPageState extends ConsumerState<CommentsPage> {
  static const int _pageSize = 20;

  final ScrollController _controller = ScrollController();
  final TextEditingController _composer = TextEditingController();
  final FocusNode _composerFocus = FocusNode();
  final List<NeteaseComment> _items = [];
  final Set<int> _pendingLikes = {};
  NeteaseComment? _replyTo;
  int _page = 1;

  /// `null` 默认接口顺序，`2` 最热，`3` 最新。
  int? _sortType;
  String? _cursor;
  bool _loading = false;
  bool _sending = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    _loadMore();
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    _composer.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final text = _composer.text.trim();
    if (text.isEmpty) return;
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先登录网易云账号再发表评论')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      await ref.read(neteaseRepositoryProvider).sendComment(
            type: widget.type,
            resourceId: widget.resourceId,
            content: text,
            replyToCommentId: _replyTo?.commentId,
            threadId: widget.threadId,
          );
      if (!mounted) return;
      setState(() {
        _replyTo = null;
        _composer.clear();
      });
      _composerFocus.unfocus();
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('评论已发布'), duration: Duration(seconds: 2)),
      );
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('发布失败，请稍后重试'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _startReply(NeteaseComment comment) {
    setState(() => _replyTo = comment);
    _composerFocus.requestFocus();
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
      final page = await ref.read(neteaseRepositoryProvider).fetchComments(
            type: widget.type,
            resourceId: widget.resourceId,
            page: _page,
            pageSize: _pageSize,
            sortType: _sortType,
            cursor: _cursor,
            threadId: widget.threadId,
          );
      if (!mounted) return;
      setState(() {
        final existing = {for (final item in _items) item.commentId};
        _items.addAll([
          for (final item in page)
            if (!existing.contains(item.commentId)) item,
        ]);
        if (_sortType == 3 && page.isNotEmpty) {
          _cursor = '${page.last.createdAt}';
        }
        _hasMore = page.length >= _pageSize;
        _page++;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '评论加载失败');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _items.clear();
      _page = 1;
      _cursor = null;
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  void _setSortType(int? sortType) {
    if (_sortType == sortType) return;
    setState(() {
      _sortType = sortType;
      _cursor = null;
    });
    _refresh();
  }

  Future<void> _toggleLike(int index) async {
    if (index < 0 || index >= _items.length) return;
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('请先登录网易云账号'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    final item = _items[index];
    if (_pendingLikes.contains(item.commentId)) return;

    final previous = item;
    final nextLiked = !item.liked;
    final nextCount = (item.likedCount + (nextLiked ? 1 : -1)).clamp(0, 1 << 30);
    setState(() {
      _pendingLikes.add(item.commentId);
      _items[index] = item.copyWith(liked: nextLiked, likedCount: nextCount);
    });
    try {
      await ref.read(neteaseRepositoryProvider).likeComment(
            type: widget.type,
            resourceId: widget.resourceId,
            commentId: item.commentId,
            like: nextLiked,
            threadId: widget.threadId,
          );
    } on ApiException catch (error) {
      if (!mounted) return;
      _rollback(index, item.commentId, previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _rollback(index, item.commentId, previous);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('点赞失败，请稍后重试'),
          duration: Duration(seconds: 2),
        ),
      );
    } finally {
      if (mounted) setState(() => _pendingLikes.remove(item.commentId));
    }
  }

  void _rollback(int index, int commentId, NeteaseComment previous) {
    if (index < _items.length && _items[index].commentId == commentId) {
      setState(() => _items[index] = previous);
    }
  }

  Future<void> _deleteComment(NeteaseComment target) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除评论'),
        content: const Text('确定删除这条评论吗？'),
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
      await ref.read(neteaseRepositoryProvider).deleteComment(
            type: widget.type,
            resourceId: widget.resourceId,
            commentId: target.commentId,
            threadId: widget.threadId,
          );
      if (!mounted) return;
      setState(() {
        _items.removeWhere((item) => item.commentId == target.commentId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('评论已删除'),
          duration: Duration(seconds: 2),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('删除失败，请稍后重试')),
      );
    }
  }

  void _openUser(NeteaseComment comment) {
    if (comment.userId <= 0) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserProfilePage(
          userId: comment.userId,
          nickname: comment.nickname,
        ),
      ),
    );
  }

  void _openChat(NeteaseComment comment) {
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('请先登录网易云账号'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(
          peerUserId: comment.userId,
          peerName: comment.nickname,
          peerAvatar: comment.avatarUrl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final myUserId = ref.watch(
      neteaseAuthProvider.select((state) => state.user?.userId ?? 0),
    );
    final list = RefreshIndicator(
      onRefresh: _refresh,
      child: _items.isEmpty && !_loading
          ? ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(child: Text(_error ?? '暂无评论')),
                ),
              ],
            )
          : ListView.builder(
              controller: _controller,
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: _items.length + 1,
              itemBuilder: (context, index) {
                if (index == _items.length) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : (_error != null
                                ? TextButton(
                                    onPressed: _loadMore,
                                    child: Text(_error!),
                                  )
                                : Text(
                                    _hasMore ? '' : '没有更多了',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  )),
                    ),
                  );
                }
                final comment = _items[index];
                return _CommentRow(
                  key: ValueKey(comment.commentId),
                  comment: comment,
                  canDelete: myUserId > 0 && comment.userId == myUserId,
                  canMessage:
                      comment.userId > 0 && comment.userId != myUserId,
                  onLike: () => _toggleLike(index),
                  onReply: () => _startReply(comment),
                  onDelete: () => _deleteComment(comment),
                  onOpenUser: () => _openUser(comment),
                  onMessage: () => _openChat(comment),
                  onLoadFloor: (time) => ref
                      .read(neteaseRepositoryProvider)
                      .fetchCommentFloor(
                        type: widget.type,
                        resourceId: widget.resourceId,
                        parentCommentId: comment.commentId,
                        time: time,
                        threadId: widget.threadId,
                      ),
                );
              },
            ),
    );

    return PlayerScaffold(
      title: Text(
        '评论 · ${widget.title}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('默认'),
                  selected: _sortType == null,
                  onSelected: (_) => _setSortType(null),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('最热'),
                  selected: _sortType == 2,
                  onSelected: (_) => _setSortType(2),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('最新'),
                  selected: _sortType == 3,
                  onSelected: (_) => _setSortType(3),
                ),
              ],
            ),
          ),
          Expanded(child: list),
          _buildComposer(context),
        ],
      ),
    );
  }

  Widget _buildComposer(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final replyTo = _replyTo;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replyTo != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '回复 @${replyTo.nickname}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '取消回复',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () => setState(() => _replyTo = null),
                  ),
                ],
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _composer,
                    focusNode: _composerFocus,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 200,
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: replyTo == null
                          ? '发表你的评论…'
                          : '回复 ${replyTo.nickname}…',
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
                    onSubmitted: (_) => _send(),
                  ),
                ),
                IconButton(
                  tooltip: '发送评论',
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
          ],
        ),
      ),
    );
  }
}

class _CommentRow extends StatefulWidget {
  const _CommentRow({
    super.key,
    required this.comment,
    required this.canDelete,
    required this.canMessage,
    required this.onLike,
    required this.onReply,
    required this.onDelete,
    required this.onOpenUser,
    required this.onMessage,
    required this.onLoadFloor,
  });

  final NeteaseComment comment;
  final bool canDelete;
  final bool canMessage;
  final VoidCallback onLike;
  final VoidCallback onReply;
  final VoidCallback onDelete;
  final VoidCallback onOpenUser;
  final VoidCallback onMessage;
  final Future<NeteaseCommentFloor> Function(int time) onLoadFloor;

  @override
  State<_CommentRow> createState() => _CommentRowState();
}

class _CommentRowState extends State<_CommentRow> {
  final List<NeteaseComment> _floorReplies = [];
  bool _expanded = false;
  bool _loadingFloor = false;
  bool _floorHasMore = true;
  int _floorCursor = -1;

  Future<void> _toggleFloor() async {
    if (_expanded) {
      setState(() => _expanded = false);
      return;
    }
    setState(() => _expanded = true);
    if (_floorReplies.isNotEmpty) return;
    await _loadFloor();
  }

  Future<void> _loadFloor() async {
    if (_loadingFloor || !_floorHasMore) return;
    setState(() => _loadingFloor = true);
    try {
      final page = await widget.onLoadFloor(_floorCursor);
      if (!mounted) return;
      setState(() {
        final seen = {for (final item in _floorReplies) item.commentId};
        _floorReplies.addAll([
          for (final item in page.comments)
            if (!seen.contains(item.commentId)) item,
        ]);
        _floorHasMore = page.hasMore;
        _floorCursor = page.cursor;
      });
    } catch (_) {
      // Keep collapsed preview empty; user can retry.
    } finally {
      if (mounted) setState(() => _loadingFloor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final comment = widget.comment;
    final scheme = Theme.of(context).colorScheme;
    final time = comment.createdAt > 0
        ? Formatters.relativeTime(
            DateTime.fromMillisecondsSinceEpoch(comment.createdAt),
          )
        : '';
    return ListTile(
      leading: InkWell(
        onTap: widget.onOpenUser,
        customBorder: const CircleBorder(),
        child: comment.avatarUrl.isEmpty
            ? CircleAvatar(
                child: Text(
                  comment.nickname.isEmpty ? '?' : comment.nickname[0],
                ),
              )
            : CircleAvatar(
                backgroundImage: NetworkImage(
                  comment.avatarUrl,
                  headers: ImageUrl.headers,
                ),
              ),
      ),
      title: GestureDetector(
        onTap: widget.onOpenUser,
        child: Text(
          comment.nickname,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          Text(
            comment.content,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: scheme.onSurface,
            ),
          ),
          if (comment.images.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final url in comment.images)
                  GestureDetector(
                    onTap: () => _showFullImage(context, url),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.network(
                        url,
                        headers: ImageUrl.headers,
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox(
                          width: 72,
                          height: 72,
                          child: Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (comment.replyCount > 0) ...[
            const SizedBox(height: 4),
            InkWell(
              onTap: _toggleFloor,
              child: Text(
                _expanded ? '收起回复' : '展开回复（${comment.replyCount}）',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.primary,
                ),
              ),
            ),
            if (_expanded) ...[
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final reply in _floorReplies)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          '${reply.nickname}：${reply.content}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    if (_loadingFloor)
                      const Padding(
                        padding: EdgeInsets.all(4),
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else if (_floorHasMore && _floorReplies.isNotEmpty)
                      InkWell(
                        onTap: _loadFloor,
                        child: Text(
                          '加载更多回复',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: scheme.primary),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              Text(
                time,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _textAction('回复', widget.onReply, scheme.outline),
                  if (widget.canMessage)
                    _textAction('私信', widget.onMessage, scheme.outline),
                  if (widget.canDelete)
                    _textAction('删除', widget.onDelete, scheme.error),
                  InkWell(
                    onTap: widget.onLike,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            comment.liked
                                ? Icons.thumb_up_alt_rounded
                                : Icons.thumb_up_alt_outlined,
                            size: 15,
                            color: comment.liked
                                ? scheme.primary
                                : scheme.outline,
                          ),
                          if (comment.likedCount > 0) ...[
                            const SizedBox(width: 4),
                            Text(
                              '${comment.likedCount}',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: comment.liked
                                        ? scheme.primary
                                        : scheme.outline,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      isThreeLine: true,
    );
  }

  Widget _textAction(String label, VoidCallback onTap, Color color) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    ),
  );

  void _showFullImage(BuildContext context, String url) {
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
