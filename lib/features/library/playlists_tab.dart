import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/features/library/playlist_import.dart';
import 'package:flowingpod/features/login/netease_login_page.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/netease_library_controllers.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/section_header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Playlists tab of 媒体库: the signed-in account's NetEase playlists, grouped
/// into 我创建的 and 我收藏的.
class PlaylistsTab extends ConsumerStatefulWidget {
  const PlaylistsTab({super.key});

  @override
  ConsumerState<PlaylistsTab> createState() => _PlaylistsTabState();
}

class _PlaylistsTabState extends ConsumerState<PlaylistsTab> {
  bool _createdExpanded = true;
  bool _collectedExpanded = true;

  @override
  Widget build(BuildContext context) {
    final neteaseLoggedIn = ref.watch(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
    );
    if (!neteaseLoggedIn) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
        children: [
          Center(
            child: Text(
              '登录网易云账号后查看歌单',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const NeteaseLoginPage(),
                ),
              ),
              child: const Text('去登录'),
            ),
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(neteasePlaylistsProvider.notifier).reload(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: SectionHeader(
              title: '我的歌单',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: '导入歌单',
                    icon: const Icon(Icons.playlist_add_rounded),
                    onPressed: () => showPlaylistImportDialog(context, ref),
                  ),
                  IconButton(
                    tooltip: '新建网易云歌单',
                    icon: const Icon(Icons.add_rounded),
                    onPressed: () => _createNeteasePlaylist(context, ref),
                  ),
                ],
              ),
            ),
          ),
          ..._neteasePlaylistSlivers(ref),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  List<Widget> _neteasePlaylistSlivers(WidgetRef ref) {
    final playlists = ref.watch(neteasePlaylistsProvider);
    return playlists.when(
      loading: () => [const SliverToBoxAdapter(child: _LoadingRow())],
      error: (error, _) => [
        SliverToBoxAdapter(
          child: _ErrorRow(
            message: '网易云歌单加载失败：$error',
            onRetry: () => ref.read(neteasePlaylistsProvider.notifier).reload(),
          ),
        ),
      ],
      data: (list) {
        if (list.isEmpty) {
          return [
            const SliverToBoxAdapter(child: _EmptyRow(message: '暂无歌单')),
          ];
        }
        final userId = ref.watch(
          neteaseAuthProvider.select((state) => state.user?.userId),
        );
        final created = <NeteasePlaylist>[];
        final collected = <NeteasePlaylist>[];
        for (final playlist in list) {
          final owned =
              playlist.isLiked ||
              playlist.userId == userId ||
              (!playlist.subscribed && (userId == null || playlist.userId == 0));
          (owned ? created : collected).add(playlist);
        }
        return [
          ..._groupSlivers(
            title: '我创建的',
            items: created,
            owned: true,
            expanded: _createdExpanded,
            onToggle: () =>
                setState(() => _createdExpanded = !_createdExpanded),
          ),
          ..._groupSlivers(
            title: '我收藏的',
            items: collected,
            owned: false,
            expanded: _collectedExpanded,
            onToggle: () =>
                setState(() => _collectedExpanded = !_collectedExpanded),
          ),
        ];
      },
    );
  }

  List<Widget> _groupSlivers({
    required String title,
    required List<NeteasePlaylist> items,
    required bool owned,
    required bool expanded,
    required VoidCallback onToggle,
  }) {
    if (items.isEmpty) return const [];
    return [
      SliverToBoxAdapter(
        child: ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          title: Text(
            '$title (${items.length})',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          trailing: IconButton(
            tooltip: expanded ? '收起' : '展开',
            icon: Icon(
              expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            ),
            onPressed: onToggle,
          ),
          onTap: onToggle,
        ),
      ),
      if (expanded)
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (context, index) =>
              _NeteaseTile(playlist: items[index], owned: owned),
        ),
    ];
  }

  Future<void> _createNeteasePlaylist(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final name = await _askName(context, title: '新建网易云歌单');
    if (name == null) return;
    try {
      await ref.read(neteaseRepositoryProvider).createPlaylist(name);
      await ref.read(neteasePlaylistsProvider.notifier).reload();
    } on ApiException catch (error) {
      if (context.mounted) _toast(context, error.message);
    }
  }
}

/// Entries the long-press menu of a playlist row can return.
enum _TileAction { rename, delete, unsubscribe }

/// Shows the long-press menu for the row named [title].
Future<_TileAction?> _showTileMenu(
  BuildContext context,
  String title, {
  bool canRename = true,
  bool canDelete = true,
  bool canUnsubscribe = false,
}) => showModalBottomSheet<_TileAction>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => _TileActionSheet(
    title: title,
    canRename: canRename,
    canDelete: canDelete,
    canUnsubscribe: canUnsubscribe,
  ),
);

Future<String?> _askName(
  BuildContext context, {
  required String title,
  String? initialValue,
  String confirmLabel = '创建',
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _CreateNameDialog(
      title: title,
      initialValue: initialValue,
      confirmLabel: confirmLabel,
    ),
  );
  if (name == null || name.isEmpty) return null;
  return name;
}

