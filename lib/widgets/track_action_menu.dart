import 'dart:io';

import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/utils/system_share.dart';
import 'package:flowingpod/features/discovery/album_page.dart';
import 'package:flowingpod/features/discovery/artist_page.dart';
import 'package:flowingpod/features/discovery/comments_page.dart';
import 'package:flowingpod/features/discovery/similar_songs_page.dart';
import 'package:flowingpod/features/moments/moments_page.dart';
import 'package:flowingpod/features/player/lyric_poster_page.dart';
import 'package:flowingpod/state/heart_mode_controller.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/netease_library_controllers.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/favorite_sheet.dart';
import 'package:flowingpod/widgets/playlist_picker_sheet.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Entries the long-press menu can return.
enum TrackAction {
  playNext,
  favorite,
  unfavorite,
  delete,
  openArtist,
  openAlbum,
  viewComments,
  similarSongs,
  dislikeTrack,
  addToPlaylist,
  share,
  shareFile,
  shareToEvent,
  lyricPoster,
  heartMode,
}

/// Shows the long-press menu for [track] and runs the chosen action.
///
/// Every list of playable items — recent plays, search results and history —
/// shares this menu, so the actions stay identical everywhere.
///
/// Unless [showFavorite] is false, the menu carries a favourite entry that
/// reads 收藏 or 取消收藏 depending on whether the track is already stored, and
/// stores or drops it accordingly. Lists that can only remove — the favourites
/// themselves — pass `false` and offer [deleteLabel] instead. That removal
/// entry is performed by [onDelete], which also owns any confirmation.
Future<void> showTrackActions(
  BuildContext context,
  WidgetRef ref, {
  required MediaTrack track,
  bool showFavorite = true,
  String? deleteLabel,
  Future<void> Function()? onDelete,
}) async {
  assert(
    deleteLabel == null || onDelete != null,
    'a delete entry needs the callback that performs it',
  );
  final action = await showModalBottomSheet<TrackAction>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _TrackActionSheet(
      track: track,
      showFavorite: showFavorite,
      deleteLabel: deleteLabel,
    ),
  );
  if (action == null || !context.mounted) return;

  switch (action) {
    case TrackAction.playNext:
      final queued = await ref
          .read(playerStateProvider.notifier)
          .addToNext(track);
      if (!context.mounted) return;
      _toast(context, queued ? '已添加到下一首播放' : '该歌曲正在播放');
    case TrackAction.favorite:
      await _addFavorite(context, ref, track);
    case TrackAction.unfavorite:
      await _removeFavorite(context, ref, track);
    case TrackAction.delete:
      await onDelete?.call();
    case TrackAction.openArtist:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ArtistPage(
            artistId: track.artistId,
            artistName: track.artist.split(' / ').first,
          ),
        ),
      );
    case TrackAction.openAlbum:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AlbumPage(
            albumId: track.albumId,
            albumName: track.albumName.isEmpty ? track.title : track.albumName,
          ),
        ),
      );
    case TrackAction.viewComments:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CommentsPage(
            title: track.displayTitle,
            type: CommentResourceType.song,
            resourceId: track.songId,
          ),
        ),
      );
    case TrackAction.similarSongs:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SimilarSongsPage(
            songId: track.songId,
            songTitle: track.displayTitle,
          ),
        ),
      );
    case TrackAction.dislikeTrack:
      await _dislikeTrack(context, ref, track);
    case TrackAction.addToPlaylist:
      if (!ref.read(neteaseAuthProvider).isLoggedIn) {
        _toast(context, '请先登录网易云账号');
        return;
      }
      final selection = await showPlaylistPickerSheet(
        context,
        ref,
        tracks: [track],
        origin: PlaylistSource.netease,
        title: '添加到歌单',
      );
      if (selection == null || selection.isEmpty || !context.mounted) return;
      final error = await applyPlaylistSelections(ref, [track], selection);
      if (context.mounted) {
        _toast(context, error ?? '已添加到 ${selection.length} 个歌单');
      }
    case TrackAction.share:
      await _shareTrack(context, ref, track);
    case TrackAction.shareFile:
      await _shareLocalFile(context, ref, track);
    case TrackAction.shareToEvent:
      await _shareToEvent(context, ref, track);
    case TrackAction.lyricPoster:
      await openLyricPoster(context, ref, track: track);
    case TrackAction.heartMode:
      try {
        final count = await ref
            .read(heartModeProvider.notifier)
            .enable(seed: track);
        if (context.mounted) {
          _toast(context, '已开启心动模式（共 $count 首，含相似推荐）');
        }
      } on ApiException catch (error) {
        if (context.mounted) _toast(context, error.message);
      } catch (_) {
        if (context.mounted) _toast(context, '心动模式开启失败，请稍后重试');
      }
  }
}

