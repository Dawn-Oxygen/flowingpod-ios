import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 通用评论列表页：支持网易云歌曲（resourceType `'4'`）与歌单（`'2'`）。
class CommentsPage extends ConsumerStatefulWidget {
  const CommentsPage({
    super.key,
    required this.title,
    required this.resourceType,
    required this.resourceId,
  });

  final String title;
  final String resourceType;
  final int resourceId;

  @override
  ConsumerState<CommentsPage> createState() => _CommentsPageState();
}

class _CommentsPageState extends ConsumerState<CommentsPage> {
  static const int _pageSize = 20;

  final ScrollController _controller = ScrollController();
  final List<NeteaseComment> _items = [];
  int _page = 1;
  bool _loading = false;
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
      final page = await ref.read(neteaseRepositoryProvider).fetchComments(
            resourceType: widget.resourceType,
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
    } on BiliApiException catch (error) {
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

  @override
  Widget build(BuildContext context) {
    return PlayerScaffold(
      title: Text('评论 · ${widget.title}'),
      body: RefreshIndicator(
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
                  final item = _items[index];
                  return _CommentRow(comment: item);
                },
              ),
      ),
    );
  }
}

class _CommentRow extends StatelessWidget {
  const _CommentRow({required this.comment});

  final NeteaseComment comment;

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
              if (comment.likedCount > 0) ...[
                Icon(
                  comment.liked
                      ? Icons.thumb_up_alt_rounded
                      : Icons.thumb_up_alt_outlined,
                  size: 14,
                  color: scheme.outline,
                ),
                const SizedBox(width: 4),
                Text(
                  '${comment.likedCount}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.outline,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
      isThreeLine: true,
    );
  }
}
