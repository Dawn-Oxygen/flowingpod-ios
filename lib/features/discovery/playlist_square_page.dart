import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/core/utils/responsive.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 歌单广场分类（语种 / 风格 / 场景 / 情感 / 主题）。
final playlistCategoriesProvider = FutureProvider<List<NeteasePlaylistCategory>>(
  (ref) => ref.watch(neteaseRepositoryProvider).fetchPlaylistCategories(),
);

/// 歌单广场：按分组与分类浏览网易云歌单，支持最热 / 最新排序与滚动分页。
class PlaylistSquarePage extends ConsumerStatefulWidget {
  const PlaylistSquarePage({super.key, this.pageSize = 30});

  final int pageSize;

  @override
  ConsumerState<PlaylistSquarePage> createState() => _PlaylistSquarePageState();
}

class _PlaylistSquarePageState extends ConsumerState<PlaylistSquarePage> {
  static const double _loadMoreThreshold = 320;

  final ScrollController _scroll = ScrollController();
  final List<NeteasePlaylist> _items = [];
  String _category = '全部';
  int? _group;
  String _order = 'hot';
  int _page = 0;
  bool _hasMore = true;
  bool _loading = true;
  String? _error;
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _fetch();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - _loadMoreThreshold) {
      _loadMore();
    }
  }

  /// Fetches the next page for the current filter; [reset] reloads from page 1.
  Future<void> _fetch() async {
    final token = ++_requestToken;
    try {
      final result = await ref
          .read(neteaseRepositoryProvider)
          .fetchCategoryPlaylists(
            category: _category,
            page: _page + 1,
            pageSize: widget.pageSize,
            order: _order,
          );
      if (!mounted || token != _requestToken) return;
      setState(() {
        _page = result.page;
        _hasMore = result.hasMore && result.items.isNotEmpty;
        final seen = {for (final item in _items) item.id};
        _items.addAll(result.items.where((item) => seen.add(item.id)));
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || token != _requestToken) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  void _reload() {
    setState(() {
      _items.clear();
      _page = 0;
      _hasMore = true;
      _error = null;
      _loading = true;
    });
    _fetch();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _fetch();
  }

  void _selectCategory(String category, {required int? group}) {
    if (_category == category && _group == group) return;
    setState(() {
      _category = category;
      _group = group;
    });
    _reload();
  }

  void _selectOrder(String order) {
    if (_order == order) return;
    setState(() => _order = order);
    _reload();
  }

  void _openPlaylist(NeteasePlaylist playlist) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlaylistDetailPage(
          playlist: PlaylistRef(
            source: PlaylistSource.netease,
            id: '${playlist.id}',
            title: playlist.name,
            count: playlist.trackCount,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(playlistCategoriesProvider).value ?? const [];
    return PlayerScaffold(
      title: const Text('歌单广场'),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CategoryBar(
            categories: categories,
            selectedGroup: _group,
            selectedCategory: _category,
            onSelect: (category, group) => _selectCategory(category, group: group),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _category == '全部' ? '全部歌单' : '$_category歌单',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                _OrderChip(
                  label: '最热',
                  selected: _order == 'hot',
                  onTap: () => _selectOrder('hot'),
                ),
                const SizedBox(width: 8),
                _OrderChip(
                  label: '最新',
                  selected: _order == 'new',
                  onTap: () => _selectOrder('new'),
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_items.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_items.isEmpty && _error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('加载失败：$_error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _reload, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(child: Text('该分类暂无歌单'));
    }
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = responsiveGridColumns(
          constraints.maxWidth - 32,
          minTileWidth: 170,
          min: 2,
          max: 5,
        );
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    childAspectRatio: 0.66,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 12,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _PlaylistCard(
                      playlist: _items[index],
                      onTap: () => _openPlaylist(_items[index]),
                    ),
                    childCount: _items.length,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  child: Center(
                    child: _loading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : _error != null
                        ? TextButton(
                            onPressed: _loadMore,
                            child: const Text('加载失败，点击重试'),
                          )
                        : _hasMore
                        ? TextButton(
                            onPressed: _loadMore,
                            child: const Text('加载更多'),
                          )
                        : Text(
                            '没有更多了',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 分组（全部 / 语种 / 风格 …）与二级分类的横向筛选条。
class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.categories,
    required this.selectedGroup,
    required this.selectedCategory,
    required this.onSelect,
  });

  final List<NeteasePlaylistCategory> categories;
  final int? selectedGroup;
  final String selectedCategory;
  final void Function(String category, int? group) onSelect;

  @override
  Widget build(BuildContext context) {
    final groups = <int>[];
    for (final category in categories) {
      if (!groups.contains(category.category)) groups.add(category.category);
    }
    groups.sort();
    final subs = selectedGroup == null
        ? const <NeteasePlaylistCategory>[]
        : [
            for (final category in categories)
              if (category.category == selectedGroup) category,
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            children: [
              _CategoryChip(
                label: '全部',
                selected: selectedGroup == null,
                onTap: () => onSelect('全部', null),
              ),
              for (final group in groups) ...[
                const SizedBox(width: 8),
                _CategoryChip(
                  label: NeteasePlaylistCategory.labelOfGroup(group),
                  selected: selectedGroup == group,
                  onTap: () {
                    final first = categories.firstWhere(
                      (category) => category.category == group,
                    );
                    onSelect(first.name, group);
                  },
                ),
              ],
            ],
          ),
        ),
        if (subs.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              children: [
                for (final category in subs) ...[
                  _CategoryChip(
                    label: category.name,
                    selected: selectedCategory == category.name,
                    onTap: () => onSelect(category.name, selectedGroup),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
}

class _OrderChip extends StatelessWidget {
  const _OrderChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({required this.playlist, required this.onTap});

  final NeteasePlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = playlist.playCount > 0
        ? '${Formatters.count(playlist.playCount)}播放'
        : (playlist.trackCount > 0 ? '${playlist.trackCount} 首' : '');
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder: (context, constraints) => CoverImage(
                url: playlist.coverUrl,
                width: constraints.maxWidth,
                height: constraints.maxWidth,
                radius: 12,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            playlist.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
          if (meta.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