Future<void> _shareTrack(
  BuildContext context,
  WidgetRef ref,
  MediaTrack track,
) async {
  final url = 'https://music.163.com/song?id=${track.songId}';
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.copy_rounded),
            title: const Text('复制歌曲链接'),
            onTap: () => Navigator.of(sheetContext).pop('copy'),
          ),
          ListTile(
            leading: const Icon(Icons.ios_share_rounded),
            title: const Text('系统分享'),
            onTap: () => Navigator.of(sheetContext).pop('system'),
          ),
          ListTile(
            leading: const Icon(Icons.open_in_browser_rounded),
            title: const Text('在浏览器中打开'),
            onTap: () => Navigator.of(sheetContext).pop('open'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || choice == null) return;
  if (choice == 'copy') {
    await Clipboard.setData(
      ClipboardData(text: '${track.displayTitle} - ${track.artist}\n$url'),
    );
    if (context.mounted) _toast(context, '已复制歌曲链接');
    return;
  }
  if (choice == 'system') {
    try {
      await ref
          .read(systemShareProvider)
          .shareText(
            '${track.displayTitle} - ${track.artist}\n$url',
            subject: track.displayTitle,
            origin: shareOriginOf(context),
          );
    } catch (_) {
      if (context.mounted) _toast(context, '无法调起系统分享');
    }
    return;
  }
  try {
    final launched = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) _toast(context, '无法打开链接：$url');
  } catch (_) {
    if (context.mounted) _toast(context, '无法打开链接：$url');
  }
}

/// 通过系统分享面板发送已下载的本地音频文件。
Future<void> _shareLocalFile(
  BuildContext context,
  WidgetRef ref,
  MediaTrack track,
) async {
  final path = track.localFilePath;
  if (path == null || path.isEmpty) return;
  // 同步检查存在性，避免在测试的 FakeAsync 里等待真实文件 IO。
  if (!File(path).existsSync()) {
    _toast(context, '文件不存在，可能已被删除');
    return;
  }
  try {
    await ref
        .read(systemShareProvider)
        .shareFile(
          path,
          text: '${track.displayTitle} - ${track.artist}',
          subject: track.displayTitle,
          origin: shareOriginOf(context),
        );
  } catch (_) {
    if (context.mounted) _toast(context, '无法调起系统分享');
  }
}

/// Shares [track] to the friends moments feed with an optional message.
Future<void> _shareToEvent(
  BuildContext context,
  WidgetRef ref,
  MediaTrack track,
) async {
  if (!ref.read(neteaseAuthProvider).isLoggedIn) {
    _toast(context, '请先登录网易云账号');
    return;
  }
  final message = await showMomentComposerDialog(
    context,
    title: '分享到动态',
    hint: '说说你此刻的想法…',
    confirmLabel: '分享',
  );
  if (message == null || !context.mounted) return;
  try {
    await ref
        .read(neteaseRepositoryProvider)
        .shareTrackToEvent(track, message: message);
    if (context.mounted) _toast(context, '已分享到动态');
  } on ApiException catch (error) {
    if (context.mounted) _toast(context, error.message);
  } catch (_) {
    if (context.mounted) _toast(context, '分享失败，请稍后重试');
  }
}

