import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final similarSongsProvider = FutureProvider.family<List<MediaTrack>, int>(
  (ref, songId) =>
      ref.watch(neteaseRepositoryProvider).fetchSimilarSongs(songId),
);

/// 相似歌曲列表（参考 YesPlayMusic Now Playing 的相似歌曲推荐）。
class SimilarSongsPage extends ConsumerWidget {
  const SimilarSongsPage({
    super.key,
    required this.songId,
    required this.songTitle,
  });

  final int songId;
  final String songTitle;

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
    final songs = ref.watch(similarSongsProvider(songId));
    return PlayerScaffold(
      title: Text('相似歌曲 · $songTitle', maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: '刷新',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => ref.invalidate(similarSongsProvider(songId)),
        ),
      ],
      body: songs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  error is BiliApiException ? error.message : '相似歌曲加载失败',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(similarSongsProvider(songId)),
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        ),
        data: (tracks) => tracks.isEmpty
            ? const Center(child: Text('暂无相似歌曲'))
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '根据「$songTitle」推荐 · 共 ${tracks.length} 首',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => _play(context, ref, tracks, 0),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('播放全部'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: tracks.length,
                      itemBuilder: (context, index) {
                        final track = tracks[index];
                        return TrackTile(
                          track: track,
                          showSource: false,
                          onTap: () => _play(context, ref, tracks, index),
                          onLongPress: () =>
                              showTrackActions(context, ref, track: track),
                        );
                      },
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
