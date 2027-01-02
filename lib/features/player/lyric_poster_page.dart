import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/song_lyric.dart';
import 'package:flowingpod/core/utils/system_share.dart';
import 'package:flowingpod/state/lyric_provider.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Picks the lyric lines shown on a poster: up to [maxLines] lines centred on
/// [activeIndex] (or starting at the first line when there is no active line),
/// clamped so a window near the end still fills up.
List<LyricLine> selectPosterLyricLines(
  SongLyric lyric, {
  int activeIndex = -1,
  int maxLines = 5,
}) {
  final lines = lyric.lines;
  if (lines.isEmpty || maxLines <= 0) return const [];
  final start = activeIndex <= 0
      ? 0
      : (activeIndex >= lines.length ? lines.length - 1 : activeIndex);
  final maxStart = lines.length > maxLines ? lines.length - maxLines : 0;
  final centered = start - maxLines ~/ 2;
  final from = centered < 0 ? 0 : (centered > maxStart ? maxStart : centered);
  final end = from + maxLines < lines.length ? from + maxLines : lines.length;
  return lines.sublist(from, end);
}

/// File name for a generated poster; timestamped so repeated saves never clash.
String posterFileName({required int songId, required DateTime now}) =>
    'lyric_${songId > 0 ? songId : 'local'}_${now.millisecondsSinceEpoch}.png';

