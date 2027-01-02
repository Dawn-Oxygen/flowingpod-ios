import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/netease_mv.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/core/utils/responsive.dart';
import 'package:flowingpod/features/discovery/album_page.dart';
import 'package:flowingpod/features/discovery/mv_player_page.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/netease_subscribe_buttons.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final artistDetailProvider = FutureProvider.family<NeteaseArtistDetail, int>(
  (ref, artistId) =>
      ref.watch(neteaseRepositoryProvider).fetchArtistDetail(artistId),
);

final artistAlbumsProvider = FutureProvider.family<List<NeteaseAlbumCard>, int>(
  (ref, artistId) =>
      ref.watch(neteaseRepositoryProvider).fetchArtistAlbums(artistId, pageSize: 50),
);

final similarArtistsProvider =
    FutureProvider.family<List<NeteaseArtistCard>, int>(
      (ref, artistId) =>
          ref.watch(neteaseRepositoryProvider).fetchSimilarArtists(artistId),
    );

final artistMvsProvider = FutureProvider.family<List<NeteaseMv>, int>(
  (ref, artistId) =>
      ref.watch(neteaseRepositoryProvider).fetchArtistMvs(artistId, limit: 50),
);

/// 歌手页：歌手信息、热门歌曲与专辑。
class ArtistPage extends ConsumerWidget {
  const ArtistPage({
    super.key,
    required this.artistId,
    required this.artistName,
  });

  final int artistId;
  final String artistName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(artistDetailProvider(artistId));
    return PlayerScaffold(
      title: Text(artistName),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$error', textAlign: TextAlign.center),
          ),
        ),
        data: (data) => DefaultTabController(
          length: 5,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CoverImage(url: data.artist.picUrl, size: 84, radius: 42),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            data.artist.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          if (data.artist.musicSize > 0)
                            Text('单曲 ${data.artist.musicSize} 首'),
                          if (data.artist.albumSize > 0)
                            Text('专辑 ${data.artist.albumSize} 张'),
                          if (data.artist.id > 0) ...[
                            const SizedBox(height: 8),
                            ArtistSubscribeButton(artistId: data.artist.id),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: '热门歌曲'),
                  Tab(text: '全部歌曲'),
                  Tab(text: '专辑'),
                  Tab(text: 'MV'),
                  Tab(text: '相似歌手'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _HotSongsTab(tracks: data.hotSongs),
                    _AllSongsTab(artistId: artistId),
                    _ArtistAlbumsTab(artistId: artistId),
                    _ArtistMvsTab(artistId: artistId),
                    _SimilarArtistsTab(artistId: artistId),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HotSongsTab extends ConsumerWidget {
  const _HotSongsTab({required this.tracks});

  final List<MediaTrack> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (tracks.isEmpty) return const Center(child: Text('暂无热门歌曲'));
    return ListView.builder(
      itemCount: tracks.length,
      itemBuilder: (context, index) {
        final track = tracks[index];
        return TrackTile(
          track: track,
                    onTap: () async {
            await ref
                .read(playerStateProvider.notifier)
                .playTracks(tracks, startIndex: index);
            if (!context.mounted) return;
            await openPlayerIfEnabled(context, ref);
          },
          onLongPress: () =>
              showTrackActions(context, ref, track: track),
        );
      },
    );
  }
}

/// 歌手全部歌曲：通过 `/artist/songs` 分页加载，滚动到底部自动加载下一页。
class _AllSongsTab extends ConsumerStatefulWidget {
  const _AllSongsTab({required this.artistId});

  final int artistId;

  @override
  ConsumerState<_AllSongsTab> createState() => _AllSongsTabState();
}

class _AllSongsTabState extends ConsumerState<_AllSongsTab> {
  static const int _pageSize = 50;
  static const double _loadMoreThreshold = 320;

  final ScrollController _scroll = ScrollController();
  final List<MediaTrack> _tracks = [];
  int _page = 0;
  int _total = 0;
  bool _hasMore = true;
  bool _loading = false;
  String? _error;
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    Future.microtask(_loadMore);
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

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    final token = ++_requestToken;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(neteaseRepositoryProvider)
          .fetchArtistSongs(
            widget.artistId,
            page: _page + 1,
            pageSize: _pageSize,
          );
      if (!mounted || token != _requestToken) return;
      setState(() {
        _page = result.page;
        _total = result.total ?? _total;
        _hasMore = result.hasMore && result.items.isNotEmpty;
        final seen = {for (final track in _tracks) track.id};
        _tracks.addAll(result.items.where((track) => seen.add(track.id)));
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

  Future<void> _play(int index) async {
    await ref
        .read(playerStateProvider.notifier)
        .playTracks(_tracks, startIndex: index);
    if (!mounted) return;
    await openPlayerIfEnabled(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    if (_tracks.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_tracks.isEmpty && _error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('加载失败：$_error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _loadMore, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    if (_tracks.isEmpty) return const Center(child: Text('暂无歌曲'));

    final theme = Theme.of(context);
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: _tracks.length + 1,
      itemBuilder: (context, index) {
        if (index == _tracks.length) {
          Widget footer;
          if (_loading) {
            footer = const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            );
          } else if (_error != null) {
            footer = TextButton(
              onPressed: _loadMore,
              child: const Text('加载失败，点击重试'),
            );
          } else if (_hasMore) {
            footer = TextButton(
              onPressed: _loadMore,
              child: const Text('加载更多'),
            );
          } else {
            footer = Text(
              _total > 0 ? '已加载全部 $_total 首' : '已加载全部歌曲',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(child: footer),
          );
        }
        final track = _tracks[index];
        return TrackTile(
          track: track,
          onTap: () => _play(index),
          onLongPress: () => showTrackActions(context, ref, track: track),
        );
      },
    );
  }
}

class _ArtistAlbumsTab extends ConsumerWidget {
  const _ArtistAlbumsTab({required this.artistId});

  final int artistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(artistAlbumsProvider(artistId));
    return albums.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('$error', textAlign: TextAlign.center),
        ),
      ),
      data: (items) => items.isEmpty
          ? const Center(child: Text('暂无专辑'))
          : LayoutBuilder(
              builder: (context, constraints) => GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: responsiveGridColumns(
                    constraints.maxWidth - 32,
                    minTileWidth: 110,
                    min: 3,
                    max: 6,
                  ),
                  childAspectRatio: 0.68,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) =>
                    AlbumCard(album: items[index]),
              ),
            ),
    );
  }
}

