import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/features/discovery/album_page.dart';
import 'package:flowingpod/features/discovery/artist_page.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/state/settings_controller.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 网易云搜索的类型分类。
enum NeteaseSearchCategory { song, artist, album, playlist }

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
    NeteaseSearchCategory.artist: '歌手',
    NeteaseSearchCategory.album: '专辑',
    NeteaseSearchCategory.playlist: '歌单',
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
      case NeteaseSearchCategory.song:
        return const SizedBox.shrink();
    }
  }
}
