import 'dart:async';

import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/local_playlist.dart';
import 'package:flowingpod/core/utils/system_share.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/core/models/recent_playlist.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/features/discovery/comments_page.dart';
import 'package:flowingpod/features/library/playlist_import.dart';
import 'package:flowingpod/state/heart_mode_controller.dart';
import 'package:flowingpod/state/local_playlists_controller.dart';
import 'package:flowingpod/state/local_recent_playlists_controller.dart';
import 'package:flowingpod/state/netease_library_controllers.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/state/settings_controller.dart';
import 'package:flowingpod/widgets/netease_subscribe_buttons.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/playlist_picker_sheet.dart';
import 'package:flowingpod/widgets/storage_permission_dialog.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Data the current playlist exposes.
class _PlaylistData {
  const _PlaylistData({
    required this.tracks,
    this.loading = false,
    this.error,
    this.canReorder = false,
    this.removeTracks,
  });

  final List<MediaTrack> tracks;
  final bool loading;
  final String? error;
  final bool canReorder;
  final Future<void> Function(List<MediaTrack> tracks)? removeTracks;
}

/// Contents of a local or NetEase playlist.
///
/// Long pressing a row enters the batch mode: items can be selected, removed
/// and copied into another playlist. Local and NetEase playlists can also be
/// reordered there, by dragging the handle shown on each row.
class PlaylistDetailPage extends ConsumerStatefulWidget {
  const PlaylistDetailPage({super.key, required this.playlist});

  final PlaylistRef playlist;

