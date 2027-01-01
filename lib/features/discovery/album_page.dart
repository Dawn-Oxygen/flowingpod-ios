import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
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

final albumDetailProvider = FutureProvider.family<NeteaseAlbumDetail, int>(
  (ref, albumId) =>
      ref.watch(neteaseRepositoryProvider).fetchAlbumDetail(albumId),
);

/// 专辑详情页：封面信息、播放全部与曲目列表。
class AlbumPage extends ConsumerWidget {
  const AlbumPage({
    super.key,
    required this.albumId,
    required this.albumName,
  });

  final int albumId;
  final String albumName;

  Future<void> _play(
    BuildContext context,
    WidgetRef ref,
    List<MediaTrack> tracks,
    int index,
  ) async {
    await ref
        .read(playerStateProvider.notifier)
        .playTracks(tracks, startIndex: index);
    if (!context.mounted) return;
    await openPlayerIfEnabled(context, ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(albumDetailProvider(albumId));
    return PlayerScaffold(
      title: Text(albumName),
      actions: [
        if (albumId > 0) AlbumSubscribeButton(albumId: albumId),
        detail.maybeWhen(
          data: (data) => data.tracks.isNotEmpty
              ? IconButton(
                  tooltip: '播放全部',
                  icon: const Icon(Icons.play_circle_outline_rounded),
                  onPressed: () => _play(context, ref, data.tracks, 0),
                )
              : const SizedBox.shrink(),
          orElse: () => const SizedBox.shrink(),
        ),
      ],
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$error', textAlign: TextAlign.center),
          ),
        ),
        data: (data) {
          // 专辑接口的曲目有时不带 picUrl，用专辑封面兜底。
          final tracks = [
            for (final track in data.tracks)
              track.cover.isEmpty
                  ? track.copyWith(cover: data.album.picUrl)
                  : track,
          ];
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: tracks.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CoverImage(
                        url: data.album.picUrl,
                        width: 108,
                        height: 108,
                        radius: 12,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              data.album.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(data.album.artistName),
                            if (tracks.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                '${tracks.length} 首歌曲',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }
              final trackIndex = index - 1;
              return TrackTile(
                track: tracks[trackIndex],
                                onTap: () => _play(context, ref, tracks, trackIndex),
                onLongPress: () => showTrackActions(
                  context,
                  ref,
                  track: tracks[trackIndex],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