/// 减少推荐（私人 FM 垃圾桶接口）；若正播放该曲则顺手切下一首。
Future<void> _dislikeTrack(
  BuildContext context,
  WidgetRef ref,
  MediaTrack track,
) async {
  if (!ref.read(neteaseAuthProvider).isLoggedIn) {
    _toast(context, '请先登录网易云账号');
    return;
  }
  try {
    await ref.read(neteaseRepositoryProvider).trashPersonalFm(track.songId);
    final playingId = ref.read(playerStateProvider).currentTrack?.songId;
    final isCurrent = playingId != null && playingId == track.songId;
    if (isCurrent) {
      await ref.read(playerStateProvider.notifier).next();
    }
    if (!context.mounted) return;
    _toast(context, isCurrent ? '已减少此类推荐，切到下一首' : '已减少此类歌曲推荐');
  } on ApiException catch (error) {
    if (context.mounted) _toast(context, error.message);
  } catch (_) {
    if (context.mounted) _toast(context, '操作失败，请稍后重试');
  }
}

/// Stores [track] in 我喜欢的音乐 and opens the playlist picker.
Future<void> _addFavorite(
  BuildContext context,
  WidgetRef ref,
  MediaTrack track,
) async {
  if (!track.canFavorite) return;
  await FavoriteSheet.show(context, ref, track: track);
}

/// Drops [track] from 我喜欢的音乐 and, when signed in, from NetEase likes.
Future<void> _removeFavorite(
  BuildContext context,
  WidgetRef ref,
  MediaTrack track,
) =>
    FavoriteSheet.unfavourite(context, ref, track: track);

void _toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );

class _TrackActionSheet extends ConsumerWidget {
  const _TrackActionSheet({
    required this.track,
    this.showFavorite = true,
    this.deleteLabel,
  });

  final MediaTrack track;
  final bool showFavorite;
  final String? deleteLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only the lists that offer 收藏 need to know whether it is stored already.
    final favoured = showFavorite && ref.watch(trackFavouredProvider(track));
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: Text(
                track.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.playlist_play_rounded),
              title: const Text('添加到下一首播放'),
              onTap: () => Navigator.of(context).pop(TrackAction.playNext),
            ),
            if (showFavorite)
              ListTile(
                leading: Icon(
                  favoured
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                ),
                title: Text(favoured ? '取消收藏' : '收藏'),
                onTap: () => Navigator.of(
                  context,
                ).pop(favoured ? TrackAction.unfavorite : TrackAction.favorite),
              ),
            if (deleteLabel != null)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: Text(deleteLabel!),
                onTap: () => Navigator.of(context).pop(TrackAction.delete),
              ),
            if (track.artistId > 0)
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('查看歌手'),
                onTap: () => Navigator.of(context).pop(TrackAction.openArtist),
              ),
            if (track.albumId > 0)
              ListTile(
                leading: const Icon(Icons.album_outlined),
                title: const Text('查看专辑'),
                onTap: () => Navigator.of(context).pop(TrackAction.openAlbum),
              ),
          if (track.songId > 0)
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('添加到歌单'),
              onTap: () => Navigator.of(context).pop(TrackAction.addToPlaylist),
            ),
          if (track.songId > 0) ...[
            ListTile(
              leading: const Icon(Icons.bolt_rounded),
              title: const Text('心动模式'),
              onTap: () => Navigator.of(context).pop(TrackAction.heartMode),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('分享歌曲'),
              onTap: () => Navigator.of(context).pop(TrackAction.share),
            ),
            ListTile(
              leading: const Icon(Icons.send_rounded),
              title: const Text('分享到动态'),
              onTap: () => Navigator.of(context).pop(TrackAction.shareToEvent),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('生成歌词海报'),
              onTap: () => Navigator.of(context).pop(TrackAction.lyricPoster),
            ),
            ListTile(
              leading: const Icon(Icons.auto_awesome_outlined),
                title: const Text('相似歌曲'),
                onTap: () => Navigator.of(context).pop(TrackAction.similarSongs),
              ),
              ListTile(
                leading: const Icon(Icons.forum_outlined),
                title: const Text('查看评论'),
                onTap: () => Navigator.of(context).pop(TrackAction.viewComments),
              ),
              ListTile(
                leading: const Icon(Icons.thumb_down_outlined),
                title: const Text('不喜欢（减少推荐）'),
                onTap: () => Navigator.of(context).pop(TrackAction.dislikeTrack),
              ),
            ],
            if (track.localFilePath != null)
              ListTile(
                leading: const Icon(Icons.ios_share_rounded),
                title: const Text('分享文件'),
                onTap: () => Navigator.of(context).pop(TrackAction.shareFile),
              ),
          ],
        ),
      ),
    );
  }
}
