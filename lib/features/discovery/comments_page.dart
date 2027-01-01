import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 通用评论列表页：支持网易云歌曲与歌单，可分页浏览、点赞评论。
class CommentsPage extends ConsumerStatefulWidget {
  const CommentsPage({
    super.key,
    required this.title,
    required this.type,
    required this.resourceId,
  });

  final String title;
  final CommentResourceType type;
  final int resourceId;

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
          SnackBar(content: Text(error.message), duration: const Duration(seconds: 2)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('发布失败，请稍后重试'), duration: Duration(seconds: 2)),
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
          );
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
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
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _toggleLike(int index) async {
    if (index < 0 || index >= _items.length) return;
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先登录网易云账号'), duration: Duration(seconds: 2)),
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
          );
    } on ApiException catch (error) {
      if (!mounted) return;
      _rollback(index, item.commentId, previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message), duration: const Duration(seconds: 2)),
      );
    } catch (_) {
      if (!mounted) return;
      _rollback(index, item.commentId, previous);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('点赞失败，请稍后重试'), duration: Duration(seconds: 2)),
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

  @override
  Widget build(BuildContext context) {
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
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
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
                return _CommentRow(
                  comment: _items[index],
                  onLike: () => _toggleLike(index),
                  onReply: () => _startReply(_items[index]),
                );
              },
            ),
    );

    return PlayerScaffold(
      title: Text('评论 · ${widget.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
      body: Column(
        children: [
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

class _CommentRow extends StatelessWidget {
  const _CommentRow({
    required this.comment,
    required this.onLike,
    required this.onReply,
  });

  final NeteaseComment comment;
  final VoidCallback onLike;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final time = comment.createdAt > 0
        ? Formatters.relativeTime(
            DateTime.fromMillisecondsSinceEpoch(comment.createdAt),
          )
        : '';
    return ListTile(
      leading: comment.avatarUrl.isEmpty
          ? CircleAvatar(child: Text(comment.nickname.isEmpty ? '?' : comment.nickname[0]))
          : CircleAvatar(
              backgroundImage: NetworkImage(comment.avatarUrl),
            ),
      title: Text(
        comment.nickname,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: scheme.onSurfaceVariant,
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
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                time,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: onReply,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    '回复',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.outline,
                    ),
                  ),
                ),
              ),
              InkWell(
                onTap: onLike,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        comment.liked
                            ? Icons.thumb_up_alt_rounded
                            : Icons.thumb_up_alt_outlined,
                        size: 15,
                        color: comment.liked ? scheme.primary : scheme.outline,
                      ),
                      if (comment.likedCount > 0) ...[
                        const SizedBox(width: 4),
                        Text(
                          '${comment.likedCount}',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: comment.liked ? scheme.primary : scheme.outline,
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
      isThreeLine: true,
    );
  }
}
