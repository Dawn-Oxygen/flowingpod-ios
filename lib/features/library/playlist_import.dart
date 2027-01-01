import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/state/local_playlists_controller.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/netease_library_controllers.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Extracts a numeric playlist id from a NetEase URL or plain numeric text.
int? parsePlaylistId(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final idParam = RegExp(r'[?#&]id=(\d+)').firstMatch(text);
  if (idParam != null) return int.tryParse(idParam.group(1)!);
  final pathMatch = RegExp(r'playlist/(\d+)').firstMatch(text);
  if (pathMatch != null) return int.tryParse(pathMatch.group(1)!);
  final bare = RegExp(r'^\s*(\d+)\s*$').firstMatch(text);
  if (bare != null) return int.tryParse(bare.group(1)!);
  return null;
}

/// Dialog to import a NetEase playlist by URL/ID into local playlists, or
/// collect it to the signed-in NetEase account.
Future<void> showPlaylistImportDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final controller = TextEditingController();
  final mode = await showDialog<String>(
    context: context,
    builder: (dialogContext) {
      final loggedIn = ref.read(neteaseAuthProvider).isLoggedIn;
      return AlertDialog(
        title: const Text('导入歌单'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '网易云歌单链接或歌单 ID',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.of(dialogContext).pop('local'),
              icon: const Icon(Icons.library_add_rounded),
              label: const Text('导入为本地歌单'),
            ),
            if (loggedIn) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop('cloud'),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('收藏到网易云歌单'),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
        ],
      );
    },
  );
  final input = controller.text;
  controller.dispose();
  if (mode == null || !context.mounted) return;

  final playlistId = parsePlaylistId(input);
  if (playlistId == null || playlistId <= 0) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('请输入有效的网易云歌单链接或数字 ID')),
    );
    return;
  }

  final messenger = ScaffoldMessenger.of(context);
  void toast(String message) {
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  try {
    if (mode == 'cloud') {
      await ref.read(neteaseRepositoryProvider).subscribePlaylist(
            playlistId,
            subscribe: true,
          );
      ref.invalidate(neteasePlaylistsProvider);
      toast('已收藏歌单（ID $playlistId）');
      return;
    }
    final repo = ref.read(neteaseRepositoryProvider);
    final summary = await repo.fetchPlaylistSummary(playlistId);
    final tracks = await repo.fetchPlaylistTracks(playlistId);
    final name = summary?.name ?? '导入歌单 $playlistId';
    final local = await ref.read(localPlaylistsProvider.notifier).create(name);
    await ref
        .read(localPlaylistsProvider.notifier)
        .addTracks(local.id, tracks);
    toast('已导入本地歌单「$name」（${tracks.length} 首）');
  } on ApiException catch (error) {
    toast(error.message);
  } catch (_) {
    toast('歌单导入失败，请确认歌单存在或网络正常');
  }
}
