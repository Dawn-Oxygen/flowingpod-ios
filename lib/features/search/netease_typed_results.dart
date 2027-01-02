import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/netease_mv.dart';
import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/features/discovery/album_page.dart';
import 'package:flowingpod/features/discovery/artist_page.dart';
import 'package:flowingpod/features/discovery/mv_player_page.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/state/settings_controller.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 网易云搜索的类型分类。
enum NeteaseSearchCategory { song, all, lyric, artist, album, playlist, video }

final _allSongsSearchProvider =
    FutureProvider.family<List<MediaTrack>, String>((ref, keyword) async {
      final includeAccount = ref.watch(neteaseSearchAccountProvider);
      final result = await ref
          .watch(neteaseRepositoryProvider)
          .searchSongs(
            keyword: keyword,
            includeAccount: includeAccount,
          );
      return result.items.take(6).toList();
    });

final _artistSearchProvider =
    FutureProvider.family<List<NeteaseArtistCard>, String>((ref, keyword) {
      final includeAccount = ref.watch(neteaseSearchAccountProvider);
      return ref
          .watch(neteaseRepositoryProvider)
          .searchArtists(keyword, includeAccount: includeAccount);
    });

final _albumSearchProvider =
    FutureProvider.family<List<NeteaseAlbumCard>, String>((ref, keyword) {
      final includeAccount = ref.watch(neteaseSearchAccountProvider);
      return ref
          .watch(neteaseRepositoryProvider)
          .searchAlbums(keyword, includeAccount: includeAccount);
    });

final _playlistSearchProvider =
    FutureProvider.family<List<NeteasePlaylist>, String>((ref, keyword) {
      final includeAccount = ref.watch(neteaseSearchAccountProvider);
      return ref
          .watch(neteaseRepositoryProvider)
          .searchPlaylists(keyword, includeAccount: includeAccount);
    });

final _mvSearchProvider =
    FutureProvider.family<List<NeteaseMv>, String>((ref, keyword) {
      final includeAccount = ref.watch(neteaseSearchAccountProvider);
      return ref
          .watch(neteaseRepositoryProvider)
          .searchMvs(keyword, includeAccount: includeAccount);
    });

final _lyricSearchProvider =
    FutureProvider.family<List<NeteaseLyricSearchItem>, String>((
      ref,
      keyword,
    ) {
      final includeAccount = ref.watch(neteaseSearchAccountProvider);
      return ref
          .watch(neteaseRepositoryProvider)
          .searchLyrics(keyword, includeAccount: includeAccount);
    });

/// 分类选择条，仅网易云搜索结果下展示。
class NeteaseCategoryBar extends StatelessWidget {
  const NeteaseCategoryBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final NeteaseSearchCategory selected;
  final ValueChanged<NeteaseSearchCategory> onSelected;

  static const _labels = {
    NeteaseSearchCategory.song: '单曲',
    NeteaseSearchCategory.all: '综合',
    NeteaseSearchCategory.lyric: '歌词',
    NeteaseSearchCategory.artist: '歌手',
    NeteaseSearchCategory.album: '专辑',
    NeteaseSearchCategory.playlist: '歌单',
    NeteaseSearchCategory.video: '视频',
  };

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          for (final entry in _labels.entries) ...[
            ChoiceChip(
              label: Text(entry.value),
              selected: selected == entry.key,
              onSelected: (_) => onSelected(entry.key),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

/// 歌手 / 专辑 / 歌单 分类的搜索结果列表。
class NeteaseTypedResults extends ConsumerWidget {
  const NeteaseTypedResults({
    super.key,
    required this.category,
    required this.keyword,
  });

  final NeteaseSearchCategory category;
  final String keyword;

  Widget _buildList<T>(
    BuildContext context,
    AsyncValue<List<T>> async,
    Widget Function(T item) builder,
  ) {
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('$error', textAlign: TextAlign.center),
        ),
      ),
      data: (items) => items.isEmpty
          ? const Center(child: Text('没有找到相关内容'))
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) => builder(items[index]),
            ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    switch (category) {
      case NeteaseSearchCategory.all:
        return _AllSearchResults(keyword: keyword);
      case NeteaseSearchCategory.lyric:
        return _LyricSearchResults(keyword: keyword);
      case NeteaseSearchCategory.artist:
        return _buildList<NeteaseArtistCard>(
          context,
          ref.watch(_artistSearchProvider(keyword)),
          (artist) => ListTile(
            leading: CoverImage(url: artist.picUrl, size: 52, radius: 26),
            title: Text(
              artist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text('单曲 ${artist.musicSize} · 专辑 ${artist.albumSize}'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ArtistPage(
                  artistId: artist.id,
                  artistName: artist.name,
                ),
              ),
            ),
          ),
        );
      case NeteaseSearchCategory.album:
        return _buildList<NeteaseAlbumCard>(
          context,
          ref.watch(_albumSearchProvider(keyword)),
          (album) => ListTile(
            leading: CoverImage(url: album.picUrl, size: 52),
            title: Text(
              album.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(album.artistName),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    AlbumPage(albumId: album.id, albumName: album.name),
              ),
            ),
          ),
        );
      case NeteaseSearchCategory.playlist:
        return _buildList<NeteasePlaylist>(
          context,
          ref.watch(_playlistSearchProvider(keyword)),
          (playlist) => ListTile(
            leading: CoverImage(url: playlist.coverUrl, size: 52),
            title: Text(
              playlist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text('共 ${playlist.trackCount} 首'),
            onTap: () => Navigator.of(context).push(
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
            ),
          ),
        );
      case NeteaseSearchCategory.video:
        return _buildList<NeteaseMv>(
          context,
          ref.watch(_mvSearchProvider(keyword)),
          (mv) {
            final subtitle = [
              if (mv.artistName.isNotEmpty) mv.artistName,
              if (mv.duration > Duration.zero) Formatters.duration(mv.duration),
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
                  builder: (_) => MvPlayerPage(mvId: mv.id, title: mv.name),
                ),
              ),
            );
          },
        );
      case NeteaseSearchCategory.song:
        return const SizedBox.shrink();
    }
  }
}

