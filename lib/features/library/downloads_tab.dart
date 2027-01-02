import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/utils/local_media.dart';
import 'package:flowingpod/core/utils/storage_paths.dart';
import 'package:flowingpod/data/services/download_service.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/state/local_history_controller.dart';
import 'package:flowingpod/state/local_playlists_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/state/settings_controller.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 已下载音乐：扫描下载目录中的音频文件，优先匹配本地曲库元数据并支持离线播放。
class DownloadsTab extends ConsumerStatefulWidget {
  const DownloadsTab({super.key});

  @override
  ConsumerState<DownloadsTab> createState() => _DownloadsTabState();
}

class _DownloadsTabState extends ConsumerState<DownloadsTab> {
  final List<MediaTrack> _tracksCache = [];
  int _totalBytes = 0;
  StreamSubscription<DownloadProgress>? _progressSub;
  Map<String, DownloadProgress> _active = const {};
  bool _loading = true;
  bool _importing = false;
  String? _error;
  String _directory = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(_scan);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureSubscription();
  }

  void _ensureSubscription() {
    if (_progressSub != null) return;
    _progressSub = ref
        .read(downloadServiceProvider)
        .progressStream
        .listen((event) {
          if (!mounted) return;
          final service = ref.read(downloadServiceProvider);
          setState(() => _active = service.activeDownloads);
          if (event.done || event.error != null) _scan();
        });
  }

  @override
  void dispose() {
    _progressSub?.cancel();
    super.dispose();
  }

  Future<void> _scan() async {
    final directory =
        ref.read(downloadDirectoryProvider) ??
        StoragePaths.defaultMusicDirectory;
    try {
      final result = await scanDownloadedTracks(directory, _knownTracks());
      if (!mounted) return;
      setState(() {
        _directory = directory;
        _tracksCache
          ..clear()
          ..addAll(result.tracks);
        _totalBytes = result.totalBytes;
        _loading = false;
        _error = null;
      });
    } on FileSystemException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '无法读取下载目录：$directory';
      });
    }
  }

  List<MediaTrack> _knownTracks() {
    final known = <MediaTrack>[
      ...ref.read(likedTracksProvider),
      for (final playlist in ref.read(localPlaylistsProvider))
        ...playlist.tracks,
      ...ref.read(localHistoryProvider),
    ];
    return known;
  }

  Future<void> _importLocal() async {
    if (_importing) return;
    final directory =
        ref.read(downloadDirectoryProvider) ??
        StoragePaths.defaultMusicDirectory;
    setState(() => _importing = true);
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: LocalMedia.extensions.toList()..sort(),
      );
      if (picked.isEmpty) return;
      final result = await importAudioFiles(directory, [
        for (final file in picked)
          PickedAudioFile(
            name: file.name,
            path: file.path,
            readBytes: file.readAsBytes,
          ),
      ]);
      await _scan();
      if (!mounted) return;
      _toast(result.imported == 0 ? '没有可导入的音频文件' : '已导入 ${result.imported} 首本地音乐');
    } catch (_) {
      if (mounted) _toast('导入失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(localPlaylistsProvider);
    ref.watch(localHistoryProvider);
    final service = ref.watch(downloadServiceProvider);
    _ensureSubscription();
    _active = service.activeDownloads;

    final tracks = _tracksCache;
    final totalBytes = _totalBytes;

    return RefreshIndicator(
      onRefresh: _scan,
      child: tracks.isEmpty && _active.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
              children: [
                Center(
                  child: _loading
                      ? const CircularProgressIndicator()
                      : Text(
                          _error ?? '还没有下载的歌曲\n在播放页点击下载按钮即可保存音乐',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: OutlinedButton.icon(
                    onPressed: _importing ? null : _importLocal,
                    icon: const Icon(Icons.library_add_rounded),
                    label: const Text('导入本地音乐'),
                  ),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: tracks.length + _active.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return ListTile(
                    title: Text('已下载 ${tracks.length} 首'),
                    subtitle: Text(
                      '${_formatSize(totalBytes)} · ${_directory.isEmpty ? '' : _directory}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '导入本地音乐',
                          icon: const Icon(Icons.library_add_rounded),
                          onPressed: _importing ? null : _importLocal,
                        ),
                        if (tracks.isNotEmpty)
                          IconButton(
                            tooltip: '播放全部已下载',
                            icon: const Icon(
                              Icons.play_circle_outline_rounded,
                            ),
                            onPressed: () => _play(tracks, 0),
                          ),
                      ],
                    ),
                  );
                }
                final activeEntries = _active.entries.toList();
                if (index <= activeEntries.length) {
                  final entry = activeEntries[index - 1].value;
                  return _ActiveDownloadTile(progress: entry);
                }
                final trackIndex = index - 1 - activeEntries.length;
                final track = tracks[trackIndex];
                return ListTile(
                  leading: track.cover.isNotEmpty
                      ? CoverImage(url: track.cover, size: 48, radius: 6)
                      : const CircleAvatar(child: Icon(Icons.music_note_rounded)),
                  title: Text(
                    track.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: '删除本地文件',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => _confirmDelete(track),
                  ),
                  onTap: () => _play(tracks, trackIndex),
                  onLongPress: () => _longPress(track),
                );
              },
            ),
    );
  }

  Future<void> _play(List<MediaTrack> tracks, int index) async {
    await ref.read(playerStateProvider.notifier).playTracks(
      tracks,
      startIndex: index,
    );
    if (!mounted) return;
    await openPlayerIfEnabled(context, ref);
  }

  Future<void> _longPress(MediaTrack track) async {
    await showTrackActions(
      context,
      ref,
      track: track,
      showFavorite: track.songId > 0,
      deleteLabel: '删除本地文件',
      onDelete: () => _deleteFile(track),
    );
  }

  Future<void> _confirmDelete(MediaTrack track) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除本地文件'),
        content: Text('确定删除「${track.displayTitle}」的已下载文件吗？此操作不可恢复。'),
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
    if (confirmed ?? false) {
      await _deleteFile(track);
    }
  }

  Future<void> _deleteFile(MediaTrack track) async {
    final path = track.localFilePath;
    if (path == null) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
      await _scan();
      if (mounted) _toast('已删除本地文件');
    } on FileSystemException {
      if (mounted) _toast('删除失败，请检查文件权限');
    }
  }

  void _toast(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));
}