/// Writes [bytes] to `<Documents>/Posters/<posterFileName>` and returns its
/// path. On iOS Documents is exposed in the system Files app.
Future<String> savePosterBytes(
  Uint8List bytes, {
  required int songId,
  DateTime? now,
  Directory? baseDirectory,
}) async {
  final base = baseDirectory ?? await getApplicationDocumentsDirectory();
  final folder = Directory('${base.path}${Platform.pathSeparator}Posters');
  if (!await folder.exists()) await folder.create(recursive: true);
  final file = File(
    '${folder.path}${Platform.pathSeparator}'
    '${posterFileName(songId: songId, now: now ?? DateTime.now())}',
  );
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

/// A square-cover poster with the song's title, artist and a lyric excerpt.
///
/// Intentional fixed dimensions (360×640 logical pixels): it is rendered off
/// screen at 3× to produce a 1080×1920 PNG.
class LyricPoster extends StatelessWidget {
  const LyricPoster({super.key, required this.track, required this.lines});

  final MediaTrack track;
  final List<LyricLine> lines;

  static const double posterWidth = 360;
  static const double posterHeight = 640;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.primary;
    final top = Color.lerp(base, Colors.black, 0.72)!;
    final bottom = Color.lerp(base, Colors.black, 0.9)!;
    return SizedBox(
      width: posterWidth,
      height: posterHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [top, bottom],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -70,
              top: -70,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),
            Positioned(
              left: -50,
              bottom: 40,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.04),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 34, 28, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: CoverImage(
                        url: track.cover,
                        size: 168,
                        radius: 16,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    track.displayTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Expanded(
                    child: lines.isEmpty
                        ? Center(
                            child: Text(
                              '暂无歌词',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.6),
                                fontSize: 14,
                              ),
                            ),
                          )
                        : Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final line in lines)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          line.text,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Colors.white.withValues(
                                              alpha: 0.95,
                                            ),
                                            fontSize: 15,
                                            height: 1.45,
                                          ),
                                        ),
                                        if (line.translation != null &&
                                            line.translation!.trim().isNotEmpty)
                                          Text(
                                            line.translation!.trim(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: Colors.white.withValues(
                                                alpha: 0.6,
                                              ),
                                              fontSize: 11.5,
                                              height: 1.35,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      'FlowingPod · 网易云音乐',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 11,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Preview and save page for the lyric poster.
///
/// Pass an already loaded [lyric] (from the lyrics view); otherwise the page
/// loads it through `neteaseLyricProvider`. [savePoster] and [sharePoster]
/// exist for tests.
class LyricPosterPage extends ConsumerStatefulWidget {
  const LyricPosterPage({
    super.key,
    required this.track,
    this.lyric,
    this.activeIndex = -1,
    this.savePoster,
    this.sharePoster,
  });

  final MediaTrack track;
  final SongLyric? lyric;
  final int activeIndex;
  final Future<String> Function(Uint8List bytes, int songId)? savePoster;
  final Future<void> Function(Uint8List bytes, int songId)? sharePoster;

  @override
  ConsumerState<LyricPosterPage> createState() => _LyricPosterPageState();
}

class _LyricPosterPageState extends ConsumerState<LyricPosterPage> {
  final GlobalKey _posterKey = GlobalKey();
  bool _saving = false;
  bool _sharing = false;

  @override
  Widget build(BuildContext context) {
    final loaded = widget.lyric;
    if (loaded != null) return _body(context, loaded);
    if (widget.track.songId <= 0) {
      return _body(context, const SongLyric());
    }
    final lyricAsync = ref.watch(neteaseLyricProvider(widget.track.songId));
    return lyricAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('歌词海报')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('歌词海报')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error is ApiException ? error.message : '歌词加载失败'),
              TextButton(
                onPressed: () =>
                    ref.invalidate(neteaseLyricProvider(widget.track.songId)),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
      data: (lyric) => _body(context, lyric),
    );
  }

  Widget _body(BuildContext context, SongLyric lyric) {
    final lines = selectPosterLyricLines(
      lyric,
      activeIndex: widget.activeIndex,
    );
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('歌词海报')),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: RepaintBoundary(
                    key: _posterKey,
                    child: LyricPoster(track: widget.track, lines: lines),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _saving || _sharing ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_alt_rounded),
                          label: Text(_saving ? '正在保存…' : '保存图片'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _saving || _sharing ? null : _share,
                          icon: _sharing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.ios_share_rounded),
                          label: Text(_sharing ? '正在分享…' : '分享图片'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '保存为 PNG 到应用 Documents/Posters 目录，或通过系统分享面板发送',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Renders the poster boundary at 3× into PNG bytes.
  Future<Uint8List> _renderPng() async {
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        _posterKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) throw StateError('海报尚未渲染完成');
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) throw StateError('无法编码 PNG');
    return data.buffer.asUint8List();
  }

  Future<void> _save() async {
    if (_saving || _sharing) return;
    setState(() => _saving = true);
    try {
      final bytes = await _renderPng();
      final saver = widget.savePoster;
      final path = saver != null
          ? await saver(bytes, widget.track.songId)
          : await savePosterBytes(bytes, songId: widget.track.songId);
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('海报已保存：$path')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('海报保存失败：$error')));
    }
  }

  Future<void> _share() async {
    if (_saving || _sharing) return;
    setState(() => _sharing = true);
    try {
      final bytes = await _renderPng();
      final sharer = widget.sharePoster;
      if (sharer != null) {
        await sharer(bytes, widget.track.songId);
      } else {
        final directory = await getTemporaryDirectory();
        final file = File(
          '${directory.path}${Platform.pathSeparator}'
          '${posterFileName(songId: widget.track.songId, now: DateTime.now())}',
        );
        await file.writeAsBytes(bytes, flush: true);
        if (!mounted) return;
        await ref
            .read(systemShareProvider)
            .shareFile(
              file.path,
              text: '${widget.track.displayTitle} - ${widget.track.artist}',
              subject: widget.track.displayTitle,
              origin: shareOriginOf(context),
            );
      }
      if (!mounted) return;
      setState(() => _sharing = false);
    } catch (error) {
      if (!mounted) return;
      setState(() => _sharing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('分享失败：$error')));
    }
  }
}

/// Opens the poster page for [track], filling the current line from playback.
Future<void> openLyricPoster(
  BuildContext context,
  WidgetRef ref, {
  required MediaTrack track,
  SongLyric? lyric,
}) async {
  var activeIndex = -1;
  final loaded = lyric;
  if (loaded != null && !loaded.isEmpty) {
    final position = ref.read(playbackPositionProvider).value;
    if (position != null) {
      final offsetMs = ref.read(lyricOffsetProvider);
      activeIndex = loaded.activeIndexAt(
        position + Duration(milliseconds: offsetMs),
      );
    }
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LyricPosterPage(
        track: track,
        lyric: lyric,
        activeIndex: activeIndex,
      ),
    ),
  );
}