class _TileActionSheet extends StatelessWidget {
  const _TileActionSheet({
    required this.title,
    this.canRename = true,
    this.canDelete = true,
    this.canUnsubscribe = false,
  });

  final String title;
  final bool canRename;
  final bool canDelete;
  final bool canUnsubscribe;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        const Divider(height: 1),
        if (canRename)
          ListTile(
            leading: const Icon(Icons.drive_file_rename_outline_rounded),
            title: const Text('重命名'),
            onTap: () => Navigator.of(context).pop(_TileAction.rename),
          ),
        if (canDelete)
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded),
            title: const Text('删除'),
            onTap: () => Navigator.of(context).pop(_TileAction.delete),
          ),
        if (canUnsubscribe)
          ListTile(
            leading: const Icon(Icons.bookmark_remove_outlined),
            title: const Text('取消收藏歌单'),
            onTap: () => Navigator.of(context).pop(_TileAction.unsubscribe),
          ),
      ],
    ),
  );
}

class _NeteaseTile extends ConsumerWidget {
  const _NeteaseTile({required this.playlist, required this.owned});

  final NeteasePlaylist playlist;
  final bool owned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reference = PlaylistRef(
      source: PlaylistSource.netease,
      id: '${playlist.id}',
      title: playlist.name,
      count: playlist.trackCount,
    );
    return ListTile(
      leading: playlist.isLiked
          ? const _LeadingIcon(icon: Icons.favorite_rounded, highlighted: true)
          : CoverImage(url: playlist.coverUrl, size: 44, radius: 8),
      title: Text(playlist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('${playlist.trackCount} 首'),
      onLongPress: playlist.isLiked ? null : () => _actions(context, ref),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlaylistDetailPage(playlist: reference),
        ),
      ),
    );
  }

  Future<void> _actions(BuildContext context, WidgetRef ref) async {
    final action = await _showTileMenu(
      context,
      playlist.name,
      canRename: owned,
      canDelete: owned,
      canUnsubscribe: !owned,
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case _TileAction.rename:
        await _rename(context, ref);
      case _TileAction.delete:
        await _delete(context, ref);
      case _TileAction.unsubscribe:
        await _unsubscribe(context, ref);
    }
  }

  Future<void> _unsubscribe(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(neteaseRepositoryProvider)
          .subscribePlaylist(playlist.id, subscribe: false);
      await ref.read(neteasePlaylistsProvider.notifier).reload();
      if (context.mounted) _toast(context, '已取消收藏该歌单');
    } on ApiException catch (error) {
      if (context.mounted) _toast(context, error.message);
    }
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final name = await _askName(
      context,
      title: '重命名歌单',
      initialValue: playlist.name,
      confirmLabel: '保存',
    );
    if (name == null) return;
    try {
      await ref
          .read(neteaseRepositoryProvider)
          .renamePlaylist(playlist.id, name);
      await ref.read(neteasePlaylistsProvider.notifier).reload();
    } on ApiException catch (error) {
      if (context.mounted) _toast(context, error.message);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除歌单'),
        content: Text('确定删除网易云歌单「${playlist.name}」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!(confirmed ?? false)) return;
    try {
      await ref.read(neteaseRepositoryProvider).deletePlaylist(playlist.id);
      await ref.read(neteasePlaylistsProvider.notifier).reload();
    } on ApiException catch (error) {
      if (context.mounted) _toast(context, error.message);
    }
  }
}

class _LeadingIcon extends StatelessWidget {
  const _LeadingIcon({required this.icon, this.highlighted = false});

  final IconData icon;

  /// Draws the icon in the theme colour, used for the heart of 我喜欢的音乐.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        icon,
        size: 22,
        color: highlighted ? scheme.primary : scheme.onSecondaryContainer,
      ),
    );
  }
}

class _LoadingRow extends StatelessWidget {
  const _LoadingRow();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 20),
    child: Center(
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.5),
      ),
    ),
  );
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: Column(
      children: [
        Text(message, style: Theme.of(context).textTheme.bodySmall),
        TextButton(onPressed: onRetry, child: const Text('重试')),
      ],
    ),
  );
}

class _EmptyRow extends StatelessWidget {
  const _EmptyRow({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    child: Text(
      message,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

void _toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );

class _CreateNameDialog extends StatefulWidget {
  const _CreateNameDialog({
    required this.title,
    this.initialValue,
    this.confirmLabel = '创建',
  });

  final String title;
  final String? initialValue;
  final String confirmLabel;

  @override
  State<_CreateNameDialog> createState() => _CreateNameDialogState();
}

class _CreateNameDialogState extends State<_CreateNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initialValue?.length ?? 0,
        );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 40,
      decoration: const InputDecoration(
        labelText: '名称',
        counterText: '',
        border: OutlineInputBorder(),
      ),
      onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}
