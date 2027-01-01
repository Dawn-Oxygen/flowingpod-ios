import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/features/login/netease_login_page.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 每日推荐歌单列表，未登录时为空。
final dailyRecommendPlaylistsProvider =
    FutureProvider<List<NeteasePlaylist>>((ref) async {
      final loggedIn = ref.watch(
        neteaseAuthProvider.select((state) => state.isLoggedIn),
      );
      if (!loggedIn) return const [];
      return ref
          .watch(neteaseRepositoryProvider)
          .fetchDailyRecommendPlaylists();
    });

/// 每日推荐歌曲列表，需要登录。
final dailyRecommendSongsProvider = FutureProvider<List<MediaTrack>>((ref) async {
  final loggedIn = ref.watch(
    neteaseAuthProvider.select((state) => state.isLoggedIn),
  );
  if (!loggedIn) return const [];
  return ref.watch(neteaseRepositoryProvider).fetchDailyRecommendSongs();
});

/// 网易云每日推荐：上方每日推荐歌单，下方当日推荐歌曲。
class DailyRecommendPage extends ConsumerWidget {
  const DailyRecommendPage({super.key});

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
    final isLoggedIn = ref.watch(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
    );
    final playlists = ref.watch(dailyRecommendPlaylistsProvider);
    final songs = ref.watch(dailyRecommendSongsProvider);

    return PlayerScaffold(
      title: const Text('每日推荐'),
      actions: [
        IconButton(
          tooltip: '刷新',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () {
            ref.invalidate(dailyRecommendPlaylistsProvider);
            ref.invalidate(dailyRecommendSongsProvider);
          },
        ),
      ],
      body: !isLoggedIn
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('登录网易云账号后即可获取每日推荐'),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const NeteaseLoginPage(),
                        ),
                      ),
                      child: const Text('去登录'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(dailyRecommendPlaylistsProvider);
                ref.invalidate(dailyRecommendSongsProvider);
              },
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  playlists.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (items) => items.isEmpty
                        ? const SizedBox.shrink()
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                                child: Text(
                                  '每日歌单',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              SizedBox(
                                height: 208,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  itemCount: items.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 12),
                                  itemBuilder: (context, index) {
                                    final p = items[index];
                                    return SizedBox(
                                      width: 132,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          GestureDetector(
                                            onTap: () =>
                                                _openPlaylist(context, p),
                                            child: CoverImage(
                                              url: p.coverUrl,
                                              width: 132,
                                              height: 132,
                                              radius: 12,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            p.name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '今日歌曲',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        songs.maybeWhen(
                          data: (list) => list.isNotEmpty
                              ? TextButton.icon(
                                  onPressed: () =>
                                      _play(context, ref, list, 0),
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 20,
                                  ),
                                  label: const Text('播放全部'),
                                )
                              : const SizedBox.shrink(),
                          orElse: () => const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                  songs.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (error, _) => Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('$error', textAlign: TextAlign.center),
                    ),
                    data: (tracks) => tracks.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('今日推荐暂无歌曲'),
                          )
                        : Column(
                            children: [
                              for (var i = 0; i < tracks.length; i++)
                                TrackTile(
                                  key: ValueKey(tracks[i].id),
                                  track: tracks[i],
                                  onTap: () =>
                                      _play(context, ref, tracks, i),
                                  onLongPress: () => showTrackActions(
                                    context,
                                    ref,
                                    track: tracks[i],
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}
