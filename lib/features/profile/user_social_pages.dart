import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/core/models/netease_user.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/utils/image_url.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/features/messages/chat_page.dart';
import 'package:flowingpod/features/moments/moments_page.dart';
import 'package:flowingpod/features/profile/user_assets_pages.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 用户的关注列表或粉丝列表。
class FollowListPage extends ConsumerStatefulWidget {
  const FollowListPage({
    super.key,
    required this.userId,
    required this.followers,
  });

  final int userId;

  /// `false` 关注列表，`true` 粉丝列表。
  final bool followers;

  @override
  ConsumerState<FollowListPage> createState() => _FollowListPageState();
}

class _FollowListPageState extends ConsumerState<FollowListPage> {
  List<NeteaseUser> _users = const [];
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
      final repo = ref.read(neteaseRepositoryProvider);
      final list = widget.followers
          ? await repo.fetchUserFolloweds(userId: widget.userId)
          : await repo.fetchUserFollows(userId: widget.userId);
      if (!mounted) return;
      setState(() {
        _users = list;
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
          _error = '加载失败';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PlayerScaffold(
      title: Text(widget.followers ? '粉丝' : '关注'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _error != null && _users.isEmpty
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
                  : _users.isEmpty
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(
                            child: Text(
                              widget.followers ? '暂无粉丝' : '还没有关注任何人',
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      itemCount: _users.length,
                      itemBuilder: (context, index) {
                        final user = _users[index];
                        return ListTile(
                          leading: user.avatarUrl.isEmpty
                              ? CircleAvatar(child: Text(user.nickname[0]))
                              : CircleAvatar(
                                  backgroundImage: NetworkImage(
                                    user.avatarUrl,
                                    headers: ImageUrl.headers,
                                  ),
                                ),
                          title: Text(
                            user.nickname,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: user.signature.isEmpty
                              ? null
                              : Text(
                                  user.signature,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => UserProfilePage(
                                userId: user.userId,
                                nickname: user.nickname,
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

/// 他人（或本人）用户主页：资料、关注/取关、发私信、公开歌单与听歌排行。
class UserProfilePage extends ConsumerStatefulWidget {
  const UserProfilePage({super.key, required this.userId, this.nickname = ''});

  final int userId;
  final String nickname;

  @override
  ConsumerState<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends ConsumerState<UserProfilePage> {
  bool? _followOverride;
  bool _busyFollow = false;

  Future<void> _toggleFollow() async {
    if (_busyFollow) return;
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast('请先登录网易云账号');
      return;
    }
    final detail = ref.read(userDetailProvider(widget.userId)).value;
    final current = _followOverride ?? detail?.followed ?? false;
    setState(() {
      _busyFollow = true;
      _followOverride = !current;
    });
    try {
      await ref
          .read(neteaseRepositoryProvider)
          .followUser(widget.userId, follow: !current);
      ref.invalidate(userDetailProvider(widget.userId));
      _toast(!current ? '已关注' : '已取消关注');
    } on ApiException catch (error) {
      if (mounted) setState(() => _followOverride = current);
      _toast(error.message);
    } catch (_) {
      if (mounted) setState(() => _followOverride = current);
      _toast('操作失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busyFollow = false);
    }
  }

  void _openChat() {
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast('请先登录网易云账号');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(
          peerUserId: widget.userId,
          peerName: widget.nickname.isEmpty ? '对方' : widget.nickname,
        ),
      ),
    );
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(userDetailProvider(widget.userId));
    final myUserId = ref.watch(
      neteaseAuthProvider.select((state) => state.user?.userId),
    );
    final isSelf = myUserId == widget.userId;
    final followed =
        _followOverride ??
        detailAsync.value?.followed ??
        false;

    return PlayerScaffold(
      title: Text(
        widget.nickname.isEmpty ? '用户主页' : widget.nickname,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      body: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            detailAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: Text('$error'),
              ),
              data: (detail) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CoverImage(
                          url: detail.avatarUrl,
                          size: 64,
                          radius: 32,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                detail.nickname,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (detail.signature.isNotEmpty)
                                Text(
                                  detail.signature,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 16,
                                children: [
                                  InkWell(
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => FollowListPage(
                                          userId: widget.userId,
                                          followers: false,
                                        ),
                                      ),
                                    ),
                                    child: Text('关注 ${detail.follows}'),
                                  ),
                                  InkWell(
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => FollowListPage(
                                          userId: widget.userId,
                                          followers: true,
                                        ),
                                      ),
                                    ),
                                    child: Text('粉丝 ${detail.followeds}'),
                                  ),
                                  InkWell(
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => MomentsPage(
                                          userId: widget.userId,
                                          title: widget.nickname.isEmpty
                                              ? 'TA 的动态'
                                              : '${widget.nickname} 的动态',
                                        ),
                                      ),
                                    ),
                                    child: Text('动态 ${detail.eventCount}'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (!isSelf) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: followed
                                ? OutlinedButton.icon(
                                    onPressed: _busyFollow
                                        ? null
                                        : () => _toggleFollow(),
                                    icon: const Icon(Icons.check_rounded),
                                    label: const Text('已关注'),
                                  )
                                : FilledButton.icon(
                                    onPressed: _busyFollow
                                        ? null
                                        : () => _toggleFollow(),
                                    icon: const Icon(Icons.add_rounded),
                                    label: const Text('关注'),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _openChat,
                              icon: const Icon(Icons.mail_outline_rounded),
                              label: const Text('发私信'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const TabBar(
              tabs: [
                Tab(text: 'TA 的歌单'),
                Tab(text: '听歌排行'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _UserPlaylistsTab(userId: widget.userId),
                  _UserTopSongsTab(userId: widget.userId),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final userPublicPlaylistsProvider =
    FutureProvider.family<List<NeteasePlaylist>, int>(
      (ref, userId) => ref
          .watch(neteaseRepositoryProvider)
          .fetchPublicUserPlaylists(userId),
    );

final userWeekRecordProvider = FutureProvider.family<List<MediaTrack>, int>(
  (ref, userId) => ref
      .watch(neteaseRepositoryProvider)
      .fetchUserPlayRecord(userId: userId, type: 1),
);

class _UserPlaylistsTab extends ConsumerWidget {
  const _UserPlaylistsTab({required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistsAsync = ref.watch(userPublicPlaylistsProvider(userId));
    return playlistsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('歌单加载失败：$error'),
        ),
      ),
      data: (playlists) {
        if (playlists.isEmpty) {
          return const Center(child: Text('暂无公开歌单'));
        }
        return ListView.builder(
          itemCount: playlists.length,
          itemBuilder: (context, index) {
            final playlist = playlists[index];
            return ListTile(
              leading: CoverImage(
                url: playlist.coverUrl,
                size: 48,
                radius: 8,
              ),
              title: Text(
                playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text('${playlist.trackCount} 首'),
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
            );
          },
        );
      },
    );
  }
}

class _UserTopSongsTab extends ConsumerWidget {
  const _UserTopSongsTab({required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracksAsync = ref.watch(userWeekRecordProvider(userId));
    return tracksAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('加载失败：$error')),
      data: (tracks) {
        if (tracks.isEmpty) {
          return const Center(child: Text('暂无听歌排行（仅本人或公开可见）'));
        }
        return ListView.builder(
          itemCount: tracks.length,
          itemBuilder: (context, index) => TrackTile(
            track: tracks[index],
            leading: SizedBox(
              width: 36,
              child: Text(
                '${index + 1}',
                textAlign: TextAlign.center,
              ),
            ),
            onTap: () => ref
                .read(playerStateProvider.notifier)
                .playTracks(tracks, startIndex: index),
          ),
        );
      },
    );
  }
}
