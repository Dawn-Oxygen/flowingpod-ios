import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/netease_library_controllers.dart';
import 'package:flowingpod/widgets/playlist_picker_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Favouriting likes the track in the NetEase cloud 我喜欢的音乐 playlist and
/// then lets the user pick additional NetEase playlists to add it to.
abstract final class FavoriteSheet {
  static const String likedPlaylistName = '我喜欢的音乐';

  static Future<void> show(
    BuildContext context,
    WidgetRef ref, {
    required MediaTrack track,
  }) async {
    if (track.songId <= 0) return;
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast(context, '请先登录网易云账号');
      return;
    }
    try {
      await ref
          .read(cloudLikedSongIdsProvider.notifier)
          .setLike(track.songId, like: true);
    } on ApiException catch (error) {
      if (context.mounted) _toast(context, error.message);
      return;
    } catch (_) {
      if (context.mounted) _toast(context, '收藏失败，请稍后重试');
      return;
    }
    if (!context.mounted) return;

    final playlists = ref.read(neteasePlaylistsProvider).value ?? const [];
    final initial = {
      for (final playlist in playlists)
        if (playlist.isLiked)
          PlaylistSelection(PlaylistSource.netease, '${playlist.id}'),
    };
    final selected = await showPlaylistPickerSheet(
      context,
      ref,
      tracks: [track],
      origin: PlaylistSource.netease,
      initialSelection: initial,
      title: '收藏到歌单',
      subtitle: '已加入「$likedPlaylistName」',
    );
    if (selected == null || !context.mounted) return;

    final error = await applyPlaylistSelections(
      ref,
      [track],
      selected,
      initial: initial,
    );
    if (!context.mounted) return;
    _toast(context, error ?? '已更新收藏');
  }

  /// Player heart button behaviour: unfavourites when already liked, otherwise
  /// runs [show].
  static Future<void> toggle(
    BuildContext context,
    WidgetRef ref, {
    required MediaTrack track,
  }) async {
    if (!ref.read(trackFavouredProvider(track))) {
      await show(context, ref, track: track);
      return;
    }
    await unfavourite(context, ref, track: track);
  }

  static Future<void> unfavourite(
    BuildContext context,
    WidgetRef ref, {
    required MediaTrack track,
  }) async {
    if (track.songId <= 0) return;
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast(context, '请先登录网易云账号');
      return;
    }
    try {
      await ref
          .read(cloudLikedSongIdsProvider.notifier)
          .setLike(track.songId, like: false);
    } on ApiException catch (error) {
      if (context.mounted) _toast(context, error.message);
      return;
    } catch (_) {
      if (context.mounted) _toast(context, '取消收藏失败，请稍后重试');
      return;
    }
    if (!context.mounted) return;
    _toast(context, '已取消收藏');
  }

  static void _toast(BuildContext context, String message) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
}
