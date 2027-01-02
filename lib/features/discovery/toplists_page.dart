import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/core/utils/responsive.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 网易云官方榜单（飙升榜、新歌榜、热歌榜等）。
final toplistsProvider = FutureProvider<List<NeteasePlaylist>>(
  (ref) => ref.watch(neteaseRepositoryProvider).fetchToplists(),
);

class ToplistsPage extends ConsumerWidget {
  const ToplistsPage({super.key});

  void _openPlaylist(BuildContext context, NeteasePlaylist playlist) {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final toplists = ref.watch(toplistsProvider);
    return PlayerScaffold(
      title: const Text('排行榜'),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(toplistsProvider),
        child: toplists.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(child: Text('$error', textAlign: TextAlign.center)),
              ),
            ],
          ),
          data: (items) => LayoutBuilder(
            builder: (context, constraints) => GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: responsiveGridColumns(
                  constraints.maxWidth - 32,
                  minTileWidth: 300,
                  min: 2,
                  max: 4,
                ),
                childAspectRatio: 3.1,
                mainAxisSpacing: 10,
                crossAxisSpacing: 12,
              ),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final playlist = items[index];
                return Material(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _openPlaylist(context, playlist),
                    child: Row(
                      children: [
                        CoverImage(
                          url: playlist.coverUrl,
                          width: 58,
                          height: 58,
                          radius: 10,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            playlist.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
