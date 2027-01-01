import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/features/discovery/artist_page.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final userDetailProvider = FutureProvider.family<NeteaseUserDetail, int>((
  ref,
  userId,
) {
  return ref.watch(neteaseRepositoryProvider).fetchUserDetail(userId);
});

/// 听歌排行：支持最近一周（`type=1`）与所有时间（`type=0`）切换。
class UserRecordPage extends ConsumerStatefulWidget {
  const UserRecordPage({super.key, required this.userId});

  final int userId;

  @override
  ConsumerState<UserRecordPage> createState() => _UserRecordPageState();
}

class _UserRecordPageState extends ConsumerState<UserRecordPage> {
  /// `true` -> type=1 (weekData)，`false` -> type=0 (allData)。
  bool _week = true;
  List<MediaTrack> _tracks = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tracks = await ref
          .read(neteaseRepositoryProvider)
          .fetchUserPlayRecord(userId: widget.userId, type: _week ? 1 : 0);
      if (!mounted) return;
      setState(() {
        _tracks = tracks;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '听歌排行加载失败';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PlayerScaffold(
      title: const Text('听歌排行'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('最近一周'),
                  selected: _week,
                  onSelected: (_) {
                    if (_week) return;
                    setState(() => _week = true);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('所有时间'),
                  selected: !_week,
                  onSelected: (_) {
                    if (!_week) return;
                    setState(() => _week = false);
                    _load();
                  },
                ),
                const Spacer(),
                if (_tracks.isNotEmpty)
                  IconButton(
                    tooltip: '播放全部',
                    icon: const Icon(Icons.play_circle_outline_rounded),
                    onPressed: () => _play(0),
                  ),
              ],
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _tracks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextButton(onPressed: _load, child: const Text('重试')),
          ],
        ),
      );
    }
    if (_tracks.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('暂无听歌记录')),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _tracks.length,
        itemBuilder: (context, index) {
          final track = _tracks[index];
          return TrackTile(
            track: track,
            leading: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 32,
                  child: Text(
                    '${index + 1}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: index < 3
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                  ),
                ),
                CoverImage(url: track.cover, size: 48, radius: 6),
              ],
            ),
            onTap: () => _play(index),
            onLongPress: () => showTrackActions(context, ref, track: track),
          );
        },
      ),
    );
  }

  Future<void> _play(int index) async {
    if (_tracks.isEmpty) return;
    await ref
        .read(playerStateProvider.notifier)
        .playTracks(_tracks, startIndex: index);
    if (!mounted) return;
    await openPlayerIfEnabled(context, ref);
  }
}

/// 我收藏的歌手列表（网易云关注歌手）。
class SubscribedArtistsPage extends ConsumerStatefulWidget {
  const SubscribedArtistsPage({super.key});

  @override
  ConsumerState<SubscribedArtistsPage> createState() =>
      _SubscribedArtistsPageState();
}

class _SubscribedArtistsPageState extends ConsumerState<SubscribedArtistsPage> {
  List<NeteaseArtistCard> _artists = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final artists = await ref
          .read(neteaseRepositoryProvider)
          .fetchSubscribedArtists();
      if (!mounted) return;
      setState(() {
        _artists = artists;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '收藏歌手加载失败';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PlayerScaffold(
      title: Text('收藏的歌手 (${_artists.length})'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _error != null && _artists.isEmpty
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(child: Text(_error!)),
                        ),
                        Center(
                          child: TextButton(
                            onPressed: _load,
                            child: const Text('重试'),
                          ),
                        ),
                      ],
                    )
                  : _artists.isEmpty
                  ? ListView(
                      children: const [
                        Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: Text('还没有收藏的歌手')),
                        ),
                      ],
                    )
                  : ListView.builder(
                      itemCount: _artists.length,
                      itemBuilder: (context, index) {
                        final artist = _artists[index];
                        return ListTile(
                          leading: CoverImage(
                            url: artist.picUrl,
                            size: 52,
                            radius: 26,
                          ),
                          title: Text(artist.name),
                          subtitle: Text('单曲 ${artist.musicSize}'),
                          trailing: const Icon(Icons.chevron_right_rounded),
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
            ),
    );
  }
}
