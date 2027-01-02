import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/utils/responsive.dart';
import 'package:flowingpod/features/discovery/artist_page.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 新歌速递（最新上线的歌曲）。
final newSongsProvider = FutureProvider<List<MediaTrack>>(
  (ref) => ref.watch(neteaseRepositoryProvider).fetchNewSongs(),
);

/// 新碟上架（最新发行的专辑）。
final newAlbumsProvider = FutureProvider<List<NeteaseAlbumCard>>(
  (ref) => ref.watch(neteaseRepositoryProvider).fetchNewAlbums(),
);

/// 新歌速递 / 新碟上架 页面。
class NewMusicPage extends StatelessWidget {
  const NewMusicPage({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: PlayerScaffold(
      title: const Text('新歌新碟'),
      bottom: const TabBar(
        tabs: [
          Tab(text: '新歌速递'),
          Tab(text: '新碟上架'),
        ],
      ),
      body: const TabBarView(children: [_NewSongsTab(), _NewAlbumsTab()]),
    ),
  );
}

class _NewSongsTab extends ConsumerWidget {
  const _NewSongsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(newSongsProvider);
    return songs.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _ErrorRetry(
        message: '$error',
        onRetry: () => ref.invalidate(newSongsProvider),
      ),
      data: (tracks) {
        if (tracks.isEmpty) return const Center(child: Text('暂无新歌'));
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(newSongsProvider),
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 16),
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
          ),
        );
      },
    );
  }
}

class _NewAlbumsTab extends ConsumerWidget {
  const _NewAlbumsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(newAlbumsProvider);
    return albums.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _ErrorRetry(
        message: '$error',
        onRetry: () => ref.invalidate(newAlbumsProvider),
      ),
      data: (items) {
        if (items.isEmpty) return const Center(child: Text('暂无新碟'));
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(newAlbumsProvider),
          child: LayoutBuilder(
            builder: (context, constraints) => GridView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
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
              itemBuilder: (context, index) => AlbumCard(album: items[index]),
            ),
          ),
        );
      },
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    ),
  );
}