class _ActiveDownloadTile extends StatelessWidget {
  const _ActiveDownloadTile({required this.progress});

  final DownloadProgress progress;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const CircleAvatar(child: Icon(Icons.downloading_rounded)),
      title: Text(
        progress.track.displayTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(progress.error ?? '正在下载 · ${progress.track.artist}'),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: progress.fraction),
        ],
      ),
    );
  }
}

String _formatSize(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '$bytes B';
}

/// 一个待导入的本地音频文件，隔离文件选择器以便测试。
class PickedAudioFile {
  const PickedAudioFile({
    required this.name,
    this.path,
    required this.readBytes,
  });

  final String name;
  final String? path;
  final Future<Uint8List> Function() readBytes;
}

/// 把选中的音频文件复制到 [directory]，重名自动追加编号并清洗文件名。
///
/// 仅保留 [LocalMedia.extensions] 中的音频扩展名；无法读取的文件计入跳过。
Future<({int imported, int skipped})> importAudioFiles(
  String directory,
  List<PickedAudioFile> picked,
) async {
  final folder = Directory(directory);
  await folder.create(recursive: true);
  var imported = 0;
  var skipped = 0;
  for (final file in picked) {
    final dot = file.name.lastIndexOf('.');
    final extension = dot > 0
        ? file.name.substring(dot + 1).toLowerCase()
        : '';
    if (!LocalMedia.extensions.contains(extension)) {
      skipped++;
      continue;
    }
    final rawStem = LocalMedia.sanitize(file.name.substring(0, dot));
    final stem = rawStem.isEmpty ? '本地音乐' : rawStem;
    var candidate = File(
      '${folder.path}${Platform.pathSeparator}$stem.$extension',
    );
    var index = 1;
    while (await candidate.exists()) {
      candidate = File(
        '${folder.path}${Platform.pathSeparator}$stem ($index).$extension',
      );
      index++;
    }
    try {
      final sourcePath = file.path;
      if (sourcePath != null && await File(sourcePath).exists()) {
        await File(sourcePath).copy(candidate.path);
      } else {
        await candidate.writeAsBytes(await file.readBytes(), flush: true);
      }
      imported++;
    } on FileSystemException {
      skipped++;
    }
  }
  return (imported: imported, skipped: skipped);
}

/// Scans [directory] for downloaded audio files and maps them to known library
/// tracks (by filename stem), falling back to parsing `artist - title`.
///
/// Runs on the plain Dart event loop (kept outside widgets so tests never touch
/// real file IO inside FakeAsync).
Future<({List<MediaTrack> tracks, int totalBytes})> scanDownloadedTracks(
  String directory,
  List<MediaTrack> knownTracks,
) async {
  final folder = Directory(directory);
  final files = <String, File>{};
  final sizes = <String, int>{};
  if (await folder.exists()) {
    await for (final entity in folder.list()) {
      if (entity is! File) continue;
      final name = entity.path.split(Platform.pathSeparator).last;
      if (name.startsWith('.')) continue;
      final dot = name.lastIndexOf('.');
      if (dot <= 0) continue;
      final ext = name.substring(dot + 1).toLowerCase();
      if (!LocalMedia.extensions.contains(ext)) continue;
      files[name] = entity;
      sizes[name] = await entity.length();
    }
  }

  final byStem = <String, MediaTrack>{};
  for (final track in knownTracks) {
    if (track.songId > 0) {
      byStem.putIfAbsent(
        LocalMedia.fileStem(track).toLowerCase(),
        () => track,
      );
    }
  }

  final names = files.keys.toList()..sort((a, b) => b.compareTo(a));
  final tracks = <MediaTrack>[];
  for (final name in names) {
    final dot = name.lastIndexOf('.');
    final stem = name.substring(0, dot);
    final baseStem = stem.replaceAll(RegExp(r' \(\d+\)$'), '');
    final known = byStem[stem.toLowerCase()] ?? byStem[baseStem.toLowerCase()];
    final path = files[name]!.path;
    if (known != null) {
      tracks.add(known.copyWith(localFilePath: path));
    } else {
      final parts = stem.split(' - ');
      final artist = parts.length > 1 ? parts.first.trim() : '本地音乐';
      final title = parts.length > 1
          ? parts.sublist(1).join(' - ').trim()
          : stem;
      tracks.add(
        MediaTrack(
          title: title.isEmpty ? stem : title,
          artist: artist.isEmpty ? '本地音乐' : artist,
          cover: '',
          localFilePath: path,
        ),
      );
    }
  }
  final totalBytes = sizes.values.fold<int>(0, (sum, v) => sum + v);
  return (tracks: tracks, totalBytes: totalBytes);
}