  @override
  ConsumerState<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selected = {};
  bool _selecting = false;
  bool _busy = false;
  bool _showSearch = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }



  @override
  Widget build(BuildContext context) {
    final data = _data();
    final selectedTracks = [
      for (final track in data.tracks)
        if (_selected.contains(track.id)) track,
    ];

    return PlayerScaffold(
      title: Text(
        _selecting ? '已选择 ${_selected.length} 项' : widget.playlist.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      actions: _actions(data, selectedTracks),
      body: _body(data, selectedTracks),
    );
  }

  List<Widget> _actions(_PlaylistData data, List<MediaTrack> selectedTracks) {
    if (_selecting) {
      final allSelected =
          data.tracks.isNotEmpty && _selected.length == data.tracks.length;
      return [
        IconButton(
          tooltip: '退出批量操作',
          icon: const Icon(Icons.close_rounded),
          onPressed: _exitSelection,
        ),
        IconButton(
          tooltip: allSelected ? '取消全选' : '全选',
          icon: Icon(
            allSelected ? Icons.deselect_rounded : Icons.select_all_rounded,
          ),
          onPressed: data.tracks.isEmpty
              ? null
              : () => setState(() {
                  if (allSelected) {
                    _selected.clear();
                  } else {
                    _selected.addAll([for (final t in data.tracks) t.id]);
                  }
                }),
        ),
        IconButton(
          tooltip: '添加到歌单',
          icon: const Icon(Icons.playlist_add_rounded),
          onPressed: selectedTracks.isEmpty || _busy
              ? null
              : () => _addSelected(selectedTracks),
        ),
        IconButton(
          tooltip: '下载所选',
          icon: const Icon(Icons.download_rounded),
          onPressed: selectedTracks.isEmpty || _busy
              ? null
              : () => _downloadSelected(selectedTracks),
        ),
        IconButton(
          tooltip: '删除',
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: selectedTracks.isEmpty || _busy
              ? null
              : () => _deleteSelected(data, selectedTracks),
        ),
      ];
    }

    return [
      if (widget.playlist.source == PlaylistSource.netease &&
          widget.playlist.numericId > 0)
        PlaylistSubscribeButton(
          playlistId: widget.playlist.numericId,
        ),
      if (data.tracks.isNotEmpty)
        IconButton(
          tooltip: '播放全部',
          icon: const Icon(Icons.play_circle_outline_rounded),
          onPressed: () => _play(data.tracks, 0),
        ),
      if (data.tracks.isNotEmpty)
        IconButton(
          tooltip: '批量操作',
          icon: const Icon(Icons.checklist_rounded),
          onPressed: () => setState(() => _selecting = true),
        ),
      PopupMenuButton<String>(
        tooltip: '歌单更多操作',
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (value) => _handleMenu(value, data),
        itemBuilder: (context) => [
          const PopupMenuItem<String>(
            value: 'search',
            child: Text('歌单内搜索'),
          ),
          if (data.tracks.isNotEmpty)
            const PopupMenuItem<String>(
              value: 'heart',
              child: Text('心动模式'),
            ),
          if (widget.playlist.source == PlaylistSource.netease &&
              widget.playlist.numericId > 0)
            const PopupMenuItem<String>(
              value: 'comments',
              child: Text('评论'),
            ),
          if (widget.playlist.source == PlaylistSource.netease &&
              widget.playlist.numericId > 0)
            const PopupMenuItem<String>(
              value: 'share',
              child: Text('分享歌单'),
            ),
          const PopupMenuItem<String>(
            value: 'import',
            child: Text('导入歌单'),
          ),
        ],
      ),
    ];
  }

  Future<void> _handleMenu(String value, _PlaylistData data) async {
    switch (value) {
      case 'search':
        setState(() {
          _showSearch = !_showSearch;
          if (!_showSearch) {
            _query = '';
            _searchController.clear();
          }
        });
      case 'heart':
        MediaTrack? seed;
        for (final track in data.tracks) {
          if (track.songId > 0) {
            seed = track;
            break;
          }
        }
        if (seed == null) {
          _toast('当前歌单没有可识别的在线歌曲');
          return;
        }
        try {
          final count = await ref.read(heartModeProvider.notifier).enable(
                seed: seed,
                playlistId: widget.playlist.source == PlaylistSource.netease
                    ? widget.playlist.numericId
                    : 0,
              );
          if (!mounted) return;
          _toast('已开启心动模式（共 $count 首）');
          await openPlayerIfEnabled(context, ref);
        } on ApiException catch (error) {
          if (mounted) _toast(error.message);
        } catch (_) {
          if (mounted) _toast('心动模式开启失败，请稍后重试');
        }
      case 'comments':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CommentsPage(
              title: widget.playlist.title,
              type: CommentResourceType.playlist,
              resourceId: widget.playlist.numericId,
            ),
          ),
        );
      case 'share':
        await _sharePlaylist();
      case 'import':
        if (mounted) await showPlaylistImportDialog(context, ref);
    }
  }

  Future<void> _sharePlaylist() async {
    final id = widget.playlist.numericId;
    final url = 'https://music.163.com/playlist?id=$id';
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
              title: const Text('复制歌单链接'),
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
    if (!mounted || choice == null) return;
    if (choice == 'copy') {
      await Clipboard.setData(
        ClipboardData(text: '分享歌单「${widget.playlist.title}」\n$url'),
      );
      if (mounted) _toast('已复制歌单链接');
      return;
    }
    if (choice == 'system') {
      try {
        await ref
            .read(systemShareProvider)
            .shareText(
              '分享歌单「${widget.playlist.title}」\n$url',
              subject: widget.playlist.title,
              origin: shareOriginOf(context),
            );
      } catch (_) {
        if (mounted) _toast('无法调起系统分享');
      }
      return;
    }
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) _toast('无法打开浏览器');
    }
  }

  Widget _body(_PlaylistData data, List<MediaTrack> selectedTracks) {
    if (data.loading && data.tracks.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (data.error != null && data.tracks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(data.error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _retry, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    if (data.tracks.isEmpty) {
      return Center(
        child: Text(
          widget.playlist.source == PlaylistSource.local ? '这个歌单还没有歌曲' : '暂无内容',
        ),
      );
    }

    final filtered = _filteredTracks(data.tracks);
    final searching = _query.trim().isNotEmpty;
    return Column(
      children: [
        if (_showSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _searchController,
              autofocus: true,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: '搜索歌单内歌曲或歌手',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: '关闭搜索',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() {
                    _showSearch = false;
                    _query = '';
                    _searchController.clear();
                  }),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  searching
                      ? '筛选出 ${filtered.length} 首 / 共 ${data.tracks.length} 首'
                      : '共 ${data.tracks.length} 首',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (!searching &&
                  widget.playlist.source == PlaylistSource.netease &&
                  widget.playlist.count > data.tracks.length)
                Text(
                  '仅显示前 ${data.tracks.length} 首',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('没有匹配的歌曲'))
              : data.canReorder && !searching
              ? _reorderableList(data)
              : _plainList(data, filtered),
        ),
      ],
    );
  }

  List<MediaTrack> _filteredTracks(List<MediaTrack> tracks) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return tracks;
    return [
      for (final track in tracks)
        if (track.title.toLowerCase().contains(query) ||
            track.displayTitle.toLowerCase().contains(query) ||
            track.artist.toLowerCase().contains(query) ||
            track.albumName.toLowerCase().contains(query))
          track,
    ];
  }

  Widget _reorderableList(_PlaylistData data) => ReorderableListView.builder(
    scrollController: _scrollController,
    buildDefaultDragHandles: false,
    padding: const EdgeInsets.only(bottom: 16),
    itemCount: data.tracks.length,
    onReorderItem: _onReorder,
    itemBuilder: (context, index) {
      final track = data.tracks[index];
      return _row(
        context,
        data,
        track,
        index,
        key: ValueKey(track.id),
        showDragHandle: true,
      );
    },
  );

  Widget _plainList(_PlaylistData data, List<MediaTrack> visibleTracks) =>
      ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.only(bottom: 16),
        itemCount: visibleTracks.length,
        itemBuilder: (context, index) => _row(
          context,
          data,
          visibleTracks[index],
          index,
          playTracks: visibleTracks,
        ),
      );

  Widget _row(
    BuildContext context,
    _PlaylistData data,
    MediaTrack track,
    int index, {
    Key? key,
    bool showDragHandle = false,
    List<MediaTrack>? playTracks,
  }) {
    final selected = _selected.contains(track.id);
    return KeyedSubtree(
      key: key,
      child: TrackTile(
        track: track,
        leading: _selecting
            ? Checkbox(value: selected, onChanged: (_) => _toggle(track))
            : null,
        trailing: showDragHandle && _selecting
            ? ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.drag_handle_rounded),
                ),
              )
            : null,
        onTap: () {
          if (_selecting) {
            _toggle(track);
          } else {
            _play(playTracks ?? data.tracks, index);
          }
        },
        onLongPress: () {
          if (!_selecting) {
            setState(() {
              _selecting = true;
              _selected.add(track.id);
            });
          } else {
            _toggle(track);
          }
        },
      ),
    );
  }

  void _toggle(MediaTrack track) {
    setState(() {
      if (!_selected.remove(track.id)) _selected.add(track.id);
    });
  }

  void _exitSelection() {
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  Future<void> _play(List<MediaTrack> tracks, int index) async {
    if (tracks.isEmpty) return;
    _recordRecentPlaylist(tracks);
    await ref
        .read(playerStateProvider.notifier)
        .playTracks(tracks, startIndex: index);
    if (!mounted) return;
    await openPlayerIfEnabled(context, ref);
  }

  void _recordRecentPlaylist(List<MediaTrack> tracks) {
    unawaited(
      ref
          .read(localRecentPlaylistsProvider.notifier)
          .record(
            RecentPlaylist(
              source: widget.playlist.source,
              id: widget.playlist.id,
              title: widget.playlist.title,
              cover: tracks.isEmpty ? '' : tracks.first.cover,
              count: widget.playlist.count,
            ),
          ),
    );
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    try {
      switch (widget.playlist.source) {
        case PlaylistSource.local:
          await ref
              .read(localPlaylistsProvider.notifier)
              .reorder(widget.playlist.id, oldIndex, newIndex);
        case PlaylistSource.netease:
          await ref
              .read(
                neteasePlaylistTracksProvider(widget.playlist.numericId)
                    .notifier,
              )
              .reorder(oldIndex, newIndex);
      }
    } on ApiException catch (error) {
      if (mounted) _toast(error.message);
    }
  }

  Future<void> _addSelected(List<MediaTrack> selectedTracks) async {
    final selection = await showPlaylistPickerSheet(
      context,
      ref,
      tracks: selectedTracks,
      origin: widget.playlist.source,
      exclude: PlaylistSelection(widget.playlist.source, widget.playlist.id),
      title: '添加到歌单',
    );
    if (selection == null || !mounted) return;
    if (selection.isEmpty) return;
    final error = await applyPlaylistSelections(ref, selectedTracks, selection);
    if (!mounted) return;
    if (error != null) {
      _toast(error);
      return;
    }
    _toast('已添加到 ${selection.length} 个歌单');
    _exitSelection();
  }

  Future<void> _downloadSelected(List<MediaTrack> selectedTracks) async {
    final downloadable = [
      for (final track in selectedTracks)
        if (track.songId > 0) track,
    ];
    if (downloadable.isEmpty) {
      _toast('所选歌曲没有可下载的在线歌曲');
      return;
    }
    if (!await ensureStoragePermission(context)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final service = ref.read(downloadServiceProvider);
    final directory = ref.read(downloadDirectoryProvider);
    final quality = ref.read(downloadQualityProvider);
    final result = await downloadTracksInBatch(
      downloadable,
      enqueue: (track) async {
        await service.enqueue(track, quality: quality, directory: directory);
      },
    );
    if (!mounted) return;
    setState(() => _busy = false);
    _exitSelection();
    _toast(
      result.failed == 0
          ? '已下载 ${result.succeeded} 首歌曲'
          : '已下载 ${result.succeeded} 首，失败 ${result.failed} 首',
    );
  }

  Future<void> _deleteSelected(
    _PlaylistData data,
    List<MediaTrack> selectedTracks,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除歌曲'),
        content: Text(
          '确定从「${widget.playlist.title}」中删除选中的 '
          '${selectedTracks.length} 首歌曲吗？',
        ),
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
    if (!(confirmed ?? false) || data.removeTracks == null) return;

    setState(() => _busy = true);
    try {
      await data.removeTracks!(selectedTracks);
      if (!mounted) return;
      if (widget.playlist.source == PlaylistSource.netease) {
        ref.invalidate(neteasePlaylistsProvider);
      }
      _exitSelection();
      _toast('已删除 ${selectedTracks.length} 首歌曲');
    } on ApiException catch (error) {
      if (mounted) _toast(error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _retry() {
    switch (widget.playlist.source) {
      case PlaylistSource.netease:
        ref.invalidate(
          neteasePlaylistTracksProvider(widget.playlist.numericId),
        );
      case PlaylistSource.local:
        break;
    }
  }

  _PlaylistData _data() {
    switch (widget.playlist.source) {
      case PlaylistSource.local:
        return _localData();
      case PlaylistSource.netease:
        return _neteaseData();
    }
  }

  _PlaylistData _localData() {
    final playlists = ref.watch(localPlaylistsProvider);
    LocalPlaylist? target;
    for (final playlist in playlists) {
      if (playlist.id == widget.playlist.id) {
        target = playlist;
        break;
      }
    }
    final id = widget.playlist.id;
    return _PlaylistData(
      tracks: target?.tracks ?? const [],
      canReorder: true,
      removeTracks: (tracks) =>
          ref.read(localPlaylistsProvider.notifier).removeTracks(id, tracks),
    );
  }

  _PlaylistData _neteaseData() {
    final id = widget.playlist.numericId;
    final media = ref.watch(neteasePlaylistTracksProvider(id));
    final tracks = media.value;
    // Reordering sends the complete id list; only offer it when the whole
    // playlist was loaded (the API pages at 1000 songs per request).
    final complete =
        tracks != null &&
        (widget.playlist.count <= 0 || tracks.length >= widget.playlist.count);
    return _PlaylistData(
      tracks: tracks ?? const [],
      loading: media.isLoading && tracks == null,
      error: media.hasError ? '加载失败：${media.error}' : null,
      canReorder: complete,
      removeTracks: (tracks) => ref
          .read(neteasePlaylistTracksProvider(id).notifier)
          .removeTracks(tracks),
    );
  }

  void _toast(String message) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
  );
}

/// 以最多 [concurrency] 个并发依次下载 [tracks]，返回成功与失败数量。
Future<({int succeeded, int failed})> downloadTracksInBatch(
  List<MediaTrack> tracks, {
  required Future<void> Function(MediaTrack track) enqueue,
  int concurrency = 2,
}) async {
  var succeeded = 0;
  var failed = 0;
  var next = 0;
  Future<void> worker() async {
    while (true) {
      final index = next++;
      if (index >= tracks.length) return;
      try {
        await enqueue(tracks[index]);
        succeeded++;
      } catch (_) {
        failed++;
      }
    }
  }

  final workers = concurrency < 1 ? 1 : concurrency;
  await Future.wait([
    for (var i = 0; i < workers && i < tracks.length; i++) worker(),
  ]);
  return (succeeded: succeeded, failed: failed);
}
