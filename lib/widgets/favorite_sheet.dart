import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/local_playlist.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/state/local_playlists_controller.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/netease_library_controllers.dart';
import 'package:flowingpod/widgets/playlist_picker_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Favouriting stores the track in 我喜欢的音乐 (locally and on the NetEase
/// cloud when signed in) and then lets the user pick additional playlists.
abstract final class FavoriteSheet {
  static Future<void> show(
    BuildContext context,
    WidgetRef ref, {
    required MediaTrack track,
  }) async {
    await ref
        .read(localPlaylistsProvider.notifier)
        .addTracks(LocalPlaylist.likedId, [track]);
    var cloudError = false;
    if (ref.read(neteaseAuthProvider).isLoggedIn) {
      try {
        await ref
            .read(cloudLikedSongIdsProvider.notifier)
            .setLike(track.songId, like: true);
      } catch (_) {
        cloudError = true;
      }
    }
    if (!context.mounted) return;

    final initial = {
      for (final playlist in ref.read(localPlaylistsProvider))
        if (playlist.tracks.any((item) => item.id == track.id))
          PlaylistSelection(PlaylistSource.local, playlist.id),
    };
    final selected = await showPlaylistPickerSheet(
      context,
      ref,
      tracks: [track],
      origin: PlaylistSource.netease,
      initialSelection: initial,
      title: '收藏到歌单',
      subtitle: cloudError
          ? '已加入本机「${LocalPlaylist.likedName}」（云端同步失败）'
          : '已加入「${LocalPlaylist.likedName}」',
    );
    if (selected == null || !context.mounted) return;

    final error = await applyPlaylistSelections(
      ref,
      [track],
      selected,
      initial: initial,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? '已更新收藏'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// Player heart button behaviour: unfavourites when already liked, otherwise
  /// runs [show]. Unliking also drops the track from the local liked list so the
  /// local-first indicator turns off immediately.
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
    await ref
        .read(localPlaylistsProvider.notifier)
        .removeTracks(LocalPlaylist.likedId, [track]);

    var failed = false;
    if (ref.read(neteaseAuthProvider).isLoggedIn && track.songId > 0) {
      try {
        await ref
            .read(cloudLikedSongIdsProvider.notifier)
            .setLike(track.songId, like: false);
      } on ApiException {
        failed = true;
      } catch (_) {
        failed = true;
      }
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(failed ? '已取消本地收藏（云端取消失败）' : '已取消收藏'),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}