class _ArtistMvsTab extends ConsumerWidget {
  const _ArtistMvsTab({required this.artistId});

  final int artistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mvsAsync = ref.watch(artistMvsProvider(artistId));
    return mvsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('$error', textAlign: TextAlign.center),
        ),
      ),
      data: (mvs) => mvs.isEmpty
          ? const Center(child: Text('暂无 MV'))
          : ListView.builder(
              itemCount: mvs.length,
              itemBuilder: (context, index) {
                final mv = mvs[index];
                final subtitle = [
                  if (mv.artistName.isNotEmpty) mv.artistName,
                  if (mv.duration > Duration.zero)
                    Formatters.duration(mv.duration),
                  if (mv.playCount > 0) '${Formatters.count(mv.playCount)}播放',
                ].join(' · ');
                return ListTile(
                  leading: CoverImage(
                    url: mv.cover,
                    width: 96,
                    height: 54,
                    radius: 8,
                  ),
                  title: Text(
                    mv.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.play_circle_outline_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          MvPlayerPage(mvId: mv.id, title: mv.name),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _SimilarArtistsTab extends ConsumerWidget {
  const _SimilarArtistsTab({required this.artistId});

  final int artistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artistsAsync = ref.watch(similarArtistsProvider(artistId));
    return artistsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('$error', textAlign: TextAlign.center),
        ),
      ),
      data: (artists) => artists.isEmpty
          ? const Center(child: Text('暂无相似歌手'))
          : ListView.builder(
              itemCount: artists.length,
              itemBuilder: (context, index) {
                final artist = artists[index];
                return ListTile(
                  leading: CoverImage(
                    url: artist.picUrl,
                    size: 48,
                    radius: 24,
                  ),
                  title: Text(artist.name),
                  subtitle: Text('单曲 ${artist.musicSize}'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ArtistPage(
                        artistId: artist.id,
                        artistName: artist.name,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// Square album cover with its title and artist below.
class AlbumCard extends StatelessWidget {
  const AlbumCard({super.key, required this.album});

  final NeteaseAlbumCard album;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              AlbumPage(albumId: album.id, albumName: album.name),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final side = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : 100.0;
              return CoverImage(
                url: album.picUrl,
                width: side,
                height: side,
                radius: 10,
              );
            },
          ),
          const SizedBox(height: 6),
          Text(
            album.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            album.artistName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}
