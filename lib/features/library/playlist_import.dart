import 'package:flowingpod/core/api/api_exception.dart';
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

/// Dialog to collect a NetEase playlist by URL/ID to the signed-in account.
Future<void> showPlaylistImportDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  if (!ref.read(neteaseAuthProvider).isLoggedIn) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('请先登录网易云账号')),
    );
    return;
  }
  final controller = TextEditingController();
  final submitted = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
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
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.bookmark_add_outlined),
            label: const Text('收藏到网易云歌单'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
      ],
    ),
  );
  final input = controller.text;
  controller.dispose();
  if (!(submitted ?? false) || !context.mounted) return;

  final playlistId = parsePlaylistId(input);
  if (playlistId == null || playlistId <= 0) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('请输入有效的网易云歌单链接或数字 ID')),
    );
    return;
  }

  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(neteaseRepositoryProvider).subscribePlaylist(
          playlistId,
          subscribe: true,
        );
    ref.invalidate(neteasePlaylistsProvider);
    messenger.showSnackBar(
      SnackBar(content: Text('已收藏歌单（ID $playlistId）')),
    );
  } on ApiException catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(error.message)));
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('歌单收藏失败，请确认歌单存在或网络正常')),
    );
  }
}
