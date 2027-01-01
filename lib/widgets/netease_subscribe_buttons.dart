import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/netease_library_controllers.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final playlistSubscribedProvider = FutureProvider.family<bool, int>((
  ref,
  playlistId,
) async {
  final loggedIn = ref.watch(
    neteaseAuthProvider.select((state) => state.isLoggedIn),
  );
  if (!loggedIn) return false;
  return ref
      .watch(neteaseRepositoryProvider)
      .fetchPlaylistSubscribed(playlistId);
});

final subscribedArtistIdsProvider = FutureProvider<Set<int>>((ref) async {
  final loggedIn = ref.watch(
    neteaseAuthProvider.select((state) => state.isLoggedIn),
  );
  if (!loggedIn) return const {};
  return ref.watch(neteaseRepositoryProvider).fetchSubscribedArtistIds();
});

/// Bookmark icon button for collecting/un-collecting a NetEase playlist.
class PlaylistSubscribeButton extends ConsumerStatefulWidget {
  const PlaylistSubscribeButton({super.key, required this.playlistId});

  final int playlistId;

  @override
  ConsumerState<PlaylistSubscribeButton> createState() =>
      _PlaylistSubscribeButtonState();
}

class _PlaylistSubscribeButtonState
    extends ConsumerState<PlaylistSubscribeButton> {
  bool _busy = false;

  Future<void> _toggle(bool current) async {
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast('请先登录网易云账号');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(neteaseRepositoryProvider)
          .subscribePlaylist(widget.playlistId, subscribe: !current);
      ref.invalidate(playlistSubscribedProvider(widget.playlistId));
      ref.invalidate(neteasePlaylistsProvider);
      _toast(!current ? '已收藏歌单' : '已取消收藏歌单');
    } on ApiException catch (error) {
      _toast(error.message);
    } catch (_) {
      _toast('操作失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subscribed = ref
            .watch(playlistSubscribedProvider(widget.playlistId))
            .asData
            ?.value ??
        false;
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: subscribed ? '取消收藏歌单' : '收藏歌单',
      icon: Icon(
        subscribed ? Icons.bookmark_added_rounded : Icons.bookmark_border_rounded,
        color: subscribed ? scheme.primary : null,
      ),
      onPressed: _busy ? null : () => _toggle(subscribed),
    );
  }
}

/// Pill button for following/unfollowing a NetEase artist.
class ArtistSubscribeButton extends ConsumerStatefulWidget {
  const ArtistSubscribeButton({super.key, required this.artistId});

  final int artistId;

  @override
  ConsumerState<ArtistSubscribeButton> createState() =>
      _ArtistSubscribeButtonState();
}

class _ArtistSubscribeButtonState
    extends ConsumerState<ArtistSubscribeButton> {
  bool _busy = false;

  Future<void> _toggle(bool current) async {
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast('请先登录网易云账号');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(neteaseRepositoryProvider)
          .subscribeArtist(widget.artistId, subscribe: !current);
      ref.invalidate(subscribedArtistIdsProvider);
      _toast(!current ? '已收藏歌手' : '已取消收藏歌手');
    } on ApiException catch (error) {
      _toast(error.message);
    } catch (_) {
      _toast('操作失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ids = ref.watch(subscribedArtistIdsProvider).asData?.value ?? const {};
    final subscribed = ids.contains(widget.artistId);
    return FilledButton.tonalIcon(
      onPressed: _busy ? null : () => _toggle(subscribed),
      icon: Icon(
        subscribed ? Icons.check_rounded : Icons.person_add_alt_1_rounded,
        size: 18,
      ),
      label: Text(subscribed ? '已收藏歌手' : '收藏歌手'),
    );
  }
}

final subscribedAlbumIdsProvider = FutureProvider<Set<int>>((ref) async {
  final loggedIn = ref.watch(
    neteaseAuthProvider.select((state) => state.isLoggedIn),
  );
  if (!loggedIn) return const {};
  final albums = await ref
      .watch(neteaseRepositoryProvider)
      .fetchSubscribedAlbums(limit: 1000);
  return {for (final album in albums) album.id};
});

/// Icon button for collecting/un-collecting a NetEase album.
class AlbumSubscribeButton extends ConsumerStatefulWidget {
  const AlbumSubscribeButton({super.key, required this.albumId});

  final int albumId;

  @override
  ConsumerState<AlbumSubscribeButton> createState() =>
      _AlbumSubscribeButtonState();
}

class _AlbumSubscribeButtonState extends ConsumerState<AlbumSubscribeButton> {
  bool _busy = false;

  Future<void> _toggle(bool current) async {
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast('请先登录网易云账号');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(neteaseRepositoryProvider)
          .subscribeAlbum(widget.albumId, subscribe: !current);
      ref.invalidate(subscribedAlbumIdsProvider);
      _toast(!current ? '已收藏专辑' : '已取消收藏专辑');
    } on ApiException catch (error) {
      _toast(error.message);
    } catch (_) {
      _toast('操作失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subscribed = ref
            .watch(subscribedAlbumIdsProvider)
            .asData
            ?.value
            ?.contains(widget.albumId) ??
        false;
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: subscribed ? '取消收藏专辑' : '收藏专辑',
      icon: Icon(
        subscribed ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        color: subscribed ? scheme.primary : null,
      ),
      onPressed: _busy ? null : () => _toggle(subscribed),
    );
  }
}