/// 歌词搜索结果：每行展示歌曲信息与命中的歌词片段。
class _LyricSearchResults extends ConsumerWidget {
  const _LyricSearchResults({required this.keyword});

  final String keyword;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(_lyricSearchProvider(keyword));
    final theme = Theme.of(context);
    return results.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('$error', textAlign: TextAlign.center),
        ),
      ),
      data: (items) => items.isEmpty
          ? const Center(child: Text('没有找到相关歌词'))
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return ListTile(
                  leading: CoverImage(
                    url: item.track.cover,
                    size: 48,
                    radius: 6,
                  ),
                  title: Text(
                    item.track.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (item.lyric.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            item.lyric,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  trailing: const Icon(Icons.play_circle_outline_rounded),
                  onTap: () async {
                    await ref
                        .read(playerStateProvider.notifier)
                        .playTrack(item.track);
                    if (!context.mounted) return;
                    await openPlayerIfEnabled(context, ref);
                  },
                  onLongPress: () =>
                      showTrackActions(context, ref, track: item.track),
                );
              },
            ),
    );
  }
}

class _AllSearchResults extends ConsumerWidget {
  const _AllSearchResults({required this.keyword});

  final String keyword;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (keyword.isEmpty) {
      return const Center(child: Text('输入关键词开始搜索'));
    }
    final songs = ref.watch(_allSongsSearchProvider(keyword));
    final artists = ref.watch(_artistSearchProvider(keyword));
    final albums = ref.watch(_albumSearchProvider(keyword));
    final playlists = ref.watch(_playlistSearchProvider(keyword));

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _sectionTitle(context, '歌手'),
        ...artists.maybeWhen(
          data: (list) => [
            for (final artist in list.take(4))
              ListTile(
                leading: CoverImage(
                  url: artist.picUrl,
                  size: 48,
                  radius: 24,
                ),
                title: Text(artist.name, maxLines: 1),
                subtitle: Text('单曲 ${artist.musicSize}'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ArtistPage(
                      artistId: artist.id,
                      artistName: artist.name,
                    ),
                  ),
                ),
              ),
          ],
          orElse: () => [if (artists.isLoading) const _CompactLoading()],
        ),
        _sectionTitle(context, '单曲'),
        ...songs.maybeWhen(
          data: (list) => [
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text('暂无相关单曲'),
              ),
            for (final track in list)
              TrackTile(
                track: track,
                onTap: () => ref
                    .read(playerStateProvider.notifier)
                    .playTrack(track),
              ),
          ],
          orElse: () => [if (songs.isLoading) const _CompactLoading()],
        ),
        _sectionTitle(context, '专辑'),
        ...albums.maybeWhen(
          data: (list) => [
            for (final album in list.take(4))
              ListTile(
                leading: CoverImage(url: album.picUrl, size: 48, radius: 6),
                title: Text(album.name, maxLines: 1),
                subtitle: Text(album.artistName, maxLines: 1),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        AlbumPage(albumId: album.id, albumName: album.name),
                  ),
                ),
              ),
          ],
          orElse: () => [if (albums.isLoading) const _CompactLoading()],
        ),
        _sectionTitle(context, '歌单'),
        ...playlists.maybeWhen(
          data: (list) => [
            for (final playlist in list.take(4))
              ListTile(
                leading: CoverImage(
                  url: playlist.coverUrl,
                  size: 48,
                  radius: 6,
                ),
                title: Text(playlist.name, maxLines: 1),
                subtitle: Text('共 ${playlist.trackCount} 首'),
                onTap: () => Navigator.of(context).push(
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
                ),
              ),
          ],
          orElse: () => [
            if (playlists.isLoading) const _CompactLoading(),
          ],
        ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

class _CompactLoading extends StatelessWidget {
  const _CompactLoading();

  @override
  Widget build(BuildContext context) => const Padding(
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
